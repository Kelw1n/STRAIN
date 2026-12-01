import SwiftUI
import UIKit

/// UIKit owns both the interactive glass and its spring motion. Only bubble hit areas
/// participate in gestures; empty space is transparent to the profile's controls.
struct ShowcaseGlassBubbles: UIViewRepresentable {
    let badges: [SocialBadge]
    let positions: [String: ShowcaseBadgePosition]
    let avatarSize: CGFloat
    let onMove: ((String, ShowcaseBadgePosition) -> Void)?
    @AppStorage(GlassPreference.storageKey) private var clearGlass = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @Environment(\.scenePhase) private var scenePhase

    func makeUIView(context: Context) -> ShowcaseGlassCanvas { ShowcaseGlassCanvas() }
    func updateUIView(_ view: ShowcaseGlassCanvas, context: Context) {
        view.configure(badges: badges, positions: positions, avatarSize: avatarSize,
                       clear: clearGlass, light: scheme == .light, reduceMotion: reduceMotion, animateIdle: scenePhase == .active,
                       onMove: enabled ? onMove : nil)
    }
    static func dismantleUIView(_ view: ShowcaseGlassCanvas, coordinator: ()) { view.stop() }
}

final class ShowcaseGlassCanvas: UIView, UIGestureRecognizerDelegate {
    private let container: UIVisualEffectView
    private var bubbles: [String: ShowcaseGlassBubble] = [:]
    private var badges: [SocialBadge] = []
    private var positions: [String: ShowcaseBadgePosition] = [:]
    private var avatarSize: CGFloat = 118
    private var reduceMotion = false
    private var animateIdle = false
    private var hasDragged = false
    private var onMove: ((String, ShowcaseBadgePosition) -> Void)?
    private var activeID: String?
    private var originTouch = CGPoint.zero
    private var originCenter = CGPoint.zero
    private var target = CGPoint.zero
    private var dynamics: UIDynamicAnimator?
    private var attachment: UIAttachmentBehavior?
    private weak var lockedScroll: UIScrollView?
    private var scrollPanWasEnabled = false
    private var oldSize = CGSize.zero
    private lazy var hold: UILongPressGestureRecognizer = {
        let gesture = UILongPressGestureRecognizer(target: self, action: #selector(track(_:)))
        gesture.minimumPressDuration = 0.28
        gesture.allowableMovement = 14
        gesture.cancelsTouchesInView = false // Keep UIKit's own glass touch interaction alive.
        gesture.delegate = self
        return gesture
    }()

    override init(frame: CGRect) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let effect = UIGlassContainerEffect()
            effect.spacing = 8
            container = UIVisualEffectView(effect: effect)
        } else { container = UIVisualEffectView(effect: nil) }
        #else
        container = UIVisualEffectView(effect: nil)
        #endif
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        addSubview(container)
        addGestureRecognizer(hold)
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(badges: [SocialBadge], positions: [String: ShowcaseBadgePosition], avatarSize: CGFloat,
                   clear: Bool, light: Bool, reduceMotion: Bool, animateIdle: Bool,
                   onMove: ((String, ShowcaseBadgePosition) -> Void)?) {
        let ids = Set(badges.map(\.id))
        if let activeID, !ids.contains(activeID) || onMove == nil || reduceMotion != self.reduceMotion || !animateIdle { cancelDrag() }
        self.badges = badges
        self.positions = positions
        self.avatarSize = avatarSize
        self.reduceMotion = reduceMotion
        self.animateIdle = animateIdle
        self.onMove = onMove
        hold.isEnabled = onMove != nil
        for id in Array(bubbles.keys) where !ids.contains(id) {
            bubbles.removeValue(forKey: id)?.removeFromSuperview()
        }
        for badge in badges {
            let bubble: ShowcaseGlassBubble
            if let existing = bubbles[badge.id] { bubble = existing }
            else {
                bubble = ShowcaseGlassBubble(id: badge.id)
                bubbles[badge.id] = bubble
                container.contentView.addSubview(bubble)
            }
            bubble.configure(badge: badge, diameter: diameter, clear: clear, light: light, interactive: onMove != nil)
            if reduceMotion || !animateIdle { bubble.stopFloating() }
            bubble.accessibilityCustomActions = onMove == nil ? [] : [
                accessibilityAction("Сдвинуть влево", id: badge.id, dx: -0.12, dy: 0),
                accessibilityAction("Сдвинуть вправо", id: badge.id, dx: 0.12, dy: 0),
                accessibilityAction("Сдвинуть вверх", id: badge.id, dx: 0, dy: -0.12),
                accessibilityAction("Сдвинуть вниз", id: badge.id, dx: 0, dy: 0.12)
            ]
        }
        setNeedsLayout()
    }

    private var diameter: CGFloat { 52 * avatarSize / 118 }
    private var avatarCenter: CGPoint { CGPoint(x: bounds.midX, y: bounds.height - avatarSize / 2) }
    private func center(for point: ShowcaseBadgePosition) -> CGPoint {
        CGPoint(x: avatarCenter.x + CGFloat(point.x) * avatarSize, y: avatarCenter.y + CGFloat(point.y) * avatarSize)
    }
    private func normalized(_ point: CGPoint) -> ShowcaseBadgePosition {
        ShowcaseBadgePosition(x: Double((point.x - avatarCenter.x) / avatarSize),
                              y: Double((point.y - avatarCenter.y) / avatarSize))
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if oldSize != bounds.size, oldSize != .zero { cancelDrag() }
        oldSize = bounds.size
        container.frame = bounds
        for (index, badge) in badges.enumerated() {
            guard let bubble = bubbles[badge.id], badge.id != activeID, bubble.settling == nil else { continue }
            bubble.center = center(for: (positions[badge.id] ?? .initial(index)).constrained(width: bounds.width, size: avatarSize))
            if animateIdle && !reduceMotion && window != nil { bubble.startFloating() }
            else { bubble.stopFloating() }
        }
    }

    // The full-size glass container never catches taps intended for the avatar,
    // cover picker or navigation. A small allowance makes the glass rim easy to grab.
    private func bubble(at point: CGPoint) -> ShowcaseGlassBubble? {
        let order = badges.map(\.id).reversed()
        for id in order {
            guard let bubble = bubbles[id] else { continue }
            if bubble.containsGlass(localPoint(point, in: bubble), allowance: 5) { return bubble }
        }
        return nil
    }
    private func localPoint(_ point: CGPoint, in bubble: ShowcaseGlassBubble) -> CGPoint {
        let visible = bubble.layer.presentation()?.position ?? bubble.center
        return CGPoint(x: point.x - visible.x + bubble.bounds.midX, y: point.y - visible.y + bubble.bounds.midY)
    }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        onMove != nil && bubble(at: point) != nil
    }
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, alpha > 0.01, onMove != nil,
              let bubble = bubble(at: point) else { return nil }
        let local = localPoint(point, in: bubble)
        return bubble.hitTest(local, with: event) ?? bubble
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        bubble(at: touch.location(in: self)) != nil
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // The glass's native recognizers continue receiving the same touch.
        // Scrolling waits until the captured drag has finished.
        if otherGestureRecognizer.view is UIScrollView { return false }
        return otherGestureRecognizer.view?.isDescendant(of: container) == true
    }

    @objc private func track(_ gesture: UILongPressGestureRecognizer) {
        let location = gesture.location(in: self)
        switch gesture.state {
        case .began:
            guard let bubble = bubble(at: location) else { return }
            bubble.freezeSettlement()
            activeID = bubble.id
            hasDragged = false
            originTouch = location
            originCenter = bubble.center
            target = bubble.center
            container.contentView.bringSubviewToFront(bubble)
            lockScrolling()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if !reduceMotion {
                let animator = UIDynamicAnimator(referenceView: container.contentView)
                let spring = UIAttachmentBehavior(item: bubble, attachedToAnchor: bubble.center)
                spring.length = 0
                spring.damping = 0.85
                spring.frequency = 4.5
                let item = UIDynamicItemBehavior(items: [bubble])
                item.allowsRotation = false
                item.resistance = 2
                spring.action = { [weak self, weak bubble] in
                    guard let self, let bubble else { return }
                    bubble.pull(towards: self.target)
                }
                dynamics = animator
                attachment = spring
                animator.addBehavior(item)
                animator.addBehavior(spring)
            }
        case .changed:
            guard let id = activeID, let bubble = bubbles[id] else { return }
            if hypot(location.x - originTouch.x, location.y - originTouch.y) > 3 { hasDragged = true }
            let desired = CGPoint(x: originCenter.x + location.x - originTouch.x,
                                  y: originCenter.y + location.y - originTouch.y)
            target = center(for: normalized(desired).constrained(width: bounds.width, size: avatarSize))
            if reduceMotion { bubble.center = target }
            else { attachment?.anchorPoint = target }
        case .ended:
            finishDrag(commit: hasDragged)
        case .cancelled, .failed:
            finishDrag(commit: false)
        default: break
        }
    }

    private func finishDrag(commit: Bool) {
        guard let id = activeID, let bubble = bubbles[id] else { unlockScrolling(); return }
        dynamics?.removeAllBehaviors()
        dynamics = nil
        attachment = nil
        activeID = nil
        unlockScrolling()
        let index = badges.firstIndex { $0.id == id } ?? 0
        let original = positions[id] ?? .initial(index)
        let others = badges.enumerated().filter { $0.element.id != id }.map { positions[$0.element.id] ?? .initial($0.offset) }
        let point = commit ? normalized(target).settled(others: others, width: bounds.width, size: avatarSize) : original
        let destination = center(for: point)
        if reduceMotion { bubble.center = destination; bubble.round() }
        else {
            let animator = UIViewPropertyAnimator(duration: 0.42, dampingRatio: 0.72) {
                bubble.center = destination
                bubble.round()
            }
            bubble.settling = animator
            animator.addCompletion { [weak self, weak bubble] _ in
                bubble?.settling = nil
                self?.setNeedsLayout()
            }
            animator.startAnimation()
        }
        if commit { onMove?(id, point) }
    }
    private func cancelDrag() { finishDrag(commit: false) }
    private func lockScrolling() {
        var parent = superview
        while let view = parent {
            if let scroll = view as? UIScrollView {
                lockedScroll = scroll
                scrollPanWasEnabled = scroll.panGestureRecognizer.isEnabled
                scroll.panGestureRecognizer.isEnabled = false
                return
            }
            parent = view.superview
        }
    }
    private func unlockScrolling() {
        if let lockedScroll { lockedScroll.panGestureRecognizer.isEnabled = scrollPanWasEnabled }
        lockedScroll = nil
    }
    func stop() {
        cancelDrag()
        dynamics?.removeAllBehaviors()
        dynamics = nil
        attachment = nil
        unlockScrolling()
        for bubble in bubbles.values {
            bubble.stopFloating()
            bubble.settling?.stopAnimation(true)
            bubble.settling = nil
        }
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop() } else { setNeedsLayout() }
    }
    private func accessibilityAction(_ name: String, id: String, dx: Double, dy: Double) -> UIAccessibilityCustomAction {
        UIAccessibilityCustomAction(name: L(name)) { [weak self] _ in
            guard let self, let index = self.badges.firstIndex(where: { $0.id == id }) else { return false }
            let p = self.positions[id] ?? .initial(index)
            let others = self.badges.enumerated().filter { $0.element.id != id }.map { self.positions[$0.element.id] ?? .initial($0.offset) }
            let next = ShowcaseBadgePosition(x: p.x + dx, y: p.y + dy).settled(others: others, width: self.bounds.width, size: self.avatarSize)
            self.onMove?(id, next)
            return true
        }
    }
}

private final class ShowcaseGlassBubble: UIView {
    let id: String
    let glass = UIVisualEffectView(effect: nil)
    private let icon = UIImageView()
    private var diameter: CGFloat = 52
    private var imageKey = ""
    private var styleKey = ""
    var settling: UIViewPropertyAnimator?
    private let floatingKey = "showcase.idleFloat"

    init(id: String) {
        self.id = id
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = false
        addSubview(glass)
        addSubview(icon)
        icon.isUserInteractionEnabled = false
        icon.contentMode = .scaleAspectFit
        isAccessibilityElement = true
        accessibilityTraits = [.button]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(badge: SocialBadge, diameter: CGFloat, clear: Bool, light: Bool, interactive: Bool) {
        let newImageKey = "\(badge.id)-\(badge.level)-\(diameter)-\(light)"
        if imageKey != newImageKey {
            let renderer = ImageRenderer(content: MedalView(kind: AchievementKind(rawValue: badge.id), level: badge.level, size: diameter * 36 / 52)
                .environment(\.colorScheme, light ? .light : .dark))
            renderer.scale = window?.screen.scale ?? UIScreen.main.scale
            icon.image = renderer.uiImage
            imageKey = newImageKey
        }
        let newStyleKey = "\(clear)-\(light)-\(interactive)"
        if styleKey != newStyleKey {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                let effect = UIGlassEffect(style: clear ? .clear : .regular)
                effect.isInteractive = interactive
                if clear { effect.tintColor = (light ? UIColor.white : UIColor.black).withAlphaComponent(0.12) }
                glass.effect = effect
                glass.cornerConfiguration = .capsule()
                glass.clipsToBounds = false
            } else { glass.effect = UIBlurEffect(style: light ? .systemUltraThinMaterialLight : .systemUltraThinMaterialDark) }
            #else
            glass.effect = UIBlurEffect(style: light ? .systemUltraThinMaterialLight : .systemUltraThinMaterialDark)
            #endif
            styleKey = newStyleKey
        }
        accessibilityLabel = AchievementKind(rawValue: badge.id)?.title ?? badge.id
        accessibilityValue = L("Уровень награды: \(badge.level)")
        accessibilityHint = interactive ? L("Удерживай и перетащи награду рядом с аватаркой") : nil
        if self.diameter != diameter || bounds.isEmpty {
            stopFloating()
            self.diameter = diameter
            bounds.size = CGSize(width: diameter * 2, height: diameter * 2)
            icon.bounds.size = CGSize(width: diameter * 36 / 52, height: diameter * 36 / 52)
            round()
        }
    }
    func round() {
        glass.transform = .identity
        glass.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        glass.center = CGPoint(x: bounds.midX, y: bounds.midY)
        icon.center = glass.center
        icon.transform = .identity
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {} else { glass.layer.cornerRadius = diameter / 2; glass.clipsToBounds = true }
        #else
        glass.layer.cornerRadius = diameter / 2
        glass.clipsToBounds = true
        #endif
    }
    func pull(towards target: CGPoint) {
        let dx = target.x - center.x, dy = target.y - center.y
        let lag = hypot(dx, dy)
        let amount = min(0.42, lag / max(1, diameter * 0.85))
        let angle = lag > 0.1 ? atan2(dy, dx) : 0
        let pull = min(lag * 0.18, diameter * 0.1)
        glass.bounds.size = CGSize(width: diameter * (1 + amount), height: diameter * (1 - amount * 0.14))
        glass.center = CGPoint(x: bounds.midX + cos(angle) * pull, y: bounds.midY + sin(angle) * pull)
        glass.transform = CGAffineTransform(rotationAngle: angle)
        icon.center = CGPoint(x: bounds.midX + cos(angle) * pull * 0.3, y: bounds.midY + sin(angle) * pull * 0.3)
        icon.transform = CGAffineTransform(scaleX: 1.06, y: 1.06)
    }
    func containsGlass(_ point: CGPoint, allowance: CGFloat) -> Bool {
        let local = convert(point, to: glass)
        let rx = glass.bounds.width / 2 + allowance, ry = glass.bounds.height / 2 + allowance
        let x = (local.x - glass.bounds.midX) / max(1, rx)
        let y = (local.y - glass.bounds.midY) / max(1, ry)
        return x * x + y * y <= 1
    }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { containsGlass(point, allowance: 5) }
    /// Additive Core Animation movement leaves the saved center untouched.
    /// No display-link or layout loop runs while a profile is idle.
    func startFloating() {
        guard layer.animation(forKey: floatingKey) == nil, settling == nil else { return }
        let seed = id.utf8.reduce(UInt64(0)) { ($0 &* 31) &+ UInt64($1) }
        let phase = Double(seed % 1024) / 1024 * 2 * Double.pi
        let unit = diameter / 52
        let animation = CAKeyframeAnimation(keyPath: "position")
        animation.values = (0...64).map { index in
            let angle = Double(index) / 64 * 2 * Double.pi
            return NSValue(cgPoint: CGPoint(x: CGFloat(sin(angle + phase) - sin(phase)) * 1.6 * unit,
                                           y: CGFloat(cos(angle) - 1) * 2.8 * unit))
        }
        animation.duration = 6.5 + Double(seed % 1800) / 1000
        animation.calculationMode = .cubic
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.isAdditive = true
        animation.repeatCount = .infinity
        layer.add(animation, forKey: floatingKey)
    }
    func stopFloating() { layer.removeAnimation(forKey: floatingKey) }

    func freezeSettlement() {
        let current = layer.presentation()?.position ?? center
        let wasSettling = settling != nil
        settling?.stopAnimation(true)
        settling = nil
        stopFloating()
        if wasSettling {
            layer.removeAllAnimations()
            glass.layer.removeAllAnimations()
            icon.layer.removeAllAnimations()
            round()
        }
        // Catch the visible floating position, rather than snapping to its anchor.
        center = current
    }
}

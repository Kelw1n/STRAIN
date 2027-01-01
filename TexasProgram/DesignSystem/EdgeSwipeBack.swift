import SwiftUI
import UIKit

extension View {
    /// Adds a rightward swipe to STRAIN presentations and their navigation stack.
    func edgeSwipeBack(allowsCenter: Bool = true, _ action: @escaping () -> Void) -> some View {
        modifier(EdgeSwipeBack(navigationOnly: false, allowsCenter: allowsCenter, action: action))
    }

    func navigationSwipeBack() -> some View {
        modifier(EdgeSwipeBack(navigationOnly: true, allowsCenter: true, action: nil))
    }

    func edgeBackSheet<Content: View>(
        isPresented: Binding<Bool>,
        allowsCenter: Bool = true,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().environment(\.isPushedScreen, false).edgeSwipeBack(allowsCenter: allowsCenter) { isPresented.wrappedValue = false }
        }
    }

    func edgeBackSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        allowsCenter: Bool = true,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in
            content(value).environment(\.isPushedScreen, false).edgeSwipeBack(allowsCenter: allowsCenter) { item.wrappedValue = nil }
        }
    }

    @ViewBuilder
    func zoomSource<ID: Hashable>(_ id: ID, in namespace: Namespace.ID, cornerRadius: CGFloat = 20) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(id: id, in: namespace) { source in
                source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func workoutZoomSource(_ origin: WorkoutZoomOrigin, in namespace: Namespace.ID?, cornerRadius: CGFloat = 20) -> some View {
        if let namespace {
            zoomSource(origin, in: namespace, cornerRadius: cornerRadius)
        } else {
            self
        }
    }

    @ViewBuilder
    func workoutCapsuleZoomSource(_ origin: WorkoutZoomOrigin, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            zoomSource(origin, in: namespace, cornerRadius: 28)
        } else {
            self
        }
    }

    @ViewBuilder
    func zoomTransition<ID: Hashable>(sourceID: ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            modifier(KeyboardDismissGuard())
                .navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }

    func zoomScreen<ID: Hashable, Destination: View>(
        isPresented: Binding<Bool>,
        sourceID: ID,
        in namespace: Namespace.ID,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Destination
    ) -> some View {
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
            if #available(iOS 18.0, *) {
                content()
                    .environment(\.isPushedScreen, false)
                    .zoomTransition(sourceID: sourceID, in: namespace)
            } else {
                content()
                    .environment(\.isPushedScreen, false)
                    .edgeSwipeBack { isPresented.wrappedValue = false }
            }
        }
    }

    func zoomScreen<Item: Identifiable, ID: Hashable, Destination: View>(
        item: Binding<Item?>,
        sourceID: @escaping (Item) -> ID,
        in namespace: Namespace.ID,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Destination
    ) -> some View {
        fullScreenCover(item: item, onDismiss: onDismiss) { value in
            if #available(iOS 18.0, *) {
                content(value)
                    .environment(\.isPushedScreen, false)
                    .zoomTransition(sourceID: sourceID(value), in: namespace)
            } else {
                content(value)
                    .environment(\.isPushedScreen, false)
                    .edgeSwipeBack { item.wrappedValue = nil }
            }
        }
    }
}

// Keep the lock through the hide animation, including interactive keyboard drags.
private struct KeyboardDismissGuard: ViewModifier {
    @State private var keyboardVisible = false

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(keyboardVisible)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                keyboardVisible = false
            }
    }
}

private struct EdgeSwipeBack: ViewModifier {
    let navigationOnly: Bool
    let allowsCenter: Bool
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        content.background(EdgePanInstaller(navigationOnly: navigationOnly, allowsCenter: allowsCenter, onBack: action))
    }
}

private struct EdgePanInstaller: UIViewRepresentable {
    let navigationOnly: Bool
    let allowsCenter: Bool
    let onBack: (() -> Void)?

    func makeUIView(context: Context) -> EdgePanView {
        let view = EdgePanView(frame: .zero)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: EdgePanView, context: Context) {
        view.navigationOnly = navigationOnly
        view.allowsCenter = allowsCenter
        view.onBack = onBack
    }

    static func dismantleUIView(_ view: EdgePanView, coordinator: Void) { view.uninstall() }
}

private final class EdgePanView: UIView, UIGestureRecognizerDelegate {
    var onBack: (() -> Void)?
    private weak var owner: UIViewController?
    var navigationOnly = false
    var allowsCenter = true
    private weak var destination: UINavigationController?
    private weak var topAtStart: UIViewController?
    private var fromEdge = false
    private var sheetTransition: SheetSwipeTransition?
    private var finishing = false
    private var dismissing = false
    private var swipeArmed = false
    private lazy var pan: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = self
        return recognizer
    }()

    override func didMoveToWindow() {
        super.didMoveToWindow()
        uninstall()
        guard window != nil else { return }
        finishing = false
        dismissing = false
        // The SwiftUI host is in the responder chain after the view is mounted.
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            var responder: UIResponder? = self.next
            while let current = responder {
                if let controller = current as? UIViewController, let host = controller.viewIfLoaded,
                   host.window === window, self.isDescendant(of: host) {
                    self.owner = controller
                    host.addGestureRecognizer(self.pan)
                    return
                }
                responder = current.next
            }
        }
    }

    func uninstall() {
        if !dismissing { sheetTransition?.restore() }
        sheetTransition = nil
        pan.view?.removeGestureRecognizer(pan)
        owner = nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let host = pan.view, let window, !finishing else { return false }
        // Decide at touch-down so hiding the keyboard cannot turn this drag into Back.
        guard window.keyboardLayoutGuide.layoutFrame.height <= window.safeAreaInsets.bottom else { return false }
        fromEdge = touch.location(in: host).x - host.bounds.minX <= 26
        guard fromEdge || allowsCenter else { return false }

        var responder = touch.view as UIResponder?
        var navigation: UINavigationController?
        while let current = responder {
            if let view = current as? UIView, !fromEdge {
                if view is UIControl || view is UITextView { return false }
                if let scroll = view as? UIScrollView,
                   scroll.alwaysBounceHorizontal || scroll.contentSize.width > scroll.bounds.width + 1 {
                    return false
                }
            }
            if let controller = current as? UIViewController {
                if controller.isBeingDismissed || controller.presentedViewController != nil { return false }
                navigation = navigation ?? (controller as? UINavigationController) ?? controller.navigationController
            }
            if current === owner { break }
            responder = current.next
        }

        destination = nil
        topAtStart = nil
        if let navigation, navigation.viewControllers.count > 1 {
            // UIKit can drive the navigation transition with the finger on newer iOS.
            if fromEdge, navigation.interactivePopGestureRecognizer?.isEnabled == true { return false }
            #if compiler(>=6.2)
            if #available(iOS 26.0, *), navigation.interactiveContentPopGestureRecognizer?.isEnabled == true {
                return false
            }
            #endif
            guard navigation.transitionCoordinator == nil else { return false }
            destination = navigation
            topAtStart = navigation.topViewController
            return true
        }
        return !navigationOnly
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let velocity = pan.velocity(in: pan.view)
        guard velocity.x > 0, velocity.x > abs(velocity.y) * 1.5 else { return false }
        if destination == nil, let controller = activePresentation()?.presentedViewController {
            return !controller.isBeingPresented && !controller.isBeingDismissed
        }
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if let scroll = otherGestureRecognizer.view as? UIScrollView {
            return otherGestureRecognizer === scroll.panGestureRecognizer
        }
        // Let the horizontal recognizer decide first when a sheet also has a drag handle.
        // Vertical touches fail our direction check and go to UIKit normally.
        guard !navigationOnly, otherGestureRecognizer is UIPanGestureRecognizer,
              !(otherGestureRecognizer is UIScreenEdgePanGestureRecognizer),
              let container = activePresentation()?.containerView, let view = otherGestureRecognizer.view
        else { return false }
        return view === container || view.isDescendant(of: container)
    }

    private func activePresentation() -> UIPresentationController? {
        func containingPresentation(_ controller: UIViewController) -> UIPresentationController? {
            guard controller.presentingViewController != nil,
                  let presentation = controller.presentationController,
                  presentation.presentedViewController === controller,
                  let surface = presentation.presentedView, isDescendant(of: surface)
            else { return nil }
            return presentation
        }

        var controller = owner
        while let current = controller {
            if let presentation = containingPresentation(current) { return presentation }
            controller = current.parent
        }

        // A SwiftUI sheet can host the gesture in a controller whose parent chain
        // ends before the presented controller. Find the surface by view ancestry.
        guard let root = window?.rootViewController else { return nil }
        var pending = [root]
        var visited: Set<ObjectIdentifier> = []
        while let current = pending.popLast() {
            guard visited.insert(ObjectIdentifier(current)).inserted else { continue }
            if let presentation = containingPresentation(current) { return presentation }
            pending.append(contentsOf: current.children)
            if let presented = current.presentedViewController { pending.append(presented) }
        }
        return nil
    }

    private func beginSheet() {
        guard let presentation = activePresentation() else { return }
        sheetTransition = SheetSwipeTransition(presentation: presentation)
    }

    private func dismissSheet(onBack: @escaping () -> Void, transition: SheetSwipeTransition? = nil) {
        let controller = transition?.controller ?? activePresentation()?.presentedViewController
        dismissing = true
        let complete = { [weak self] in
            transition?.restore()
            self?.sheetTransition = nil
            self?.finishing = false
            self?.dismissing = false
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { onBack() }
        }
        if let controller, controller.presentingViewController != nil {
            // The sheet has already moved offscreen. Skip UIKit's downward animation.
            controller.dismiss(animated: false, completion: complete)
        } else {
            complete()
        }
    }

    private func endSheet(finish: Bool, velocity: CGFloat) {
        guard !finishing else { return }
        finishing = true
        if finish, let onBack {
            if let sheetTransition {
                sheetTransition.settle(finish: true, velocity: velocity) { [weak self, weak sheetTransition] in
                    guard let self else { return }
                    dismissSheet(onBack: onBack, transition: sheetTransition)
                }
            } else {
                dismissSheet(onBack: onBack)
            }
        } else if let sheetTransition {
            sheetTransition.settle(finish: false, velocity: velocity) { [weak self, weak sheetTransition] in
                sheetTransition?.restore()
                self?.sheetTransition = nil
                self?.finishing = false
            }
        } else {
            finishing = false
        }
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let distance = recognizer.translation(in: window)
        switch recognizer.state {
        case .began, .changed:
            guard destination == nil, !navigationOnly, !UIAccessibility.isReduceMotionEnabled else { return }
            if recognizer.state == .began {
                swipeArmed = false
                beginSheet()
            }
            sheetTransition?.update(distance.x)
            let minimum: CGFloat = fromEdge ? 65 : 90
            let armedNow = distance.x >= minimum
            if armedNow != swipeArmed {
                swipeArmed = armedNow
                if armedNow { Haptics.soft(0.55) } else { Haptics.soft(0.28) }
            }

        case .ended:
            let speed = recognizer.velocity(in: window).x
            let minimum: CGFloat = fromEdge ? 65 : 90
            let shouldFinish = distance.x > abs(distance.y) * 1.5
                && (distance.x >= minimum || (distance.x >= minimum / 2 && speed >= 500))
            swipeArmed = false
            if let destination {
                guard shouldFinish, destination.topViewController === topAtStart,
                      destination.transitionCoordinator == nil else { return }
                Haptics.light(0.6)
                destination.popViewController(animated: true)
            } else if !navigationOnly {
                sheetTransition?.update(distance.x)
                if shouldFinish { Haptics.light(0.62) }
                endSheet(finish: shouldFinish, velocity: speed)
            }

        case .cancelled, .failed:
            swipeArmed = false
            if sheetTransition != nil { endSheet(finish: false, velocity: 0) }
        default:
            break
        }
    }
}

/// UIKit owns the sheet's geometry. The copy follows the gesture while an
/// empty layer mask hides the original without changing its layout or hit testing.
@MainActor
private final class SheetSwipeTransition {
    private(set) weak var controller: UIViewController?
    private weak var maskedView: UIView?
    private let copy: UIView
    private let dimmingView: UIView?
    private let hiddenMask = CALayer()
    private let originalMask: CALayer?
    private let travel: CGFloat
    private var distance: CGFloat = 0
    private var animator: UIViewPropertyAnimator?

    init?(presentation: UIPresentationController) {
        guard let presented = presentation.presentedView,
              let container = presentation.containerView,
              let window = presented.window, presented !== container, presented.isDescendant(of: container)
        else { return nil }

        // The direct child of the presentation container also contains the
        // system corners and drag handle. The dimming view is a sibling.
        var surface = presented
        while let parent = surface.superview, parent !== container {
            surface = parent
        }
        let frame = surface.convert(surface.bounds, to: window)
        let travel = window.bounds.maxX - frame.minX
        guard frame.intersects(window.bounds), !frame.isEmpty, travel > 0,
              let copy = surface.snapshotView(afterScreenUpdates: false)
        else { return nil }

        // Partial sheets have a separate material backdrop in the container.
        // Mask the whole presentation only if the presenting content lives outside it.
        let presenting = presentation.presentingViewController.viewIfLoaded
        let partialSheet = presentation is UISheetPresentationController
            && frame.minY > window.safeAreaInsets.top + 1
        let maskContainer = partialSheet && presenting?.isDescendant(of: container) == false
        let maskedView = maskContainer ? container : surface

        let dimmingView: UIView? = maskContainer ? UIView(frame: window.bounds) : nil
        dimmingView?.backgroundColor = UIColor.black.withAlphaComponent(0.18)
        dimmingView?.isUserInteractionEnabled = false
        dimmingView?.accessibilityElementsHidden = true

        controller = presentation.presentedViewController
        self.maskedView = maskedView
        self.copy = copy
        self.dimmingView = dimmingView
        originalMask = maskedView.layer.mask
        self.travel = travel
        copy.frame = frame
        copy.isUserInteractionEnabled = false
        copy.accessibilityElementsHidden = true
        copy.layer.cornerCurve = .continuous
        copy.layer.masksToBounds = false
        copy.layer.shadowColor = UIColor.black.cgColor
        copy.layer.shadowOffset = CGSize(width: -8, height: 0)
        copy.layer.shadowRadius = 22
        copy.layer.shadowOpacity = 0
        hiddenMask.frame = maskedView.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let dimmingView { window.addSubview(dimmingView) }
        window.addSubview(copy)
        maskedView.layer.mask = hiddenMask
        CATransaction.commit()
    }

    func update(_ distance: CGFloat) {
        self.distance = min(travel, max(0, distance))
        let progress = self.distance / travel
        let scale = 1 - 0.032 * progress
        UIView.performWithoutAnimation {
            copy.transform = CGAffineTransform(translationX: self.distance, y: 0).scaledBy(x: scale, y: scale)
            copy.layer.shadowOpacity = Float(0.28 * (1 - progress))
            dimmingView?.alpha = 1 - progress
        }
    }

    func settle(finish: Bool, velocity: CGFloat, completion: @escaping () -> Void) {
        let targetDistance = finish ? travel : 0
        guard distance != targetDistance else {
            completion()
            return
        }
        let remaining = max(abs(targetDistance - distance), 44)
        let speed = finish ? velocity : -velocity
        let spring = UISpringTimingParameters(
            dampingRatio: finish ? 0.94 : 0.84,
            initialVelocity: CGVector(dx: min(3, max(0, speed / remaining)), dy: 0)
        )
        let animator = UIViewPropertyAnimator(duration: 0.30, timingParameters: spring)
        self.animator = animator
        animator.addAnimations { [copy, dimmingView] in
            if finish {
                copy.transform = CGAffineTransform(translationX: targetDistance, y: 0).scaledBy(x: 0.96, y: 0.96)
                copy.alpha = 0.85
            } else {
                copy.transform = .identity
                copy.alpha = 1
            }
            copy.layer.shadowOpacity = 0
            dimmingView?.alpha = finish ? 0 : 1
        }
        animator.addCompletion { [weak self] _ in
            self?.animator = nil
            completion()
        }
        animator.startAnimation()
    }

    func restore() {
        if animator?.state == .active { animator?.stopAnimation(true) }
        animator = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        copy.removeFromSuperview()
        dimmingView?.removeFromSuperview()
        if let maskedView, maskedView.layer.mask === hiddenMask { maskedView.layer.mask = originalMask }
        CATransaction.commit()
    }
}


enum WorkoutZoomOrigin: Hashable {
    case bar
    case card
}

private struct WorkoutZoomKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

private struct PushedScreenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var workoutZoom: Namespace.ID? {
        get { self[WorkoutZoomKey.self] }
        set { self[WorkoutZoomKey.self] = newValue }
    }

    var isPushedScreen: Bool {
        get { self[PushedScreenKey.self] }
        set { self[PushedScreenKey.self] = newValue }
    }
}

/// A screen can be presented by itself or pushed into an existing stack.
/// A pushed screen must not install a second UINavigationController.
struct ScreenNavigationStack<Content: View>: View {
    @Environment(\.isPushedScreen) private var isPushed
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    @ViewBuilder
    var body: some View {
        if isPushed {
            content.environment(\.isPushedScreen, false)
        } else {
            NavigationStack { content.environment(\.isPushedScreen, false) }
        }
    }
}

extension View {
    /// UIKit owns the interactive back transition, including gesture cancellation.
    func navigationScreen<Destination: View>(
        isPresented: Binding<Bool>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Destination
    ) -> some View {
        navigationDestination(isPresented: isPresented) {
            content().environment(\.isPushedScreen, true)
        }
        .onChange(of: isPresented.wrappedValue) { wasPresented, presented in
            if wasPresented && !presented { onDismiss?() }
        }
    }

    func navigationScreen<Item: Identifiable, Destination: View>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Destination
    ) -> some View {
        modifier(ItemNavigationScreen(item: item, onDismiss: onDismiss, destination: content))
    }
}


private struct ItemNavigationScreen<Item: Identifiable, Destination: View>: ViewModifier {
    @Binding var item: Item?
    let onDismiss: (() -> Void)?
    let destination: (Item) -> Destination
    @State private var retained: Item?

    func body(content: Content) -> some View {
        content.navigationDestination(isPresented: Binding(
            get: { item != nil },
            set: { if !$0 { item = nil } }
        )) {
            if let value = item ?? retained {
                destination(value).environment(\.isPushedScreen, true)
            }
        }
        .onChange(of: item?.id, initial: true) { previous, current in
            if let item { retained = item }
            if previous != nil && current == nil { onDismiss?() }
        }
    }
}

// Only pushed destinations use this control. Modal roots own their close buttons.
extension View {
    @ViewBuilder func strainBackButton() -> some View {
        if #available(iOS 26.0, *) {
            modifier(PlainNavigationBack())
        } else {
            self
        }
    }
}

private struct PlainNavigationBack: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.ink)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Назад"))
                }
            }
            .background(PopGestureSupport().allowsHitTesting(false))
    }
}

// SwiftUI may disable interactive pop when replacing the back item.
// Keep UIKit's transition, recognizers and delegates, including zoom dismissal.
private struct PopGestureSupport: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let nav = navigationController, nav.viewControllers.count > 1,
                  let top = nav.topViewController, view.isDescendant(of: top.view) else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = true
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                nav.interactiveContentPopGestureRecognizer?.isEnabled = true
            }
            #endif
        }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}
}

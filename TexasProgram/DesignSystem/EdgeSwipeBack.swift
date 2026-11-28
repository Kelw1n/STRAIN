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
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().edgeSwipeBack { isPresented.wrappedValue = false }
        }
    }

    func edgeBackSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { value in
            content(value).edgeSwipeBack { item.wrappedValue = nil }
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
        // On completion the window-owned copy outlives this hosting view.
        if !dismissing { sheetTransition?.remove(restoreSurface: true) }
        sheetTransition = nil
        pan.view?.removeGestureRecognizer(pan)
        owner = nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let host = pan.view, window != nil, !finishing else { return false }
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
        return velocity.x > 0 && velocity.x > abs(velocity.y) * 1.5
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if let scroll = otherGestureRecognizer.view as? UIScrollView {
            return otherGestureRecognizer === scroll.panGestureRecognizer
        }
        return false
    }

    private func presentedSurface() -> UIView? {
        var controller = owner
        while let current = controller {
            if let presentation = current.presentationController,
               presentation.presentedViewController === current, let surface = presentation.presentedView {
                return surface
            }
            controller = current.parent
        }
        return pan.view
    }

    private func endSheet(finish: Bool, velocity: CGFloat) {
        guard !finishing else { return }
        finishing = true
        if finish, let onBack {
            dismissing = true
            if let sheetTransition {
                // UIKit can fade its own backdrop during dismissal. The original sheet
                // is hidden and only the independently animated copy is visible.
                sheetTransition.settle(finish: true, velocity: velocity)
                onBack()
            } else {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) { onBack() }
            }
        } else if let sheetTransition {
            sheetTransition.settle(finish: false, velocity: velocity) { [weak self] in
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
            if recognizer.state == .began, let surface = presentedSurface() {
                sheetTransition = SheetSwipeTransition(surface: surface)
            }
            sheetTransition?.update(distance.x)

        case .ended:
            let speed = recognizer.velocity(in: window).x
            let minimum: CGFloat = fromEdge ? 65 : 90
            let shouldFinish = distance.x > abs(distance.y) * 1.5
                && (distance.x >= minimum || (distance.x >= minimum / 2 && speed >= 500))
            if let destination {
                guard shouldFinish, destination.topViewController === topAtStart,
                      destination.transitionCoordinator == nil else { return }
                destination.popViewController(animated: true)
            } else if !navigationOnly {
                sheetTransition?.update(distance.x)
                endSheet(finish: shouldFinish, velocity: speed)
            }

        case .cancelled, .failed:
            if sheetTransition != nil { endSheet(finish: false, velocity: 0) }
        default:
            break
        }
    }
}

/// UIKit owns the real presentation. An independent visual copy moves during
/// the gesture, so the system's sheet layout cannot pull it down or snap it back.
@MainActor
private final class SheetSwipeTransition {
    private weak var surface: UIView?
    private let snapshot: UIView
    private let originalAlpha: CGFloat
    private let travel: CGFloat
    private let animator: UIViewPropertyAnimator
    private var progress: CGFloat = 0

    init?(surface: UIView) {
        guard let window = surface.window,
              let snapshot = surface.snapshotView(afterScreenUpdates: false) else { return nil }
        let frame = surface.convert(surface.bounds, to: window)
        let travel = window.bounds.maxX - frame.minX
        guard travel > 0, !frame.isEmpty else { return nil }

        self.surface = surface
        self.snapshot = snapshot
        originalAlpha = surface.alpha
        self.travel = travel
        animator = UIViewPropertyAnimator(duration: 0.34, curve: .linear) {
            snapshot.transform = CGAffineTransform(translationX: travel, y: 0)
        }
        snapshot.frame = frame
        snapshot.isUserInteractionEnabled = false
        snapshot.accessibilityElementsHidden = true
        UIView.performWithoutAnimation {
            window.addSubview(snapshot)
            surface.alpha = 0
        }
        animator.startAnimation()
        animator.pauseAnimation()
    }

    func update(_ distance: CGFloat) {
        progress = min(1, max(0, distance / travel))
        animator.fractionComplete = progress
    }

    func settle(finish: Bool, velocity: CGFloat, completion: (() -> Void)? = nil) {
        if (finish && progress == 1) || (!finish && progress == 0) {
            remove(restoreSurface: !finish)
            completion?()
            return
        }
        animator.isReversed = !finish
        let remaining = max(abs((finish ? 1 : 0) - progress) * travel, 44)
        let directionalSpeed = finish ? velocity : -velocity
        let spring = UISpringTimingParameters(
            dampingRatio: 1,
            initialVelocity: CGVector(dx: min(3, max(0, directionalSpeed / remaining)), dy: 0)
        )
        // Keep the visual copy alive even when SwiftUI removes the original immediately.
        animator.addCompletion { [self] _ in
            remove(restoreSurface: !finish)
            completion?()
        }
        animator.continueAnimation(withTimingParameters: spring, durationFactor: 1)
    }

    func remove(restoreSurface: Bool) {
        if animator.state == .active { animator.stopAnimation(true) }
        UIView.performWithoutAnimation {
            snapshot.removeFromSuperview()
            if restoreSurface || surface?.window == nil { surface?.alpha = originalAlpha }
        }
    }
}

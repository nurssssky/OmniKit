import UIKit

@MainActor
private final class ProbeDetail: UIViewController {
    let zoomKey: ZoomKey

    init(key: ZoomKey) {
        zoomKey = key
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Owned fixture only") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemIndigo
        title = "Owned detail"
    }
}

@MainActor
private final class ProbeZoomAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    let registry: ZoomSourceRegistry<UIView>
    let key: ZoomKey
    let popping: Bool
    let observed: (ZoomGeometry?) -> Void

    init(registry: ZoomSourceRegistry<UIView>, key: ZoomKey, popping: Bool,
         observed: @escaping (ZoomGeometry?) -> Void) {
        self.registry = registry
        self.key = key
        self.popping = popping
        self.observed = observed
    }

    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        0.4
    }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        guard let fromController = context.viewController(forKey: .from),
              let toController = context.viewController(forKey: .to),
              let from = context.view(forKey: .from) ?? fromController.view,
              let to = context.view(forKey: .to) ?? toController.view else {
            observed(nil)
            context.completeTransition(false)
            return
        }

        let container = context.containerView
        let finalFrame = context.finalFrame(for: toController)
        to.frame = finalFrame
        if popping, from.superview === container {
            container.insertSubview(to, belowSubview: from)
        } else {
            container.addSubview(to)
        }
        to.layoutIfNeeded()
        from.layoutIfNeeded()

        let sourceHost = popping ? to : from
        let detail = popping ? from : to
        let detailFrame = detail.convert(detail.bounds, to: container)

        // On pop, re-resolve the current parent's source after it is mounted
        // in the actual transition container. Do not retain a push snapshot.
        let geometry = registry.geometry(for: key, detail: detailFrame, popping: popping) { marker in
            guard let window = container.window, marker.window === window,
                  marker.isDescendant(of: sourceHost),
                  !marker.isHidden, marker.alpha > 0 else { return nil }
            let frame = marker.convert(marker.bounds, to: container)
            guard !frame.intersection(container.bounds).isEmpty else { return nil }
            return frame
        }

        let oldFromAlpha = from.alpha
        let oldToAlpha = to.alpha
        func finish(_ snapshot: UIView? = nil) {
            snapshot?.removeFromSuperview()
            from.alpha = oldFromAlpha
            to.alpha = oldToAlpha
            let cancelled = context.transitionWasCancelled
            if cancelled { to.removeFromSuperview() }
            context.completeTransition(!cancelled)
        }

        guard let geometry,
              let snapshot = detail.snapshotView(afterScreenUpdates: !popping),
              let start = geometry.frame(at: 0),
              let end = geometry.frame(at: 1) else {
            // No current source in this owned fixture: degrade to a fade,
            // not a zoom from a stale or unrelated source rect.
            observed(nil)
            if !popping { to.alpha = 0 }
            UIView.animate(withDuration: transitionDuration(using: context),
                           animations: {
                               if self.popping { from.alpha = 0 } else { to.alpha = oldToAlpha }
                           }, completion: { _ in finish() })
            return
        }

        observed(geometry)
        snapshot.frame = start
        snapshot.clipsToBounds = true
        // The source host stays behind the moving detail surface.
        // Neither the rest-state source nor detail receives a style modifier.
        if popping { from.alpha = 0 } else { to.alpha = 0 }
        container.addSubview(snapshot)
        UIView.animate(withDuration: transitionDuration(using: context),
                       delay: 0, options: [.curveLinear],
                       animations: { snapshot.frame = end },
                       completion: { _ in finish(snapshot) })
    }
}

// Explicitly owned UINavigationController; no swizzle, no interception of
// an application's delegate, no SwiftUI.NavigationStack integration claim.
@MainActor
final class OwnedNavigationZoomProbe: NSObject, UINavigationControllerDelegate {
    private let registry = ZoomSourceRegistry<UIView>()
    private let root = UIViewController()
    let navigationController: UINavigationController
    let firstKey: ZoomKey
    let secondKey: ZoomKey
    private var sources: [ZoomKey: (UIView, ZoomSourceRegistry<UIView>.Registration)] = [:]
    private(set) var lastGeometry: ZoomGeometry?
    private(set) var fallbackCount = 0

    override init() {
        let scope = UUID()
        firstKey = ZoomKey(scope: scope, namespace: "one", id: 1)
        secondKey = ZoomKey(scope: scope, namespace: "two", id: 1)
        navigationController = UINavigationController(rootViewController: root)
        super.init()
        root.title = "Matched source probe"
        root.view.backgroundColor = .systemBackground
        installSource(firstKey, frame: CGRect(x: 20, y: 120, width: 100, height: 80), color: .systemOrange)
        installSource(secondKey, frame: CGRect(x: 180, y: 240, width: 100, height: 80), color: .systemBlue)
        navigationController.delegate = self
    }

    func installSource(_ key: ZoomKey, frame: CGRect, color: UIColor) {
        let old = sources[key]
        let tile = UIView(frame: frame)
        tile.backgroundColor = color
        root.view.addSubview(tile)
        let token = registry.register(tile, for: key)
        sources[key] = (tile, token)
        if let old {
            // Re-register first: simulates recycling with delayed teardown
            // of the old source. The token must leave the new source intact.
            old.0.removeFromSuperview()
            registry.unregister(old.1)
        }
    }

    func removeSource(_ key: ZoomKey) {
        guard let source = sources.removeValue(forKey: key) else { return }
        source.0.removeFromSuperview()
        registry.unregister(source.1)
    }

    func push(_ key: ZoomKey) {
        navigationController.pushViewController(ProbeDetail(key: key), animated: true)
    }

    func pop() {
        navigationController.popViewController(animated: true)
    }

    func navigationController(_ navigationController: UINavigationController,
                              animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController)
        -> UIViewControllerAnimatedTransitioning? {
        guard navigationController === self.navigationController else { return nil }
        let detail = operation == .push ? toVC : fromVC
        guard operation == .push || operation == .pop,
              let detail = detail as? ProbeDetail else { return nil }
        return ProbeZoomAnimator(registry: registry, key: detail.zoomKey, popping: operation == .pop) { [weak self] geometry in
            self?.lastGeometry = geometry
            if geometry == nil { self?.fallbackCount += 1 }
        }
    }

    // Owned, synchronous geometry check on real UIKit views. No transition
    // animation or window scene is required for conversion between views in
    // this same controller's view hierarchy. An actual animated run is separate.
    func verifySourceConversion() {
        root.view.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
        let detail = root.view.bounds
        func frame(_ marker: UIView) -> CGRect? {
            guard marker.isDescendant(of: root.view) else { return nil }
            return marker.convert(marker.bounds, to: root.view)
        }
        let first = registry.geometry(for: firstKey, detail: detail, popping: false, frame: frame)!
        let second = registry.geometry(for: secondKey, detail: detail, popping: false, frame: frame)!
        precondition(first.start == CGRect(x: 20, y: 120, width: 100, height: 80))
        precondition(second.start == CGRect(x: 180, y: 240, width: 100, height: 80))
        let moved = CGRect(x: 50, y: 330, width: 90, height: 90)
        installSource(firstKey, frame: moved, color: .systemOrange)
        precondition(registry.geometry(for: firstKey, detail: detail, popping: true, frame: frame)?.end == moved)
        removeSource(firstKey)
        precondition(registry.geometry(for: firstKey, detail: detail, popping: true, frame: frame) == nil)
        precondition(registry.geometry(for: secondKey, detail: detail, popping: false, frame: frame) == second)
        // Leave the fixture in its initial state for a later visual run.
        installSource(firstKey, frame: first.start, color: .systemOrange)
    }
}

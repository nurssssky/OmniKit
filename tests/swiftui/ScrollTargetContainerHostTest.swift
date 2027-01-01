// Joined with the actual private TargetState in the host test only.
// These shapes fill unused UIKit APIs; no gesture or paging is simulated.
private struct HostPan {
    enum State { case possible, began, ended, failed, cancelled }
    var state: State { fatalError("unexpected pan read") }
    func velocity(in view: UIScrollView) -> CGPoint { fatalError("unexpected velocity read") }
}
private struct HostRate { let rawValue: CGFloat }
private extension UIScrollView {
    var panGestureRecognizer: HostPan { fatalError("unexpected gesture read") }
    var isPagingEnabled: Bool {
        get { fatalError("unexpected paging read") }
        set { fatalError("unexpected paging write") }
    }
    var decelerationRate: HostRate { HostRate(rawValue: 0.998) }
    var alwaysBounceHorizontal: Bool { false }
    var alwaysBounceVertical: Bool { false }
}

private final class ContextLog {
    var values: [ScrollTargetBehaviorContext] = []
}
private struct Witness: ScrollTargetBehavior {
    let log: ContextLog
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        log.values.append(context)
    }
}

@main
private struct HostTest {
    @MainActor static func main() {
        let scroll = UIScrollView()
        scroll.contentSize = CGSize(width: 640, height: 1080)
        scroll.bounds = CGRect(x: 0, y: 0, width: 320, height: 480)
        let log = ContextLog()
        let witness = Witness(log: log)
        var state = TargetState()
        var checks = 0, failures = 0
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition { failures += 1; print("FAIL: \(label)") }
        }
        func deliver() {
            state.apply(witness, to: scroll, frames: [], environment: EnvironmentValues())
        }
        func sample(_ count: Int, _ width: CGFloat, _ height: CGFloat, _ label: String) {
            deliver()
            check(log.values.count == count, "\(label) callback count")
            check(log.values.last?.containerSize == CGSize(width: width, height: height), "\(label) public container size")
        }
        sample(1, 320, 480, "zero insets")
        scroll.adjustedContentInset = UIEdgeInsets(top: 44, left: 20, bottom: 34, right: 10)
        sample(2, 290, 402, "only adjusted insets changed")
        sample(2, 290, 402, "unchanged layout")
        scroll.contentOffset = CGPoint(x: 12, y: 18)
        sample(2, 290, 402, "offset-only change")
        scroll.bounds.size = CGSize(width: 340, height: 500)
        sample(3, 310, 422, "viewport resize")
        check(log.values.last?.originalTarget.rect == scroll.bounds, "unchanged native target coordinates")
        check(log.values.last?.contentSize == scroll.contentSize, "content size not inset")
        check(scroll.offsets.isEmpty, "witness does not move scroll")
        scroll.adjustedContentInset = .zero
        sample(4, 340, 500, "insets removed")
        guard failures == 0 else { print("\(failures)/\(checks) failed"); exit(1) }
        print("SCROLL_TARGET_CONTAINER_PASS: \(checks) public context and delivery checks (host only)")
    }
}

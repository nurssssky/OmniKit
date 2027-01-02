import SwiftUI
import UIKit
import OmniKitScrollPhaseTypes

@main
private struct ScrollPhaseValuesHostClient {
    // SwiftUI documents a frozen enum with these five cases. Exercise
    // exhaustive switching from a separately compiled source client.
    static func name(_ phase: ScrollPhase) -> String {
        switch phase {
        case .idle: return "idle"
        case .tracking: return "tracking"
        case .interacting: return "interacting"
        case .decelerating: return "decelerating"
        case .animating: return "animating"
        }
    }

    @MainActor static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ info: String) {
            checks += 1
            if !condition() { fatalError(info) }
        }
        let phases: [ScrollPhase] = [.idle, .tracking, .interacting, .decelerating, .animating]
        check(phases.map(name) == ["idle", "tracking", "interacting", "decelerating", "animating"], "public enum cases")
        check(Set(phases).count == 5, "Hashable cases")
        for phase in phases {
            // Apple explicitly defines this property as phase != .idle.
            check(phase.isScrolling == (phase != .idle), "isScrolling: \(name(phase))")
        }

        // The owner supplies flags directly to an ordinary value-shaped
        // test adapter. Check the two public modifier signatures and the
        // exact context snapshots their real closures deliver, without
        // attempting to simulate native UIKit gesture timing or velocity.
        var simple: [(ScrollPhase, ScrollPhase)] = []
        var detailed: [(ScrollPhase, ScrollPhase, ScrollPhaseChangeContext)] = []
        let observeSimple = hostPhaseObserver { old, new in simple.append((old, new)) }
        let observeDetailed = hostPhaseObserver { old, new, context in detailed.append((old, new, context)) }
        let scroll = UIScrollView()
        scroll.bounds = CGRect(x: 0, y: 29, width: 140, height: 190)
        scroll.contentSize = CGSize(width: 350, height: 720)
        func observe() { observeSimple(scroll); observeDetailed(scroll) }
        observe()
        check(simple.isEmpty && detailed.isEmpty, "initial idle is not a phase change")
        scroll.isDragging = true; observe(); observe()
        check(simple.count == 1 && detailed.count == 1, "unchanged phase deduplication")
        check(simple[0].0 == .idle && simple[0].1 == .interacting, "simple phase arguments")
        check(detailed[0].0 == .idle && detailed[0].1 == .interacting, "detailed phase arguments")
        check(detailed[0].2.geometry.contentOffset == CGPoint(x: 0, y: 29), "phase context offset")
        check(detailed[0].2.geometry.containerSize == CGSize(width: 140, height: 190), "phase context container")
        // The documented velocity shape is Optional<CGVector>; its native
        // values/timing are deliberately not asserted using fake input.
        let _: CGVector? = detailed[0].2.velocity
        scroll.bounds.size.height = 195; observe()
        check(simple.count == 1 && detailed.count == 1, "geometry-only change is not a phase change")
        scroll.isDragging = false; observe()
        check(simple.count == 2 && detailed.count == 2, "return to idle")
        check(simple[1].0 == .interacting && simple[1].1 == .idle, "simple idle arguments")
        check(detailed[1].0 == .interacting && detailed[1].1 == .idle, "detailed idle arguments")
        check(detailed[1].2.geometry.containerSize.height == 195 && detailed[0].2.geometry.containerSize.height == 190,
              "retained context independent of later geometry")
        print("SCROLL_PHASE_VALUES_HOST_PASS checks=\(checks) ios_build=not-tested")
    }
}

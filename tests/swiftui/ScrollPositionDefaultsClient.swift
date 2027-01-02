import Foundation
import SwiftUI
import ScrollPositionHostProvider

// Separate client: exercise default-argument lookup and inference through
// the provider's compiled public module, rather than same-file overloads.
@main
struct ScrollPositionDefaultsClient {
    static func main() {
        var assertions = 0
        var failed: [String] = []
        func check(_ condition: Bool, _ defect: String) {
            assertions += 1
            if !condition { failed.append(defect) }
        }
        // The public initializers allow omitting idType and infer Never
        // (no tracked target type). Exercise all six source entry points
        // directly, not a local convenience overload.
        let defaults: [(ScrollPosition, ScrollPosition, ScrollPosition)] = [
            (ScrollPosition(), ScrollPosition(idType: Never.self), ScrollPosition(idType: Int.self)),
            (ScrollPosition(edge: .bottom), ScrollPosition(idType: Never.self, edge: .bottom),
             ScrollPosition(idType: Int.self, edge: .bottom)),
            (ScrollPosition(point: CGPoint(x: 7, y: 8)),
             ScrollPosition(idType: Never.self, point: CGPoint(x: 7, y: 8)),
             ScrollPosition(idType: Int.self, point: CGPoint(x: 7, y: 8))),
            (ScrollPosition(x: 7, y: 8), ScrollPosition(idType: Never.self, x: 7, y: 8),
             ScrollPosition(idType: Int.self, x: 7, y: 8)),
            (ScrollPosition(x: 7), ScrollPosition(idType: Never.self, x: 7),
             ScrollPosition(idType: Int.self, x: 7)),
            (ScrollPosition(y: 8), ScrollPosition(idType: Never.self, y: 8),
             ScrollPosition(idType: Int.self, y: 8))
        ]
        for (inferred, never, int) in defaults {
            check(inferred == never && never == inferred, "default ID type is not Never")
            check(inferred != int && int != inferred, "explicit ID type lost")
            check(!inferred.isPositionedByUser && inferred.viewID == nil,
                  "initial default position unexpectedly has user or ID state")
        }
        check(defaults[0].0.point == nil && defaults[0].0.edge == nil, "automatic starts unpositioned")
        check(defaults[1].0.edge == .bottom && defaults[1].0.point == nil, "edge initial state")
        check(defaults[2].0.point == CGPoint(x: 7, y: 8) && defaults[2].0 == defaults[3].0,
              "point/two-axis initial state")
        check(defaults[4].0.x == 7 && defaults[4].0.y == nil, "single x initial state")
        check(defaults[5].0.x == nil && defaults[5].0.y == 8, "single y initial state")
        var copy = defaults[1].0
        copy.isPositionedByUser = true
        check(copy.edge == nil && defaults[1].0.edge == .bottom, "copy/reset affected original")
        copy.scrollTo(y: 8)
        check(copy == defaults[5].0 && !copy.isPositionedByUser, "ID type or ownership lost on scroll command")
        copy.scrollTo(id: "row", anchor: .center)
        check(copy.viewID(type: String.self) == "row" && copy.point == nil,
              "programmatic ID after using no default tracked type")

        if failed.isEmpty {
            print("SCROLL_POSITION_DEFAULTS_PASS initializers=6 assertions=\(assertions)")
        } else {
            for defect in failed { print("SCROLL_POSITION_DEFAULTS_FAIL: \(defect)") }
            exit(1)
        }
    }
}

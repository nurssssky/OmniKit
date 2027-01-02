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

        // The tracked type stays Never even when scrollTo(id:) is called
        // with different concrete ID types. AnyHashable canonicalizes equal
        // numeric values across types, but this position exposes the original
        // existential and typed lookup, so those positions are distinguishable.
        var signed = ScrollPosition()
        var unsigned = ScrollPosition()
        signed.scrollTo(id: Int(17), anchor: .center)
        unsigned.scrollTo(id: UInt(17), anchor: .center)
        check(signed.viewID(type: Int.self) == 17 && signed.viewID(type: UInt.self) == nil,
              "signed ID must retain concrete type")
        check(unsigned.viewID(type: UInt.self) == 17 && unsigned.viewID(type: Int.self) == nil,
              "unsigned ID must retain concrete type")
        check(signed != unsigned && unsigned != signed,
              "different observable ID types considered equal")
        check(signed == signed && signed != ScrollPosition(),
              "same value and absent ID controls")
        var same = ScrollPosition()
        same.scrollTo(id: Int(17), anchor: .center)
        check(signed == same && same == signed, "equal concrete IDs considered unequal")
        same.scrollTo(id: Int(18), anchor: .center)
        check(signed != same && same != signed, "different concrete values considered equal")
        same.scrollTo(id: Int(17), anchor: .top)
        check(signed != same && same != signed, "different anchors considered equal")

        // Further concrete numeric types whose equal values AnyHashable
        // intentionally canonicalizes. The accessor still exposes each type.
        var narrow = ScrollPosition(idType: Int.self)
        var wide = narrow
        narrow.scrollTo(id: Int8(17))
        wide.scrollTo(id: Int16(17))
        check(narrow.viewID(type: Int8.self) == 17 && wide.viewID(type: Int16.self) == 17
              && narrow.viewID(type: Int16.self) == nil && wide.viewID(type: Int8.self) == nil,
              "small integer ID type lost")
        check(narrow != wide && wide != narrow, "integer widths considered equal")
        narrow.scrollTo(id: Float(17))
        wide.scrollTo(id: Double(17))
        check(narrow.viewID(type: Float.self) == 17 && wide.viewID(type: Double.self) == 17
              && narrow.viewID(type: Double.self) == nil && wide.viewID(type: Float.self) == nil,
              "floating ID type lost")
        check(narrow != wide && wide != narrow, "floating widths considered equal")

        if failed.isEmpty {
            print("SCROLL_POSITION_DEFAULTS_PASS initializers=6 assertions=\(assertions)")
        } else {
            for defect in failed { print("SCROLL_POSITION_DEFAULTS_FAIL: \(defect)") }
            exit(1)
        }
    }
}

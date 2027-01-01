import Foundation
import SwiftUI

@main
struct ViewAlignedAxisLimitTest {
    static func main() {
        typealias Behavior = ViewAlignedScrollTargetBehavior
        typealias Limit = Behavior.LimitBehavior
        let viewport = CGSize(width: 100, height: 100)
        let regularFrames = (0..<10).map { index in
            CGRect(x: index * 100, y: index * 100, width: 100, height: 100)
        }
        let shortFrames = (0..<10).map { index in
            CGRect(x: index * 100, y: index * 100, width: 60, height: 60)
        }
        var failures: [String] = []
        var assertions = 0
        func check(_ condition: Bool, _ label: String) {
            assertions += 1
            if !condition { failures.append(label) }
        }
        func context(_ axes: Axis.Set, _ horizontal: UserInterfaceSizeClass?, _ vertical: UserInterfaceSizeClass?,
                     original: CGPoint = .zero, frames: [CGRect] = [], rtl: Bool = false) -> ScrollTargetBehaviorContext {
            var environment = EnvironmentValues()
            environment.horizontalSizeClass = horizontal
            environment.verticalSizeClass = vertical
            environment.layoutDirection = rtl ? .rightToLeft : .leftToRight
            return ScrollTargetBehaviorContext(originalTarget: ScrollTarget(rect: CGRect(origin: original, size: viewport)),
                                               velocity: .zero, contentSize: CGSize(width: 1000, height: 1000),
                                               containerSize: viewport, axes: axes, environment: environment, targets: frames)
        }
        func snapped(_ behavior: Behavior, _ context: ScrollTargetBehaviorContext, _ proposed: CGPoint) -> CGPoint {
            var target = ScrollTarget(rect: CGRect(origin: proposed, size: viewport))
            behavior.updateTarget(&target, context: context)
            return target.rect.origin
        }
        func limited(_ behavior: Behavior, _ context: ScrollTargetBehaviorContext) -> Bool {
            behavior.properties(context: ScrollTargetBehaviorPropertiesContext(environment: context.environment, axes: context.axes)).limitsScrolls
        }

        let classes: [(String, UserInterfaceSizeClass?)] = [("nil", nil), ("compact", .compact), ("regular", .regular)]
        let axesList: [(String, Axis.Set)] = [("none", []), ("horizontal", .horizontal), ("vertical", .vertical), ("both", [.horizontal, .vertical])]
        let proposed = CGPoint(x: 879, y: 859)
        let automatic = Behavior(limitBehavior: .automatic)
        for (hName, h) in classes {
            for (vName, v) in classes {
                for (axesName, axes) in axesList {
                    let sample = context(axes, h, v, frames: regularFrames)
                    let limitedX = axes.contains(.horizontal) && h == .compact
                    let limitedY = axes.contains(.vertical) && v == .compact
                    let expected = CGPoint(x: axes.contains(.horizontal) ? (limitedX ? 300 : 900) : proposed.x,
                                           y: axes.contains(.vertical) ? (limitedY ? 300 : 900) : proposed.y)
                    let actual = snapped(automatic, sample, proposed)
                    let label = "automatic axes=\(axesName) h=\(hName) v=\(vName)"
                    check(actual == expected, "\(label): expected \(expected), got \(actual)")
                    check(limited(automatic, sample) == (limitedX || limitedY), "\(label): limitsScrolls inconsistent with active axes")
                }
            }
        }

        // The existing explicit limit counts are independent of size class.
        for (name, policy, expected): (String, Limit, CGFloat) in [
            ("always", .always, 300), ("few", .alwaysByFew, 300), ("one", .alwaysByOne, 100), ("never", .never, 900)
        ] {
            let behavior = Behavior(limitBehavior: policy)
            for (_, axes) in axesList {
                let sample = context(axes, .regular, .compact, frames: regularFrames)
                let point = CGPoint(x: axes.contains(.horizontal) ? expected : proposed.x,
                                    y: axes.contains(.vertical) ? expected : proposed.y)
                check(snapped(behavior, sample, proposed) == point, "explicit \(name) altered")
                check(limited(behavior, sample) == (policy != .never), "explicit \(name) property altered")
            }
        }

        // Mixed axes with a reverse drag preserve the existing nearest-item
        // and limit index math, while using the correct class for each axis.
        let reverse = context([.horizontal, .vertical], .compact, .regular,
                              original: CGPoint(x: 800, y: 800), frames: regularFrames)
        check(snapped(automatic, reverse, .zero) == CGPoint(x: 500, y: 0), "reverse mixed axis limit")
        let reverseOther = context([.horizontal, .vertical], .regular, .compact,
                                   original: CGPoint(x: 800, y: 800), frames: regularFrames)
        check(snapped(automatic, reverseOther, .zero) == CGPoint(x: 0, y: 500), "reverse other mixed axis limit")

        // The existing anchor geometry and RTL interpretation remain intact.
        let center = Behavior(limitBehavior: .never, anchor: .center)
        let centerContext = context([.horizontal, .vertical], .compact, .compact, frames: shortFrames)
        check(snapped(center, centerContext, CGPoint(x: 875, y: 875)) == CGPoint(x: 880, y: 880), "center anchor changed")
        let rtl = context(.horizontal, .regular, .regular, frames: shortFrames, rtl: true)
        check(snapped(Behavior(limitBehavior: .never), rtl, CGPoint(x: 875, y: 75)) == CGPoint(x: 860, y: 75), "RTL leading anchor changed")
        let none = context([.horizontal, .vertical], .compact, .compact)
        check(snapped(automatic, none, proposed) == proposed, "empty targets altered proposal")

        if failures.isEmpty {
            print("VIEW_ALIGNED_AXIS_LIMIT_PASS assertions=\(assertions) automatic=axis_specific mixed=independent inactive=untouched explicit=preserved anchor=preserved")
        } else {
            for failure in failures { print("VIEW_ALIGNED_AXIS_LIMIT_DEFECT: \(failure)") }
            print("VIEW_ALIGNED_AXIS_LIMIT_FAILED failures=\(failures.count)/\(assertions)")
            exit(1)
        }
    }
}

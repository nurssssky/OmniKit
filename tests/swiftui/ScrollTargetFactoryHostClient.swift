import SwiftUI
import OmniKitScrollTargetTypes

@main
private struct ScrollTargetFactoryHostClient {
    // Same constrained static-member inference used in the public SwiftUI
    // modifier's generic behavior argument, but in a separate client module.
    static func inferred<B: ScrollTargetBehavior>(_ behavior: B) -> B { behavior }

    static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ label: String) {
            checks += 1
            if !condition() { fatalError(label) }
        }
        let pair = makeFactoryContexts(axes: [.horizontal, .vertical])
        let horizontal = makeFactoryContexts(axes: .horizontal)
        let proposed = ScrollTarget(rect: CGRect(x: 875, y: 875, width: 100, height: 100))
        func verify<B: ScrollTargetBehavior>(_ behavior: B, at expected: CGPoint,
                                             limited: Bool, label: String) {
            var target = proposed
            behavior.updateTarget(&target, context: pair.0)
            check(target.rect.origin == expected, "\(label): origin \(target.rect.origin)")
            check(target.rect.size == proposed.rect.size && target.anchor == proposed.anchor,
                  "\(label): unrelated target fields")
            check(behavior.properties(context: pair.1).limitsScrolls == limited,
                  "\(label): limit policy")
            target = proposed
            behavior.updateTarget(&target, context: horizontal.0)
            check(target.rect.origin == CGPoint(x: expected.x, y: proposed.rect.minY),
                  "\(label): inactive axis changed")
        }

        // Compile all five Apple-documented declarative factory forms with
        // an unqualified member expression. Their existing implementations
        // should receive exactly the intended limit and anchor arguments.
        let paging = inferred(.paging)
        let standard = inferred(.viewAligned)
        let one = inferred(.viewAligned(limitBehavior: .alwaysByOne))
        let centered = inferred(.viewAligned(anchor: .center))
        let combined = inferred(.viewAligned(limitBehavior: .alwaysByOne, anchor: .center))
        check(type(of: paging) == PagingScrollTargetBehavior.self, "paging concrete type")
        check(type(of: standard) == ViewAlignedScrollTargetBehavior.self, "view-aligned concrete type")
        verify(paging, at: CGPoint(x: 900, y: 900), limited: true, label: "paging")
        verify(standard, at: CGPoint(x: 300, y: 900), limited: true, label: "default")
        verify(one, at: CGPoint(x: 100, y: 100), limited: true, label: "one")
        verify(centered, at: CGPoint(x: 280, y: 880), limited: true, label: "centered automatic")
        verify(combined, at: CGPoint(x: 80, y: 80), limited: true, label: "centered one")
        verify(inferred(.viewAligned(anchor: nil)), at: CGPoint(x: 300, y: 900),
               limited: true, label: "explicit nil anchor")
        verify(inferred(.viewAligned(limitBehavior: .never, anchor: nil)),
               at: CGPoint(x: 900, y: 900), limited: false, label: "never / nil anchor")

        // Type erasure and explicit constructor clients remain compatible.
        var erased = AnyScrollTargetBehavior(.paging)
        check(erased.base is PagingScrollTargetBehavior, "erased paging concrete type")
        verify(erased, at: CGPoint(x: 900, y: 900), limited: true, label: "erased paging")
        let unboundedCentered = inferred(.viewAligned(limitBehavior: .never, anchor: .center))
        erased.base = unboundedCentered
        check(erased.base is ViewAlignedScrollTargetBehavior, "erased view-aligned concrete type")
        verify(erased, at: CGPoint(x: 880, y: 880), limited: false, label: "erased center")
        verify(PagingScrollTargetBehavior(), at: CGPoint(x: 900, y: 900), limited: true,
               label: "paging init")
        verify(ViewAlignedScrollTargetBehavior(limitBehavior: .never, anchor: .center),
               at: CGPoint(x: 880, y: 880), limited: false, label: "explicit init")
        print("SCROLL_TARGET_FACTORY_HOST_PASS checks=\(checks) forms=5 ios_build=not-tested")
    }
}

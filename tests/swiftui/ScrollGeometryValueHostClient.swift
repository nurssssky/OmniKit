import SwiftUI
import UIKit
import OmniKitScrollGeometryTypes

@main
private struct ScrollGeometryValueHostClient {
    @MainActor static func main() {
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ info: String) {
            checks += 1
            if !condition() { fatalError(info) }
        }
        let geometry = ScrollGeometry(contentOffset: CGPoint(x: 12, y: 34),
                                      contentSize: CGSize(width: 500, height: 900),
                                      contentInsets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0),
                                      containerSize: CGSize(width: 100, height: 140))
        check(geometry.bounds == CGRect(x: 12, y: 34, width: 100, height: 140), "interior no-inset bounds")
        check(geometry.visibleRect == geometry.bounds, "interior no-inset visible rect")
        var copy = geometry
        copy.contentOffset.y = -10
        check(copy != geometry && copy.contentOffset.y == -10, "negative offset retained")
        copy = geometry
        copy.contentSize.height = 1234
        check(copy != geometry && copy.contentSize.height == 1234, "content size retained")
        copy = geometry
        copy.contentInsets.top = 15
        copy.contentInsets.trailing = 7
        check(copy != geometry && copy.containerSize == geometry.containerSize, "insets did not shrink container")
        copy = geometry
        copy.containerSize.width = 120
        check(copy != geometry && copy.containerSize.width == 120, "container size retained")
        check(geometry.contentOffset.y == 34 && geometry.contentSize.height == 900 &&
              geometry.contentInsets.top == 0 && geometry.containerSize.width == 100, "value copy changed original")

        // Read actual provider samples from the owned host adapter, without
        // evaluating native UIKit layout. Observe adjusted inset conversion
        // and full container size, including a direction change.
        let scroll = UIScrollView()
        scroll.bounds = CGRect(x: -13, y: -7, width: 300, height: 400)
        scroll.contentSize = CGSize(width: 700, height: 900)
        scroll.adjustedContentInset = UIEdgeInsets(top: 7, left: 13, bottom: 17, right: 23)
        let ltr = hostScrollGeometry(scroll)
        check(ltr.contentOffset == CGPoint(x: -13, y: -7), "sample offset")
        check(ltr.contentSize == scroll.contentSize && ltr.containerSize == scroll.bounds.size, "sample raw sizes")
        check(ltr.contentInsets == EdgeInsets(top: 7, leading: 13, bottom: 17, trailing: 23), "LTR adjusted insets")
        scroll.effectiveUserInterfaceLayoutDirection = .rightToLeft
        let rtl = hostScrollGeometry(scroll)
        check(rtl.contentInsets == EdgeInsets(top: 7, leading: 23, bottom: 17, trailing: 13), "RTL adjusted insets")
        check(rtl.contentOffset == ltr.contentOffset && rtl.containerSize == ltr.containerSize, "direction preserves coordinates")

        // Invoke the actual modifier closure through the host adapter. Two
        // optional layers distinguish no initial observation from a valid
        // transformed nil; callbacks only occur for changes, in order.
        var changes: [(Int?, Int?)] = []
        let observe = hostGeometryObserver({ sample -> Int? in
            sample.contentOffset.y < 0 ? nil : Int(sample.contentOffset.y / 10)
        }, { old, new in changes.append((old, new)) })
        scroll.contentOffset.y = -2; observe(scroll)
        scroll.contentOffset.y = -1; observe(scroll)
        check(changes.isEmpty, "initial or unchanged nil emitted")
        scroll.contentOffset.y = 1; observe(scroll)
        scroll.contentOffset.y = 4; observe(scroll)
        check(changes.count == 1 && changes[0].0 == nil && changes[0].1 == 0, "nil to value")
        scroll.contentOffset.y = 15; observe(scroll)
        check(changes.count == 2 && changes[1].0 == 0 && changes[1].1 == 1, "changed value")
        scroll.contentOffset.y = -1; observe(scroll)
        check(changes.count == 3 && changes[2].0 == 1 && changes[2].1 == nil, "value to nil")
        scroll.contentOffset.y = -2; observe(scroll)
        check(changes.count == 3, "unchanged nil re-emitted")
        // A second view owns its own sample; it must not inherit the first.
        var secondChanges = 0
        let second = hostGeometryObserver({ $0.contentOffset.y }, { _, _ in secondChanges += 1 })
        scroll.contentOffset.y = 25; second(scroll)
        check(secondChanges == 0, "independent initial sample")
        scroll.contentOffset.y = 26; second(scroll)
        check(secondChanges == 1, "independent changed sample")
        check(changes.count == 3, "observer state crossed views")
        print("SCROLL_GEOMETRY_VALUE_HOST_PASS checks=\(checks) ios_build=not-tested")
    }
}

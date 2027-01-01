import SwiftUI
import UIKit

private final class FrameSizes {
    var counted = CGSize.zero
    var custom = CGSize.zero
    var whole = CGSize.zero
    var host = CGSize.zero
}

extension SwiftUIClient {
    @MainActor
    static func verifyContainerFrames() {
        let sizes = FrameSizes()
        func fixture(width: CGFloat, margin: CGFloat?) -> some View {
            ScrollView {
                VStack(spacing: 0) {
                    Color.red.frame(height: 17)
                        .containerRelativeFrame(.horizontal, count: 4, span: 2, spacing: 8)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { _, size in sizes.counted = size }
                    Color.green
                        .containerRelativeFrame([.horizontal, .vertical]) { length, axis in
                            axis == .horizontal ? length / 3 : length / 2
                        }
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { _, size in sizes.custom = size }
                    Color.orange.frame(width: 19)
                        .containerRelativeFrame(.vertical)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { _, size in sizes.whole = size }
                    Color.yellow.frame(width: 50, height: 170)
                }
            }
            .frame(width: width, height: 120)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .contentMargins(.vertical, EdgeInsets(top: 6, leading: 0, bottom: 14, trailing: 0), for: .scrollContent)
            .contentMargins(.vertical, 3, for: .scrollIndicators)
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let host = UIHostingController(rootView: fixture(width: 140, margin: 10))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            runFrames(for: 0.15)
        }
        flush()
        guard let scroll = host.view.subviews.compactMap({ $0 as? UIScrollView }).first else {
            preconditionFailure("Missing hosted scroll view")
        }
        precondition(scroll.contentInset == UIEdgeInsets(top: 6, left: 10, bottom: 14, right: 10),
                     "insets=\(scroll.contentInset)")
        precondition(scroll.verticalScrollIndicatorInsets.top == 3 && scroll.verticalScrollIndicatorInsets.bottom == 3)
        precondition(scroll.contentOffset == CGPoint(x: -10, y: -6), "start=\(scroll.contentOffset)")
        precondition(sizes.counted == CGSize(width: 56, height: 17), "count=\(sizes.counted)")
        precondition(sizes.custom == CGSize(width: 40, height: 50), "custom=\(sizes.custom)")
        precondition(sizes.whole == CGSize(width: 19, height: 100), "whole=\(sizes.whole)")
        // Layout must settle even if SwiftUI resets the UIKit insets
        // while it fits the newly sized rows.
        var resets = 0
        let observation = scroll.observe(\.contentInset, options: [.old, .new]) { _, change in
            if change.oldValue != change.newValue { resets += 1 }
        }
        runFrames(for: 0.1)
        observation.invalidate()
        precondition(resets == 0, "Margin feedback loop: \(resets)")
        scroll.setContentOffset(CGPoint(x: -10, y: 80), animated: false)
        host.rootView = fixture(width: 180, margin: 6)
        flush()
        precondition(scroll.contentOffset.y == 80 && scroll.contentInset.left == 6)
        precondition(sizes.counted.width == 80 && sizes.custom.width == 56)
        host.rootView = fixture(width: 180, margin: nil)
        flush()
        precondition(scroll.contentInset.left == 0 && scroll.contentInset.top == 6)
        precondition(sizes.counted.width == 86 && sizes.custom.width == 60)
        scroll.contentInset.bottom = 22
        host.view.removeFromSuperview()
        // Check the adapter's synchronous restoration. A later native
        // SwiftUI layout may reapply its own default to the detached view.
        precondition(scroll.contentInset == UIEdgeInsets(top: 0, left: 0, bottom: 22, right: 0),
                     "restored=\(scroll.contentInset)")
        runFrames(for: 0.08)
        precondition(scroll.contentInset.top == 0 && scroll.contentInset.left == 0)
        precondition(scroll.verticalScrollIndicatorInsets.top == 0 && scroll.verticalScrollIndicatorInsets.bottom == 0)

        let plain = UIHostingController(rootView:
            Color.purple.containerRelativeFrame([.horizontal, .vertical])
                .onGeometryChange(for: CGSize.self) { $0.size } action: { _, size in sizes.host = size }
                .frame(width: 55, height: 35)
        )
        window.addSubview(plain.view)
        plain.view.frame = CGRect(x: 0, y: 0, width: 240, height: 180)
        plain.view.layoutIfNeeded()
        runFrames(for: 0.10)
        precondition(sizes.host == CGSize(width: 240, height: 180), "host=\(sizes.host)")
        plain.view.removeFromSuperview()
        print("SWIFTUI_CONTAINER_PASS width=56,80,86 custom=40x50 height=100 host=240x180 offset=80 margins=restored")
    }
}

import Foundation
import SwiftUI
import UIKit

// Owned native source-linked fixture. Uses UIKit's real adjustedContentInset
// after creating a controller safe area; it does not fake or override UIKit
// metrics, and is not part of the ordinary packaged modern-client harness.
@MainActor
func verifyContainerMarginsSafeAreaDirect() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
    let controller = UIViewController()
    window.rootViewController = controller
    controller.view.frame = window.bounds
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 15, left: 20, bottom: 9, right: 10)
    let scroll = UIScrollView(frame: controller.view.bounds)
    scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    scroll.contentSize = CGSize(width: 640, height: 480)
    scroll.contentInsetAdjustmentBehavior = .always
    controller.view.addSubview(scroll)
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    func settle() {
        window.setNeedsLayout()
        controller.view.setNeedsLayout()
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))
        window.layoutIfNeeded()
    }
    func close(_ value: CGFloat, _ expected: CGFloat, _ label: String) {
        precondition(abs(value - expected) <= 0.5, "\(label): got \(value), expected \(expected)")
    }
    func check(_ actual: CGSize, _ expected: CGSize, _ label: String) {
        close(actual.width, expected.width, "\(label) width")
        close(actual.height, expected.height, "\(label) height")
    }
    func usable(_ extent: CGSize, _ insets: UIEdgeInsets) -> CGSize {
        CGSize(width: extent.width - insets.left - insets.right,
               height: extent.height - insets.top - insets.bottom)
    }
    func adjustment() -> UIEdgeInsets {
        let actual = scroll.adjustedContentInset, raw = scroll.contentInset
        return UIEdgeInsets(top: actual.top - raw.top, left: actual.left - raw.left,
                            bottom: actual.bottom - raw.bottom, right: actual.right - raw.right)
    }
    let margins = ContainerMargins(top: 6, leading: 12, bottom: 4, trailing: 8)
    let declaredLTR = UIEdgeInsets(top: 6, left: 12, bottom: 4, right: 8)
    scroll.semanticContentAttribute = .forceLeftToRight
    scroll.contentInset = declaredLTR
    settle()
    let safe = adjustment()
    precondition(safe.left > 0 && safe.right > 0 && safe.top > 0 && safe.bottom > 0,
                 "Native fixture must observe real nonzero adjusted safe area, got \(safe)")
    let expectedLTR = usable(scroll.bounds.size, scroll.adjustedContentInset)
    check(margins.size(in: scroll), expectedLTR, "declared LTR")
    check(ContainerMargins().size(in: scroll), expectedLTR, "undeclared LTR")

    scroll.contentInset = .zero
    settle()
    let resetSafe = adjustment()
    close(resetSafe.top, safe.top, "reset safe top")
    close(resetSafe.left, safe.left, "reset safe left")
    close(resetSafe.bottom, safe.bottom, "reset safe bottom")
    close(resetSafe.right, safe.right, "reset safe right")
    check(margins.size(in: scroll), expectedLTR, "transient reset")
    check(ContainerMargins().size(in: scroll), usable(scroll.bounds.size, scroll.adjustedContentInset),
          "undeclared reset")
    var viewport = margins
    viewport.viewport = CGSize(width: scroll.bounds.width + 20, height: scroll.bounds.height + 30)
    check(viewport.size(in: scroll), CGSize(width: expectedLTR.width + 20, height: expectedLTR.height + 30),
          "declared viewport")

    scroll.semanticContentAttribute = .forceRightToLeft
    let declaredRTL = UIEdgeInsets(top: 6, left: 8, bottom: 4, right: 12)
    scroll.contentInset = declaredRTL
    settle()
    precondition(scroll.effectiveUserInterfaceLayoutDirection == .rightToLeft)
    check(margins.size(in: scroll), usable(scroll.bounds.size, scroll.adjustedContentInset), "declared RTL")
    let one = ContainerMargins(leading: 12)
    // Leading is physically right in RTL; other edges use actual UIKit values.
    scroll.contentInset = UIEdgeInsets(top: 3, left: 5, bottom: 0, right: 12)
    settle()
    let expectedPartial = usable(scroll.bounds.size, scroll.adjustedContentInset)
    scroll.contentInset.right = 0
    settle()
    check(one.size(in: scroll), expectedPartial, "partial RTL reset")

    // Negative manual margins remain valid signed values. Setting a declared
    // value should agree with the platform's actual adjusted inset in steady state.
    scroll.semanticContentAttribute = .forceLeftToRight
    let negative = ContainerMargins(top: -6, leading: -12, bottom: -4, trailing: -8)
    scroll.contentInset = UIEdgeInsets(top: -6, left: -12, bottom: -4, right: -8)
    settle()
    check(negative.size(in: scroll), usable(scroll.bounds.size, scroll.adjustedContentInset), "negative LTR")
    print("CONTAINER_MARGINS_SAFEAREA_DIRECT_PASS safeArea=nonzero LTR=adjusted RTL=adjusted reset=stable partial=adjusted negative=preserved viewport=preferred")
}

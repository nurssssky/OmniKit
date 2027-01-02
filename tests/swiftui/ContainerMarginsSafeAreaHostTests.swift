import Foundation

// Minimal host-only type shapes for the actual ContainerMargins source. The
// adjusted/content inset pairs below model UIKit's documented additive safe
// area adjustment. No sizing implementation is duplicated.
enum Edge {
    struct Set: OptionSet {
        let rawValue: Int
        static let top = Self(rawValue: 1), leading = Self(rawValue: 2)
        static let bottom = Self(rawValue: 4), trailing = Self(rawValue: 8)
        static let all: Self = [.top, .bottom, .leading, .trailing]
    }
}
struct EdgeInsets { var top, leading, bottom, trailing: CGFloat }
enum UIUserInterfaceLayoutDirection { case leftToRight, rightToLeft }
struct UIEdgeInsets: Equatable {
    var top: CGFloat = 0
    var left: CGFloat = 0
    var bottom: CGFloat = 0
    var right: CGFloat = 0
}
struct UIScrollView {
    var bounds = CGRect(x: 0, y: 0, width: 200, height: 150)
    var effectiveUserInterfaceLayoutDirection: UIUserInterfaceLayoutDirection = .leftToRight
    var contentInset: UIEdgeInsets
    var adjustedContentInset: UIEdgeInsets
}

@main
struct ContainerMarginsSafeAreaHostTests {
    @MainActor
    static func main() {
        var failures = 0
        func check(_ actual: CGSize, _ width: CGFloat, _ height: CGFloat, _ label: String) {
            guard actual == CGSize(width: width, height: height) else {
                failures += 1
                print("CONTAINER_MARGINS_SAFEAREA_FAIL \(label): got \(actual), expected \(width)x\(height)")
                return
            }
        }
        let declared = ContainerMargins(top: 6, leading: 12, bottom: 4, trailing: 8)
        // Physical safe-area contributions are top15, left20, bottom9, right10.
        let steady = UIScrollView(contentInset: .init(top: 6, left: 12, bottom: 4, right: 8),
                                  adjustedContentInset: .init(top: 21, left: 32, bottom: 13, right: 18))
        check(declared.size(in: steady), 150, 116, "declared plus safe area")
        // If SwiftUI temporarily restores the manually assigned contentInsets,
        // the additional safe-area component remains. Measurement stays stable.
        let reset = UIScrollView(contentInset: .init(),
                                 adjustedContentInset: .init(top: 15, left: 20, bottom: 9, right: 10))
        check(declared.size(in: reset), 150, 116, "manual inset reset")
        let partialReset = UIScrollView(contentInset: .init(top: 3, left: 5, bottom: 0, right: 11),
                                        adjustedContentInset: .init(top: 18, left: 25, bottom: 9, right: 21))
        check(declared.size(in: partialReset), 150, 116, "transient manual changes")

        // Undeclared edges still use actual adjusted insets. One declared
        // logical edge selects a different physical safe-area delta in RTL.
        let one = ContainerMargins(leading: 12)
        check(one.size(in: partialReset), 147, 123, "partial LTR")
        var rtl = partialReset
        rtl.effectiveUserInterfaceLayoutDirection = .rightToLeft
        check(one.size(in: rtl), 153, 123, "partial RTL")
        check(declared.size(in: rtl), 150, 116, "asymmetric RTL both edges")
        check(ContainerMargins().size(in: partialReset), 154, 123, "undeclared unchanged")

        // A declared viewport remains preferred over transient scroll bounds.
        var viewport = declared
        viewport.viewport = CGSize(width: 230, height: 180)
        check(viewport.size(in: reset), 180, 146, "declared viewport")

        // Negative manual margins are permitted by the existing behavior;
        // preserve signed values and add only UIKit's safe-area contribution.
        let negative = ContainerMargins(top: -6, leading: -12, bottom: -4, trailing: -8)
        let negativeSteady = UIScrollView(contentInset: .init(top: -6, left: -12, bottom: -4, right: -8),
                                          adjustedContentInset: .init(top: 9, left: 8, bottom: 5, right: 2))
        check(negative.size(in: negativeSteady), 190, 136, "negative margins")
        check(negative.size(in: reset), 190, 136, "negative margins after reset")

        let noAdjustment = UIScrollView(contentInset: .init(top: 6, left: 12, bottom: 4, right: 8),
                                        adjustedContentInset: .init(top: 6, left: 12, bottom: 4, right: 8))
        check(declared.size(in: noAdjustment), 180, 140, "zero safe-area parity")
        check(ContainerMargins().size(in: noAdjustment), 180, 140, "ordinary actual inset parity")
        // MarginEdits applying() ignores nonfinite writes. A declaration
        // rejected by the write path must also be ignored by the measurement
        // path, using the actual adjusted inset for that one physical edge.
        let rejected = ContainerMargins(top: .nan, leading: .infinity,
                                        bottom: -.infinity, trailing: .nan)
        check(rejected.size(in: partialReset), 154, 123, "nonfinite declarations ignored")
        check(rejected.size(in: rtl), 154, 123, "nonfinite declarations RTL")
        let mixed = ContainerMargins(top: 6, leading: .infinity, bottom: .nan, trailing: 8)
        check(mixed.size(in: partialReset), 157, 120, "finite siblings LTR")
        check(mixed.size(in: rtl), 151, 120, "finite siblings RTL")
        check(mixed.size(in: reset), 162, 120, "finite siblings after reset")

        // Run the real writer, then model the safe-area contribution to
        // its result. Both the unmodified measurement and the declared-margin
        // measurement must agree with the insets that were actually chosen.
        var edits = MarginEdits()
        let proposed: [MarginEdits.Side: CGFloat] = [\.top: 6, \.left: .infinity,
                                                     \.bottom: .nan, \.right: 8]
        let applied = edits.applying(proposed, to: partialReset.contentInset)
        precondition(applied == UIEdgeInsets(top: 6, left: 5, bottom: 0, right: 8),
                     "The writer must reject nonfinite assignments")
        let appliedView = UIScrollView(contentInset: applied,
                                       adjustedContentInset: .init(top: applied.top + 15,
                                                                   left: applied.left + 20,
                                                                   bottom: applied.bottom + 9,
                                                                   right: applied.right + 10))
        check(mixed.size(in: appliedView), 157, 120, "writer-measurement consistency")
        check(ContainerMargins().size(in: appliedView), 157, 120, "actual applied insets")
        let restored = edits.applying([:], to: applied)
        precondition(restored == partialReset.contentInset, "Restore only actual writes")

        // The existing writer ignores nil and nonfinite declarations. They
        // must not claim an edge from a nested writer or supply a viewport
        // of their own when they contributed no content margin.
        let originalViewport = CGSize(width: 175, height: 128)
        let differentViewport = CGSize(width: 550, height: 410)
        let inherited = ContainerMargins(viewport: originalViewport)
        let empty = select(.all, nil, .automatic, inherited, differentViewport)
        func expect(_ ok: Bool, _ label: String) {
            if !ok { failures += 1; print("CONTAINER_MARGIN_OWNERSHIP_FAIL " + label) }
        }
        expect(empty.content.isEmpty && empty.indicators.isEmpty, "nil claimed edges")
        expect(empty.margins == inherited, "nil replaced inherited viewport")
        let invalid = EdgeInsets(top: .nan, leading: .infinity, bottom: -.infinity, trailing: .nan)
        let ignored = select(.all, invalid, .automatic, inherited, differentViewport)
        expect(ignored.content.isEmpty && ignored.indicators.isEmpty, "rejected entries claimed edges")
        expect(ignored.margins == inherited, "rejected entries changed inherited environment")
        // A valid outer top/trailing remains dominant; only the rejected
        // bottom/leading must remain available, independently by placement.
        let proposedMixed = EdgeInsets(top: 0, leading: .infinity, bottom: .nan, trailing: -4)
        let inside = EdgeInsets(top: 3, leading: 7, bottom: 11, trailing: 13)
        for placement in [ContentMarginPlacement.automatic, .scrollContent, .scrollIndicators] {
            let outer = select(.all, proposedMixed, placement, inherited, differentViewport)
            let accepted: Edge.Set = [.top, .trailing]
            let content: Edge.Set = placement == .scrollIndicators ? [] : accepted
            let indicators: Edge.Set = placement == .scrollContent ? [] : accepted
            expect(outer.content == content && outer.indicators == indicators, "mixed masks")
            expect(outer.margins.contentEdges == content &&
                   outer.margins.indicatorEdges == indicators, "inherited masks")
            expect(outer.margins.viewport == (content.isEmpty ? originalViewport : differentViewport),
                   "viewport belongs to applied content")
            let inner = select(.all, inside, .automatic, outer.margins, nil)
            expect(inner.content == Edge.Set.all.subtracting(content) &&
                   inner.indicators == Edge.Set.all.subtracting(indicators), "nested writer ownership")
            expect(inner.margins.top == (content.isEmpty ? 3 : 0) &&
                   inner.margins.leading == 7 && inner.margins.bottom == 11 &&
                   inner.margins.trailing == (content.isEmpty ? 13 : -4), "nested finite declarations")
        }

        guard failures == 0 else {
            print("CONTAINER_MARGINS_SAFEAREA_HOST_FAIL failures=\(failures)")
            exit(1)
        }
        print("CONTAINER_MARGINS_SAFEAREA_HOST_PASS declared=safe-area-added reset=stable partial=adjusted RTL=logical negative=preserved viewport=preferred zero=unchanged nonfinite=ignored nested=finite-edges-only")
    }
}

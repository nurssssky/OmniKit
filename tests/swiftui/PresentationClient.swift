import SwiftUI
import UIKit

private final class SizingLog {
    var measured: [CGSize] = []
    var retained: PresentationSizingRoot?
}

private struct PaddedPresentation: PresentationSizing {
    let log: SizingLog

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let intrinsic = root.sizeThatFits(.unspecified)
        log.measured.append(intrinsic)
        log.retained = root
        return ProposedViewSize(width: intrinsic.width + 12, height: intrinsic.height + 8)
    }
}

private struct PopoverItem: Identifiable {
    let id: Int
}

extension SwiftUIClient {
    @MainActor
    static func verifyPresentationSizing() {
        let log = SizingLog()
        let child = Color.orange.frame(width: 31, height: 17)
        func measure<S: PresentationSizing>(_ sizing: S, _ proposal: ProposedViewSize = .unspecified) -> CGSize? {
            let host = UIHostingController(rootView: child.presentationSizing(sizing))
            let bounds = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 240))
            return host.sizeThatFits(in: bounds)
        }
        let custom = measure(PaddedPresentation(log: log))
        precondition(custom == CGSize(width: 43, height: 25) && log.measured.first == CGSize(width: 31, height: 17),
                     "custom=\(String(describing: custom)), measured=\(log.measured)")
        precondition(log.retained?.sizeThatFits(.unspecified) == .zero)
        let offered = ProposedViewSize(width: 120, height: 80)
        precondition(measure(.automatic, offered) == CGSize(width: 120, height: 80))
        precondition(measure(.fitted, offered) == CGSize(width: 31, height: 17))
        precondition(measure(.form.fitted(horizontal: false, vertical: true), offered) == CGSize(width: 120, height: 17))
        precondition(measure(.page.fitted(horizontal: true, vertical: false), offered) == CGSize(width: 31, height: 80))
        precondition(measure(.form, .init(width: 700, height: 800)) == CGSize(width: 540, height: 620))
        precondition(measure(.page, .init(width: 800, height: 210)) == CGSize(width: 768, height: 210))

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 220))
        func fixture(width: CGFloat, height: CGFloat) -> some View {
            Color.purple.frame(width: width, height: height)
                .presentationSizing(.fitted.sticky(horizontal: true))
        }
        let host = UIHostingController(rootView: fixture(width: 145, height: 80))
        host.modalPresentationStyle = .formSheet
        host.preferredContentSize = CGSize(width: 50, height: 60)
        window.addSubview(host.view)
        host.view.frame = window.bounds
        func flush() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            runFrames(for: 0.06)
        }
        flush()
        precondition(host.preferredContentSize == CGSize(width: 145, height: 80), "preferred=\(host.preferredContentSize)")
        host.rootView = fixture(width: 96, height: 70)
        flush()
        precondition(host.preferredContentSize == CGSize(width: 145, height: 70), "sticky=\(host.preferredContentSize)")
        host.view.removeFromSuperview()
        precondition(host.preferredContentSize == CGSize(width: 50, height: 60))
        print("SWIFTUI_SIZING_PASS custom=43x25 fitted=31x17 form=540x620 page=768x210 sticky=145x70 restored=true")
    }

    @MainActor
    static func verifyPopovers() {
        let base = Color.red.frame(width: 32, height: 18)
        let hidden = base.popover(isPresented: .constant(false)) { Color.purple }
            .popover(item: .constant(nil as PopoverItem?)) { item in Text(String(item.id)) }
        let pixels = ImageRenderer(content: base).uiImage?.pngData()
        precondition(pixels != nil && ImageRenderer(content: hidden).uiImage?.pngData() == pixels)
        print("SWIFTUI_POPOVER_PASS bool=closed item=nil pixels=equal")
    }
}

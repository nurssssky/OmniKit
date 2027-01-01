import SwiftUI
import UIKit

@MainActor
private func snapshot(_ view: UIView) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { context in
        view.layer.render(in: context.cgContext)
    }
}

@MainActor
private func flush(_ view: UIView) {
    view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.10))
}

extension SwiftUIClient {
    @MainActor
    static func verifyVisualEffects() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 100))
        var appearances = 0
        func fixture(width: CGFloat, opacity: Double) -> some View {
            Color.blue.frame(width: width, height: 36)
                .onAppear { appearances += 1 }
                .visualEffect { effect, proxy in
                    effect.scaleEffect(x: 0.75, y: 0.5)
                        .rotationEffect(.degrees(18))
                        .offset(x: proxy.size.width / 4, y: 3)
                        .transformEffect(CGAffineTransform(translationX: 3, y: -2))
                        .opacity(opacity)
                }
        }
        let host = UIHostingController(rootView: fixture(width: 48, opacity: 0.5))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
        func reference(width: CGFloat, opacity: Double) -> Data {
            let item = Color.blue.frame(width: width, height: 36)
                .scaleEffect(x: 0.75, y: 0.5)
                .rotationEffect(.degrees(18))
                .offset(x: width / 4, y: 3)
                .transformEffect(CGAffineTransform(translationX: 3, y: -2))
                .opacity(opacity)
            let native = UIHostingController(rootView: item)
            window.addSubview(native.view)
            native.view.frame = window.bounds
            native.view.backgroundColor = .white
            flush(native.view)
            defer { native.view.removeFromSuperview() }
            return snapshot(native.view).pngData()!
        }
        flush(host.view)
        let first = snapshot(host.view).pngData()!
        precondition(first == reference(width: 48, opacity: 0.5))
        host.rootView = fixture(width: 72, opacity: 0.5)
        flush(host.view)
        let second = snapshot(host.view).pngData()!
        precondition(second != first && second == reference(width: 72, opacity: 0.5))
        host.rootView = fixture(width: 72, opacity: 0.25)
        flush(host.view)
        let third = snapshot(host.view).pngData()!
        precondition(third != second && third == reference(width: 72, opacity: 0.25))
        precondition(appearances == 1)
        host.view.removeFromSuperview()
        print("SWIFTUI_VISUAL_PASS chain=5 widths=48,72 opacity=0.5,0.25 pixels=equal appearances=1")
    }

    @MainActor
    static func verifyScrollEffects() {
        precondition(ScrollTransitionPhase.topLeading.value == -1)
        precondition(ScrollTransitionPhase.identity.value == 0)
        precondition(ScrollTransitionPhase.bottomTrailing.value == 1)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 120, height: 100))
        func fixture(_ top: ScrollTransitionConfiguration,
                     _ bottom: ScrollTransitionConfiguration) -> some View {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Color.white.frame(height: 100)
                    Color.black.frame(width: 120, height: 80)
                        .scrollTransition(topLeading: top, bottomTrailing: bottom, axis: .vertical) { content, phase in
                            content.opacity(phase.isIdentity ? 1 : (phase.value > 0 ? 0.5 : 0))
                        }
                    Color.white.frame(height: 100)
                }
            }
        }
        let linear = ScrollTransitionConfiguration.interactive(timingCurve: .linear)
        let host = UIHostingController(rootView: fixture(linear, linear))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
        flush(host.view)
        let scroll = host.view.subviews.compactMap { $0 as? UIScrollView }.first!
        precondition(scroll.contentSize.height == 280 && scroll.bounds.height == 100)
        func gray(_ offset: CGFloat, _ y: Int) -> Int {
            scroll.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
            flush(host.view)
            let cg = snapshot(host.view).cgImage!
            let bytes = cg.dataProvider!.data!
            precondition(cg.bitsPerPixel == 32)
            return Int(CFDataGetBytePtr(bytes)[cg.bytesPerRow * y + 60 * 4 + 1])
        }
        func compare(_ actual: Int, _ expected: Int, line: UInt = #line) {
            precondition(abs(actual - expected) <= 2, "Gray \(actual), expected \(expected)", line: line)
        }
        compare(gray(90, 50), 0)
        compare(gray(140, 20), 128)
        compare(gray(40, 80), 64)
        // A timing curve progresses forward from hidden to visible. At
        // 50% visibility ease-in retains more edge effect than linear,
        // and ease-out retains less. A reversed input swaps these values.
        let easeIn = ScrollTransitionConfiguration.interactive(timingCurve: .easeIn)
        let easeOut = ScrollTransitionConfiguration.interactive(timingCurve: .easeOut)
        host.rootView = fixture(easeIn, easeOut)
        compare(gray(140, 20), 175)
        compare(gray(40, 80), 40)
        host.rootView = fixture(easeOut, easeIn)
        compare(gray(140, 20), 80)
        compare(gray(40, 80), 87)
        print("SWIFTUI_SCROLL_CURVE_PASS easeIn=175,87 easeOut=80,40")
        let half = ScrollTransitionConfiguration.Threshold.hidden.interpolated(towards: .centered, amount: 0.5)
        host.rootView = fixture(linear.threshold(half), .identity)
        compare(gray(40, 80), 0)
        compare(gray(140, 20), 28)
        host.rootView = fixture(linear.threshold(.visible(0.5).inset(by: 10)), .animated(.linear(duration: 0)))
        compare(gray(140, 20), 51)
        compare(gray(40, 80), 128)
        host.rootView = fixture(.animated.animation(.linear(duration: 0)), .interactive)
        compare(gray(140, 20), 255)
        host.view.removeFromSuperview()
        print("SWIFTUI_SCROLL_EFFECT_PASS gray=0,128,64 interpolated=28 inset=51 animated=128,255")
    }
}

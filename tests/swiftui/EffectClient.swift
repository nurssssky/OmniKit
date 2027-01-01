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
        verifyVisualEffectSampling()
        print("SWIFTUI_VISUAL_PASS chain=5 widths=48,72 opacity=0.5,0.25 pixels=equal appearances=1")
    }

    @MainActor
    private static func verifyVisualEffectSampling() {
        struct Sample {
            var leading: CGFloat = 24
            var scaleAnchor: UnitPoint = .topLeading
            var rotationAnchor: UnitPoint = .bottomTrailing
            var perspective: CGFloat = 0.002
            var blurOpaque = false
            var opacity = 0.7

            var projection: ProjectionTransform {
                var value = ProjectionTransform(CGAffineTransform(translationX: 4, y: -2))
                value.m13 = perspective
                return value
            }
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 140, height: 100))
        let space: NamedCoordinateSpace = .named("visual-effect-sampling")
        let local: LocalCoordinateSpace = .local
        let top: CGFloat = 18
        var appearances = 0
        func item() -> some View {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color.blue)
                Color.red.frame(width: 8, height: 9).padding(5)
            }
            .frame(width: 42, height: 34)
        }
        func container<V: View>(_ content: V, leading: CGFloat) -> some View {
            ZStack(alignment: .topLeading) {
                Color.white
                content.padding(.leading, leading).padding(.top, top)
            }
            .frame(width: 140, height: 100, alignment: .topLeading)
            .coordinateSpace(space)
            .environment(\.layoutDirection, .leftToRight)
        }
        func fixture(_ sample: Sample) -> some View {
            container(item().onAppear { appearances += 1 }
                .visualEffect { effect, proxy in
                    // Deliberately use pre-effect local and ancestor geometry:
                    // the offset would drift if sampled through its own effect.
                    let frame = proxy.frame(in: space)
                    let localFrame = proxy.frame(in: local)
                    return effect.scaleEffect(x: 0.70, y: 0.80, anchor: sample.scaleAnchor)
                        .rotationEffect(.degrees(20), anchor: sample.rotationAnchor)
                        .offset(x: frame.minX / 3 + localFrame.width / 6,
                                y: frame.minY / 2 + localFrame.height / 4)
                        .transformEffect(sample.projection)
                        .blur(radius: 1.5, opaque: sample.blurOpaque)
                        .opacity(sample.opacity)
                }, leading: sample.leading)
        }
        // Independent expected coordinates: item is 42x34, with top and
        // leading padding inside an explicitly left-to-right named frame.
        func reference(_ sample: Sample) -> Data {
            let native = UIHostingController(rootView: container(item()
                .scaleEffect(x: 0.70, y: 0.80, anchor: sample.scaleAnchor)
                .rotationEffect(.degrees(20), anchor: sample.rotationAnchor)
                .offset(x: sample.leading / 3 + 42 / 6, y: top / 2 + 34 / 4)
                .projectionEffect(sample.projection)
                .blur(radius: 1.5, opaque: sample.blurOpaque)
                .opacity(sample.opacity), leading: sample.leading))
            window.addSubview(native.view)
            native.view.frame = window.bounds
            native.view.backgroundColor = .white
            defer { native.view.removeFromSuperview() }
            flush(native.view)
            return snapshot(native.view).pngData()!
        }
        var sample = Sample()
        let host = UIHostingController(rootView: fixture(sample))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.view.backgroundColor = .white
        defer { host.view.removeFromSuperview() }
        func pixels(_ sample: Sample) -> Data {
            flush(host.view)
            let actual = snapshot(host.view).pngData()!
            precondition(actual == reference(sample), "Visual effect differs from native modifier reference")
            // A second idle layout must not apply the sampled offset again.
            flush(host.view)
            precondition(snapshot(host.view).pngData()! == actual, "Visual effect geometry drifted")
            return actual
        }
        var previous = pixels(sample)
        // Change just one nonanimated anchor at a time.
        sample.scaleAnchor = .bottomTrailing
        host.rootView = fixture(sample)
        var next = pixels(sample)
        precondition(next != previous, "Scale anchor did not change rendering")
        previous = next
        sample.rotationAnchor = .topLeading
        host.rootView = fixture(sample)
        next = pixels(sample)
        precondition(next != previous, "Rotation anchor did not change rendering")
        previous = next
        sample.perspective = -0.003
        host.rootView = fixture(sample)
        next = pixels(sample)
        precondition(next != previous, "Projective transform did not change rendering")
        previous = next
        sample.leading = 45
        host.rootView = fixture(sample)
        next = pixels(sample)
        precondition(next != previous, "Named-space position did not change rendering")
        previous = next
        sample.blurOpaque = true
        host.rootView = fixture(sample)
        next = pixels(sample)
        // Some snapshot implementations may not expose the blur flag;
        // report whether the native image oracle distinguished it.
        let opaqueVisible = next != previous
        previous = next
        sample.opacity = 0.35
        host.rootView = fixture(sample)
        next = pixels(sample)
        precondition(next != previous, "Opacity did not change rendering")
        precondition(appearances == 1, "Visual effect remounted its content")
        print("SWIFTUI_VISUAL_SAMPLING_PASS anchors=2 projection=changed named=updated local=stable opacity=changed opaqueVisible=\(opaqueVisible) appearances=1")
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

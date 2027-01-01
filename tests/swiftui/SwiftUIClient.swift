import DeveloperToolsSupport
import Observation
import SwiftUI
import UIKit

@main
struct SwiftUIClient {
    static func main() {
        // Keep the new timing-sensitive regression in its own bounded
        // process instead of extending the existing 45-second suite.
        if CommandLine.arguments.dropFirst().first == "--keyframe-interruption" {
            verifyKeyframeInterruption()
            print("SWIFTUI_KEYFRAME_INTERRUPTION_PACKAGED_COMPLETE")
            return
        }

        if CommandLine.arguments.dropFirst().first == "--text-display-padding" {
            verifyTextRendererDisplayPadding()
            print("SWIFTUI_TEXT_DISPLAY_PADDING_PACKAGED_COMPLETE")
            return
        }

        if CommandLine.arguments.dropFirst().first == "--navigation-item" {
            verifyNavigationItemHosted()
            print("SWIFTUI_NAVIGATION_ITEM_PACKAGED_COMPLETE")
            return
        }

        if CommandLine.arguments.dropFirst().first == "--text-baseline" {
            verifyTextBaselinePublic()
            print("SWIFTUI_TEXT_BASELINE_PACKAGED_COMPLETE")
            return
        }

        if CommandLine.arguments.dropFirst().first == "--scroll-position-edge" {
            verifyScrollPositionEdgePublic()
            print("SWIFTUI_SCROLL_EDGE_PACKAGED_COMPLETE")
            return
        }

        let leading = String(describing: ToolbarItemPlacement.topBarLeading)
        let navLeading = String(describing: ToolbarItemPlacement.navigationBarLeading)
        let trailing = String(describing: ToolbarItemPlacement.topBarTrailing)
        let navTrailing = String(describing: ToolbarItemPlacement.navigationBarTrailing)
        precondition(leading == navLeading)
        precondition(trailing == navTrailing)
        print("TOOLBAR_PLACEMENT_PASS leading=navLeading trailing=navTrailing")

        let group = WindowGroup(Text("Title"), id: "test") {
            Text("Body")
        }
        precondition(String(describing: type(of: group)) == "WindowGroup<Text>")
        print("WINDOWGROUP_PASS type=WindowGroup<Text>")

        let left = Path(CGRect(x: 0, y: 0, width: 20, height: 10))
        let right = Path(CGRect(x: 10, y: 0, width: 20, height: 10))
        let merged = left.union(right)
        precondition(merged.boundingRect == CGRect(x: 0, y: 0, width: 30, height: 10), "merged=\(merged.boundingRect)")
        let diff = left.subtracting(right)
        let dr = diff.boundingRect
        precondition(abs(dr.origin.x - 0) < 1e-4 && abs(dr.origin.y - 0) < 1e-4 && abs(dr.width - 10) < 1e-4 && abs(dr.height - 10) < 1e-4, "diff=\(dr)")
        print("PATH_OPS_PASS union=0,0,30,10 diff=0,0,10,10")

        var selected: Int? = 7
        let binding = Binding<Int?>(get: { selected }, set: { selected = $0 })
        let navView = Text("Root")
            .navigationDestination(item: binding) { value in
                Text("Item \(value)")
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        precondition(!String(describing: type(of: navView)).isEmpty)
        print("SWIFTUI_MODIFIERS_PASS navigationDestination=ok toolbarBackgroundVisibility=ok")

        let styledText = Text("Styled").foregroundStyle(Color.red)
        var scrollID: Int? = 1
        let scrollBinding = Binding<Int?>(get: { scrollID }, set: { scrollID = $0 })
        let scrollView = styledText
            .scrollClipDisabled(true)
            .scrollTargetLayout(isEnabled: true)
            .scrollPosition(id: scrollBinding, anchor: .top)
            .onScrollVisibilityChange(threshold: 0.5) { _ in }
            .containerRelativeFrame(.horizontal, count: 2, span: 1, spacing: 8, alignment: .leading)
            .containerRelativeFrame(.vertical, alignment: .center)
            .containerRelativeFrame(.horizontal, alignment: .center) { length, _ in length / 2 }
        precondition(!String(describing: type(of: scrollView)).isEmpty)
        print("SWIFTUI_SCROLL_PASS foregroundStyle=ok scrollClip=ok targetLayout=ok scrollPos=ok visibility=ok relFrame=ok")

        let linearHalf = UnitCurve.linear.value(at: 0.5)
        let easeOutHalf = UnitCurve.easeOut.value(at: 0.5)
        precondition(abs(linearHalf - 0.5) < 1e-6, "linearHalf=\(linearHalf)")
        precondition(easeOutHalf > 0.55 && easeOutHalf < 0.85, "easeOutHalf=\(easeOutHalf)")

        let spring = Spring(duration: 0.5, bounce: 0.25)
        precondition(String(describing: type(of: spring)) == "Spring")

        let numericTransition = ContentTransition.numericText(value: 42.0)
        precondition(!String(describing: numericTransition).isEmpty)

        let successFeedback = SensoryFeedback.success
        let selectionFeedback = SensoryFeedback.selection
        precondition(!String(describing: successFeedback).isEmpty && !String(describing: selectionFeedback).isEmpty)

        let batchAView = Text("BatchA")
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: ToolbarDefaultItemKind?.none)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .contentMargins(.vertical, EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0), for: .scrollIndicators)
            .contentMargins(.all, nil, for: .automatic)
            .containerBackground(Color.clear, for: .navigation)
        precondition(!String(describing: type(of: batchAView)).isEmpty)

        var completed = false
        let returned = withAnimation(nil, completionCriteria: .removed) {
            123
        } completion: {
            completed = true
        }
        precondition(returned == 123 && !completed)
        let _ = AnimationCompletionCriteria.logicallyComplete
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(completed)
        print("SWIFTUI_BATCH_A_PASS curve=ok spring=ok numericText=ok feedback=ok toolbar=ok margins=ok bg=ok animCompletion=ok")

        let localSpace: LocalCoordinateSpace = .local
        let globalSpace: GlobalCoordinateSpace = .global
        let namedSpace: NamedCoordinateSpace = .named("canvas")
        let scrollSpace: NamedCoordinateSpace = .scrollView
        let drag = DragGesture(minimumDistance: 5, coordinateSpace: namedSpace)
        let tap = SpatialTapGesture(count: 2, coordinateSpace: localSpace)
        precondition(!String(describing: type(of: drag)).isEmpty && !String(describing: type(of: tap)).isEmpty)

        let batchBView = Text("BatchB")
            .coordinateSpace(namedSpace)
            .onTapGesture(count: 1, coordinateSpace: globalSpace) { _ in }
            .onContinuousHover(coordinateSpace: scrollSpace) { _ in }
            .scrollTargetBehavior(PagingScrollTargetBehavior())
            .scrollTargetBehavior(ViewAlignedScrollTargetBehavior(limitBehavior: .always))
            .onScrollPhaseChange { _, _ in }
            .onScrollGeometryChange(for: CGPoint.self, of: { $0.contentOffset }) { _, _ in }
        precondition(!String(describing: type(of: batchBView)).isEmpty)

        let fx = EmptyVisualEffect()
            .scaleEffect(1.5, anchor: .center)
            .blur(radius: 2.0, opaque: false)
            .offset(x: 3.0, y: 4.0)
            .opacity(0.5)
        precondition(!String(describing: type(of: fx)).isEmpty)
        let checkProxy: (GeometryProxy) -> (CGRect, CGRect?) = { proxy in
            (proxy.frame(in: namedSpace), proxy.bounds(of: namedSpace))
        }
        let proxyView = GeometryReader { proxy in
            let _ = checkProxy(proxy)
            return Text("Proxy")
        }
        precondition(!String(describing: type(of: proxyView)).isEmpty)
        print("SWIFTUI_BATCH_B_PASS spaces=ok gestures=ok scrollBehavior=ok scrollGeo=ok visualEffect=ok")

        var scrollPos = ScrollPosition(idType: Int.self, edge: .top)
        let scrollPos2 = ScrollPosition(idType: Int.self)
        scrollPos.scrollTo(edge: .bottom)
        precondition(!String(describing: scrollPos2).isEmpty)
        let scrollPosBinding = Binding<ScrollPosition>(get: { scrollPos }, set: { scrollPos = $0 })

        let shader = ShaderLibrary.bundle(.main).sample(.float(1.0), .float2(2.0, 3.0))
        let batchCView = Text("BatchC")
            .scrollPosition(scrollPosBinding, anchor: .top)
            .scrollTransition(.interactive.threshold(.visible), axis: .vertical) { content, phase in
                content.opacity(phase.isIdentity ? 1.0 : 0.5)
            }
            .colorEffect(shader, isEnabled: true)
            .hoverEffect(.highlight, isEnabled: true)
            .animation(.default) { content in
                content.opacity(0.9)
            }
            .transaction({ $0.disablesAnimations = true }) { content in
                content.opacity(1.0)
            }
        precondition(!String(describing: type(of: batchCView)).isEmpty)
        print("SWIFTUI_BATCH_C_PASS scrollPos=ok scrollTransition=ok shader=ok hover=ok placeholder=ok")

        let combined = AnyTransition(OpacityTransition().combined(with: MoveTransition(edge: .bottom)).animation(.default))
        let offset = AnyTransition(OffsetTransition(CGSize(width: 10, height: 20)))
        let identity = AnyTransition(IdentityTransition())
        let blurReplace = AnyTransition(BlurReplaceTransition(configuration: .downUp))
        precondition(!String(describing: combined).isEmpty)
        precondition(!String(describing: offset).isEmpty)
        precondition(!String(describing: identity).isEmpty)
        precondition(!String(describing: blurReplace).isEmpty)
        print("SWIFTUI_BATCH_D_PASS transitions=combined,offset,identity,blurReplace")

        let keyframedView = Text("KF").keyframeAnimator(initialValue: KFState(), trigger: 1) { content, value in
            content.opacity(value.alpha).offset(y: value.offset)
        } keyframes: { _ in
            KeyframeTrack(\.alpha) {
                LinearKeyframe(0.5, duration: 0.2, timingCurve: .linear)
                CubicKeyframe(1.0, duration: 0.3, startVelocity: 0.0, endVelocity: 0.0)
            }
            KeyframeTrack(\.offset) {
                SpringKeyframe(10.0, duration: 0.4, spring: Spring(duration: 0.4, bounce: 0.1), startVelocity: 0.0)
            }
        }
        precondition(!String(describing: type(of: keyframedView)).isEmpty)
        let padded = Text("Safe").safeAreaPadding(.horizontal, 12)
        let transacted = Text("Tx").transaction(value: 3) { $0.disablesAnimations = true }
        precondition(!String(describing: type(of: padded)).isEmpty && !String(describing: type(of: transacted)).isEmpty)
        print("SWIFTUI_BATCH_E_PASS keyframes=ok safeAreaPadding=ok valueTx=ok")

        let env = EnvironmentValues()
        let resolvedWhite = Color.white.resolve(in: env)
        precondition(resolvedWhite.linearRed > 0.9 && resolvedWhite.linearGreen > 0.9 && resolvedWhite.linearBlue > 0.9 && resolvedWhite.opacity > 0.9)

        var tx = Transaction()
        tx[SampleTransactionKey.self] = 99
        precondition(tx[SampleTransactionKey.self] == 99)

        let counter = SampleObservable()
        let bindable = Bindable(wrappedValue: counter)
        let countBinding = bindable.projectedValue.count
        countBinding.wrappedValue = 42
        precondition(bindable.wrappedValue.count == 42 && countBinding.wrappedValue == 42)

        var projected = Bindable(projectedValue: Bindable(counter))
        let replacement = SampleObservable()
        projected.wrappedValue = replacement
        projected.projectedValue.count.wrappedValue = 17
        precondition(replacement.count == 17 && counter.count == 42)

        let mirrorBehavior: LayoutDirectionBehavior = .mirrors
        precondition(!String(describing: mirrorBehavior).isEmpty)

        let gestureView = Text("Tap").gesture(SampleGestureRepresentable())
        precondition(!String(describing: type(of: gestureView)).isEmpty)
        print("SWIFTUI_BATCH_F_PASS colorResolve=ok txKey=ok bindable=42 gestureRep=ok layoutDir=ok")
        verifySpring()
        verifyCurve()
        verifyScrollValues()
        verifyHostedScroll()
        verifyInitialScrollIDPosition()
        verifyScrollAnchors()
        verifyScrollTargets()
        verifyScrollBehavior()
        verifyTransitions()
        verifyEnvironment()
        verifyFeedbackAndGeometry()
        verifyColors()
        verifyUnavailableContent()
        verifyConditionalAccessibility()
        verifyMirroring()
        verifyVisualEffects()
        verifyScrollEffects()
        verifyShapeViews()
        verifyShapeOperations()
        verifySubviews()
        verifyLazyState()
        verifyGestures()
        verifyGestureDisposalPublic()
        verifyKeyframeTimeline()
        verifyKeyframePlayback()
        verifyTransactions()
        verifyPhases()
        verifyCompletionTiming()
        verifyContainerFrames()
        verifyPresentationSizing()
        verifyPopovers()
        verifyMesh()
        verifyShaders()
        verifyKeyPresses()
        verifySearch()
        verifyControlStyles()
        verifyTextRenderer()
        verifyInvalidatableContent()
        verifyResourcesAndGeometry()
        verifyToolbar(ToolbarItem { Text("ordinary") }, ToolbarItem(id: "test") { Text("custom") })
        verifyTextRendererNextPhase()
    }

    @MainActor
    static func verifyResourcesAndGeometry() {
        let bundle = Bundle(for: UIView.self)
        let icon = ImageResource(name: "OmniIcon", bundle: bundle)
        let other = ImageResource(name: "OmniIcon", bundle: .main)
        precondition(icon == ImageResource(name: "OmniIcon", bundle: bundle))
        precondition(icon != other && Set([icon, icon, other]).count == 2)
        precondition(Image(icon) == Image("OmniIcon", bundle: bundle))
        precondition(Image(icon) != Image(other))
        let accent = ColorResource(name: "OmniAccent", bundle: bundle)
        precondition(Color(accent) == Color("OmniAccent", bundle: bundle))
        precondition(AccessibilityTraits.isToggle == .isButton)
        precondition(!AccessibilityTraits.isToggle.contains(.isSelected))

        let a = Path(CGRect(x: 0, y: 1, width: 20, height: 10))
        let b = Path(CGRect(x: 10, y: 1, width: 20, height: 10))
        precondition(a.intersection(b).boundingRect == CGRect(x: 10, y: 1, width: 10, height: 10))
        precondition(a.intersection(Path(CGRect(x: 31, y: 1, width: 4, height: 4))).isEmpty)
        var nested = a
        nested.addRect(CGRect(x: 3, y: 3, width: 4, height: 4))
        let center = CGPoint(x: 5, y: 5)
        precondition(nested.normalized(eoFill: false).contains(center))
        precondition(!nested.normalized().contains(center))
        func apply<M: ViewModifier>(_ modifier: M) -> some View {
            Color.blue.frame(width: 8, height: 6).modifier(modifier)
        }
        let grouped = ImageRenderer(content: apply(_GeometryGroupEffect())).uiImage
        let native = ImageRenderer(content: apply(_CompositingGroupEffect())).uiImage
        precondition(grouped?.size == CGSize(width: 8, height: 6))
        precondition(grouped?.pngData() == native?.pngData() && native?.pngData() != nil)
        print("SWIFTUI_RESOURCES_PASS bundle=distinct image=ok color=ok toggle=button intersection=ok evenOdd=hole")
    }

    static func verifyToolbar(_ base: any ToolbarContent, _ customizable: any CustomizableToolbarContent) {
        let first = ToolbarContentBuilder.buildLimitedAvailability(base)
        let second = ToolbarContentBuilder.buildLimitedAvailability(customizable)
        func check<T: ToolbarContent>(_ content: T) {
            // The modern SDK still checks the runtime OS inside its builder.
            precondition(String(reflecting: T.self) == "SwiftUI.TupleToolbarContent<()>")
            withExtendedLifetime(content) {}
        }
        func checkCustom<T: CustomizableToolbarContent>(_ content: T) { check(content) }
        check(first)
        checkCustom(second)
        print("SWIFTUI_TOOLBAR_PASS ordinary=empty customizable=empty")
    }

    struct KFState {
        var alpha: Double = 1.0
        var offset: Double = 0.0
    }

    struct SampleTransactionKey: TransactionKey {
        static let defaultValue: Int = 7
    }

    final class SampleObservable: Observable {
        var count: Int = 0
    }

    struct SampleGestureRepresentable: UIGestureRecognizerRepresentable {
        func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
            UITapGestureRecognizer()
        }
    }
}

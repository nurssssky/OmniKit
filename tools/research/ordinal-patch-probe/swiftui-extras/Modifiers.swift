// Swift 5.8 no-op fallbacks for Swift 6 SwiftUI View modifiers whose opaque
// return type descriptors (`*QOMQ`) are referenced by Claude's Scene/View Body
// conformances. Returning `self` emits real opaque type descriptors with
// valid underlying `View` metadata so Swift's runtime demangler and
// AttributeGraph do not abort on zero-data stubs.
import UIKit
import CoreGraphics
import Observation

public extension View {
    func environment<T: AnyObject & Observable>(_ object: T?) -> some View {
        self
    }
    func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void) -> some View {
        self
    }
    func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping () -> Void) -> some View {
        self
    }
    func toolbarVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        self
    }
    func toolbarBackgroundVisibility(_ visibility: Visibility, for bars: ToolbarPlacement...) -> some View {
        self
    }
    func toolbar(removing defaultItemKind: ToolbarDefaultItemKind?) -> some View {
        self
    }
    func labelsVisibility(_ visibility: Visibility) -> some View {
        self
    }
    func scrollClipDisabled(_ disabled: Bool = true) -> some View {
        self
    }
    func scrollTargetLayout(isEnabled: Bool = true) -> some View {
        self
    }
    func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        self
    }
    func invalidatableContent(_ invalidatable: Bool = true) -> some View {
        self
    }
    func coordinateSpace(_ name: NamedCoordinateSpace) -> some View {
        self
    }
    func presentationSizing<T: PresentationSizing>(_ sizing: T) -> some View {
        self
    }
    func navigationDestination<D: Hashable, C: View>(item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C) -> some View {
        self
    }
    func searchable(text: Binding<String>, isPresented: Binding<Bool>, placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        self
    }
    func scrollPosition<T: Hashable>(id: Binding<T?>, anchor: UnitPoint? = nil) -> some View {
        self
    }
    func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        self
    }
    func scrollIndicatorsFlash<T: Equatable>(trigger value: T) -> some View {
        self
    }
    func scrollIndicatorsFlash(onAppear: Bool) -> some View {
        self
    }
    func containerRelativeFrame(_ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat = 0, alignment: Alignment = .center) -> some View {
        self
    }
    func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        self
    }
    func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View {
        self
    }
    func simultaneousGesture<T: Gesture>(_ gesture: T, name: String, isEnabled: Bool = true) -> some View {
        self
    }
    func onTapGesture<T: CoordinateSpaceProtocol>(count: Int = 1, coordinateSpace: T, perform action: @escaping (CGPoint) -> Void) -> some View {
        self
    }
    func onContinuousHover<T: CoordinateSpaceProtocol>(coordinateSpace: T, perform action: @escaping (HoverPhase) -> Void) -> some View {
        self
    }
    func gesture<T: UIGestureRecognizerRepresentable>(_ representable: T) -> some View {
        self
    }
    func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View {
        self
    }
    func onKeyPress(_ key: KeyEquivalent, phases: KeyPress.Phases, action: @escaping (KeyPress) -> KeyPress.Result) -> some View {
        self
    }
    func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some View {
        self
    }
    func hoverEffect<T: CustomHoverEffect>(_ effect: T, isEnabled: Bool = true) -> some View {
        self
    }
    func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .init()) -> some View {
        self
    }
    func contentMargins(_ edges: Edge.Set = .all, _ insets: EdgeInsets, for placement: ContentMarginPlacement = .init()) -> some View {
        self
    }
    func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping (T, T) -> SensoryFeedback?) -> some View {
        self
    }
    func onGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T, T) -> Void) -> some View {
        self
    }
    func containerBackground<S: ShapeStyle>(_ style: S, for placement: ContainerBackgroundPlacement) -> some View {
        self
    }
    func defaultScrollAnchor(_ anchor: UnitPoint?, for role: ScrollAnchorRole) -> some View {
        self
    }
    func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase) -> Void) -> some View {
        self
    }
    func onScrollPhaseChange(_ action: @escaping (ScrollPhase, ScrollPhase, ScrollPhaseChangeContext) -> Void) -> some View {
        self
    }
    func buttonRepeatBehavior(_ behavior: ButtonRepeatBehavior) -> some View {
        self
    }
    func navigationTransition<T: NavigationTransition>(_ transition: T) -> some View {
        self
    }
    func scrollTargetBehavior<T: ScrollTargetBehavior>(_ behavior: T) -> some View {
        self
    }
    func onScrollGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (ScrollGeometry) -> T, action: @escaping (T, T) -> Void) -> some View {
        self
    }
    func toolbarTitleDisplayMode(_ mode: ToolbarTitleDisplayMode) -> some View {
        self
    }
    func onScrollVisibilityChange(threshold: Double = 0.5, _ action: @escaping (Bool) -> Void) -> some View {
        self
    }
    func searchPresentationToolbarBehavior(_ behavior: SearchPresentationToolbarBehavior) -> some View {
        self
    }
    func transaction<V: View>(_ transform: @escaping (inout Transaction) -> Void, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        self
    }
    func animation<V: View>(_ animation: Animation?, @ViewBuilder body: (PlaceholderContentView<Self>) -> V) -> some View {
        self
    }
    func accessibilityLabel<V: View>(@ViewBuilder content: (PlaceholderContentView<Self>) -> V) -> some View {
        self
    }
    func visualEffect<V: VisualEffect>(_ effect: @escaping @Sendable (EmptyVisualEffect, GeometryProxy) -> V) -> some View {
        self
    }
    func phaseAnimator<Phase: Equatable, S: Sequence, V: View, Trigger: Equatable>(_ phases: S, trigger: Trigger, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> V, animation: @escaping (Phase) -> Animation? = { _ in .default }) -> some View where S.Element == Phase {
        self
    }
    func scrollTransition(_ configuration: ScrollTransitionConfiguration, axis: Axis? = nil, transition: @escaping @Sendable (EmptyVisualEffect, ScrollTransitionPhase) -> some VisualEffect) -> some View {
        self
    }
    func matchedTransitionSource<ID: Hashable, C: MatchedTransitionSourceConfiguration>(id: ID, in namespace: Namespace.ID, configuration: (EmptyMatchedTransitionSourceConfiguration) -> C) -> some View {
        self
    }
}

public extension Transition {
    func combined<T: Transition>(with other: T) -> some Transition {
        self
    }
    func animation(_ animation: Animation?) -> some Transition {
        self
    }
}

public extension VisualEffect {
    func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some VisualEffect { self }
    func scaleEffect(_ scale: CGFloat, anchor: UnitPoint = .center) -> some VisualEffect { self }
    func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some VisualEffect { self }
    func transformEffect(_ transform: CGAffineTransform) -> some VisualEffect { self }
    func blur(radius: CGFloat, opaque: Bool = false) -> some VisualEffect { self }
    func offset(x: CGFloat = 0, y: CGFloat = 0) -> some VisualEffect { self }
    func opacity(_ opacity: Double) -> some VisualEffect { self }
}

public extension PresentationSizing {
    func fitted(horizontal: Bool = true, vertical: Bool = true) -> some PresentationSizing { self }
}

public extension MatchedTransitionSourceConfiguration {
    func background(_ color: Color) -> some MatchedTransitionSourceConfiguration { self }
    func clipShape(_ shape: RoundedRectangle) -> some MatchedTransitionSourceConfiguration { self }
}

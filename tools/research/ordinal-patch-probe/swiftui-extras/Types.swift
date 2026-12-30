// Swift 5.8 nominal type descriptor stubs for the remaining 51 Swift 6 SwiftUI
// `VMn`/`OMn` imports listed in `swiftui-stubs.txt`.
//
// Compiled with `-module-name SwiftUI` against the iOS 16.5 SwiftUI.swiftmodule.
// Keeping these as real Swift nominal descriptors prevents Swift's runtime
// demangler and AttributeGraph from dereferencing zero-data stubs when walking
// Scene/View/Modifier metadata.
import UIKit
import CoreGraphics

public extension LazyState {
    enum Storage {
        case uninitialized
        case initialized(Value)
    }
}

public struct MoveKeyframe<Value> { public var to: Value }
public struct LinearKeyframe<Value> { public var to: Value }
public struct SpringKeyframe<Value> { public var to: Value }
public struct CubicKeyframe<Value> { public var to: Value }
public struct KeyframeTrack<Root, Value, Content> { public init() {} }

public struct TextSelection { public init() {} }
public struct MagnifyGesture { public init() {} }
public struct MoveTransition { public init() {} }
public struct ScrollPosition { public init() {} }
public struct TimeDataSource<Value> { public init() {} }
public struct ContainerValues { public init() {} }
public struct SensoryFeedback { public init() {} }
public struct StrokeShapeView<Content, Style, Background> { public init() {} }
public struct StrokeBorderShapeView<Content, Style, Background> { public init() {} }
public struct OffsetTransition { public init() {} }
public struct EmptyVisualEffect { public init() {} }
public struct OpacityTransition { public init() {} }
public struct SubviewsCollection { public init() {} }
public struct SubviewsCollectionSlice { public init() {} }
public struct AutomaticHoverEffect { public init() {} }
public struct HighlightHoverEffect { public init() {} }
public struct LocalCoordinateSpace { public init() {} }
public struct NamedCoordinateSpace { public init() {} }
public struct GlobalCoordinateSpace { public init() {} }
public struct _GeometryGroupEffect { public init() {} }
public struct BlurReplaceTransition { public init() {} }
public struct FormPresentationSizing { public init() {} }
public struct PagePresentationSizing { public init() {} }
public struct GroupElementsOfContent<Content> { public init() {} }
public struct ToolbarDefaultItemKind { public init() {} }
public struct SafeAreaPaddingModifier { public init() {} }
public struct PaletteControlGroupStyle { public init() {} }
public struct _TextRendererViewModifier { public init() {} }
public struct _ValueTransactionModifier { public init() {} }
public struct IsSelectionEnabledTraitKey { public init() {} }
public struct ListSectionSpacingTraitKey { public init() {} }
public struct PagingScrollTargetBehavior { public init() {} }
public struct _ContainerValueWritingModifier<Value> { public init() {} }
public struct ViewAlignedScrollTargetBehavior { public init() {} }
public struct EmptyMatchedTransitionSourceConfiguration { public init() {} }
public struct Spring { public init() {} }
public struct UnitCurve { public init() {} }

public struct Subview {
    public struct ID: Hashable { public init() {} }
    public init() {}
}

public extension Text.Layout {
    struct Line { public init() {} }
    struct Run { public init() {} }
}

public extension Text {
    struct LayoutKey {
        public struct AnchoredLayout { public init() {} }
        public init() {}
    }
}

public extension Color {
    struct Resolved { public init() {} }
}

public struct Shader {
    public struct Argument { public init() {} }
    public init() {}
}

public struct KeyPress {
    public struct Result { public init() {} }
    public struct Phases { public init() {} }
    public init() {}
}
public struct ContentMarginPlacement { public init() {} }
public struct ContainerBackgroundPlacement { public init() {} }
public struct ScrollAnchorRole { public init() {} }
public enum ScrollPhase { case idle, tracking, interacting, decelerating, animating }
public struct ScrollPhaseChangeContext { public init() {} }
public struct ScrollGeometry { public init() {} }
public struct ButtonRepeatBehavior { public init() {} }
public struct ToolbarTitleDisplayMode { public init() {} }
public struct SearchPresentationToolbarBehavior { public init() {} }
public protocol CustomHoverEffect {}
public protocol NavigationTransition {}
public protocol ScrollTargetBehavior {}
public protocol VisualEffect {}
public protocol MatchedTransitionSourceConfiguration {}
public protocol Keyframes {}
public protocol KeyframeTrackContent {}
public struct ScrollTransitionConfiguration { public init() {} }
public enum ScrollTransitionPhase { case topLeading, identity, bottomTrailing }

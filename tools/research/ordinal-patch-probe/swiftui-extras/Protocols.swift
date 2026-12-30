// Swift 5.8 declarations of Swift 6 SwiftUI protocols matching the iOS 17/18
// SwiftUI/SwiftUICore/UIKit ABI shapes (inheritances, associated types, and
// requirement order) extracted from iPhoneOS.sdk .swiftinterface.
//
// Compiled with `-module-name SwiftUI` against the iOS 16.5 SwiftUI.swiftmodule
// and a temp UIKit.swiftmodule augmented with `public protocol UIMutableTraits {}`
// so base/associated conformances (`EnvironmentKey`, `Animatable`, `View`,
// `Hashable`) resolve to the real iOS 16 runtime descriptors rather than local
// duplicates.
import UIKit
import CoreGraphics

public enum TransitionPhase {
    case willAppear
    case identity
    case didDisappear
    public var isIdentity: Bool { self == .identity }
}

public struct TransitionProperties: Sendable {
    public var hasMotion: Bool
    public init(hasMotion: Bool = true) { self.hasMotion = hasMotion }
}

public struct PlaceholderContentView<Value>: View {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public static func _makeView(view: _GraphValue<PlaceholderContentView<Value>>, inputs: _ViewInputs) -> _ViewOutputs {
        fatalError()
    }
    public static func _makeViewList(view: _GraphValue<PlaceholderContentView<Value>>, inputs: _ViewListInputs) -> _ViewListOutputs {
        fatalError()
    }
    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? {
        nil
    }
}

public struct _Transition_ContentTransition {
    public init() {}
}

public protocol Transition {
    associatedtype Body: View
    @ViewBuilder func body(content: PlaceholderContentView<Self>, phase: TransitionPhase) -> Self.Body
    static var properties: TransitionProperties { get }
    func _makeContentTransition(transition: inout _Transition_ContentTransition)
}

public protocol TextAttribute: Hashable {}

public struct TextProxy {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { .zero }
}

public extension Text {
    struct Layout {
        public init() {}
    }
}

public protocol TextRenderer: Animatable {
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize
    var displayPadding: EdgeInsets { get }
}

public struct PresentationSizingRoot {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { .zero }
}

public struct PresentationSizingContext {
    public init() {}
}

public protocol PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
}

public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
}

public protocol TransactionKey {
    associatedtype Value
    static var defaultValue: Self.Value { get }
    static func _valuesEqual(_ lhs: Self.Value, _ rhs: Self.Value) -> Bool
}

public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter {
    public init() {}
}

public struct UIGestureRecognizerRepresentableContext<Representable: UIGestureRecognizerRepresentable> {
    public let coordinator: Representable.Coordinator
    public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter
}

public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType: UIGestureRecognizer
    associatedtype Coordinator = Void
    func makeCoordinator(converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter) -> Self.Coordinator
    func makeUIGestureRecognizer(context: UIGestureRecognizerRepresentableContext<Self>) -> Self.UIGestureRecognizerType
    func updateUIGestureRecognizer(_ recognizer: Self.UIGestureRecognizerType, context: UIGestureRecognizerRepresentableContext<Self>)
    func handleUIGestureRecognizerAction(_ recognizer: Self.UIGestureRecognizerType, context: UIGestureRecognizerRepresentableContext<Self>)
}

public protocol UITraitBridgedEnvironmentKey: EnvironmentKey {
    static func read(from traitCollection: UITraitCollection) -> Self.Value
    static func write(to mutableTraits: inout any UIMutableTraits, value: Self.Value)
}

public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public protocol ShapeView: View {
    associatedtype Content: Shape
    var shape: Self.Content { get }
}

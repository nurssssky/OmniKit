import Foundation

// Public SwiftUI type shapes and a deterministic resource-localization spy.
// This records initializer composition, not native layout or translation.
public protocol View {
    associatedtype Body: View
    var body: Body { get }
}
public extension View where Body == Never {
    var body: Never { fatalError("Leaf view in source-composition fixture") }
}
extension Never: View { public typealias Body = Never }
extension Optional: View where Wrapped: View {
    public typealias Body = Never
}

public struct EmptyView: View {
    public typealias Body = Never
    public init() {}
}
public struct TupleView<Content>: View {
    public typealias Body = Never
    public let value: Content
}
public enum EitherView<A: View, B: View>: View {
    public typealias Body = Never
    case first(A), second(B)
}
@resultBuilder
public enum ViewBuilder {
    public static func buildBlock<T: View>(_ value: T) -> T { value }
    public static func buildBlock<A: View, B: View>(_ a: A, _ b: B) -> TupleView<(A, B)> { .init(value: (a, b)) }
    public static func buildBlock<A: View, B: View, C: View>(_ a: A, _ b: B, _ c: C) -> TupleView<(A, B, C)> {
        .init(value: (a, b, c))
    }
    public static func buildEither<A: View, B: View>(first: A) -> EitherView<A, B> { .first(first) }
    public static func buildEither<A: View, B: View>(second: B) -> EitherView<A, B> { .second(second) }
}

public struct LocalizedStringKey: ExpressibleByStringLiteral, ExpressibleByStringInterpolation {
    let value: String
    public init(stringLiteral value: String) { self.value = value }
    public init(stringInterpolation: DefaultStringInterpolation) { value = String(stringInterpolation: stringInterpolation) }
}
public struct LocalizedStringResource: ExpressibleByStringLiteral {
    public let key: String
    public let table: String
    public let bundle: String
    public let locale: String
    public init(key: String, table: String, bundle: String, locale: String) {
        self.key = key; self.table = table; self.bundle = bundle; self.locale = locale
    }
    public init(stringLiteral value: String) { self.init(key: value, table: "", bundle: "", locale: "") }
}
// Apple's public Foundation initializer exists on iOS 16 but not Swift 5.8
// Linux. Model only the forwarding of the resource's fields, returning an
// actual Foundation AttributedString with a deterministic marker. This does
// not simulate Foundation's localized formatting rules.
public extension AttributedString {
    init(localized resource: LocalizedStringResource) {
        self.init([resource.key, resource.table, resource.bundle, resource.locale].joined(separator: "|"))
    }
}
public struct Text: View {
    public typealias Body = Never
    public let value: String
    public let source: String
    public init(_ key: LocalizedStringKey) { value = key.value; source = "key" }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ text: S) { value = String(text); source = "string" }
    @_disfavoredOverload
    public init(_ attributed: AttributedString) { value = String(attributed.characters); source = "attributed" }
}
public struct Image: View {
    public typealias Body = Never
    public let name: String
    public let kind: String
    public init(systemName: String) { name = systemName; kind = "system" }
    public init(_ name: String) { self.name = name; kind = "asset" }
}
public struct Label<Title: View, Icon: View>: View {
    public typealias Body = Never
    public let title: Title
    public let icon: Icon
    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) {
        self.title = title(); self.icon = icon()
    }
}
public extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, systemImage name: String) { self.init(title: { Text(title) }, icon: { Image(systemName: name) }) }
    init(_ title: LocalizedStringKey, image name: String) { self.init(title: { Text(title) }, icon: { Image(name) }) }
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, systemImage name: String) { self.init(title: { Text(title) }, icon: { Image(systemName: name) }) }
    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, image name: String) { self.init(title: { Text(title) }, icon: { Image(name) }) }
}
public struct LabelStyleConfiguration {
    public let title: Text
    public let icon: Image
}
public protocol LabelStyle {
    typealias Configuration = LabelStyleConfiguration
    associatedtype Body: View
    func makeBody(configuration: Configuration) -> Body
}
public struct VStack<Content: View>: View {
    public typealias Body = Never
    public let content: Content
    public init(spacing: Double, @ViewBuilder content: () -> Content) { self.content = content() }
}
public struct Font {
    public static let largeTitle = Font()
    public static let title2 = Font()
    public static let body = Font()
    public func bold() -> Font { self }
}
public enum ShapeStyle { case secondary }
public enum TextAlignment { case center }

public extension View {
    func font(_ value: Font) -> Self { self }
    func foregroundStyle(_ value: ShapeStyle) -> Self { self }
    func labelStyle<S: LabelStyle>(_ style: S) -> Self { self }
    func multilineTextAlignment(_ value: TextAlignment) -> Self { self }
    func padding() -> Self { self }
    func frame(maxWidth: Double, maxHeight: Double) -> Self { self }
}

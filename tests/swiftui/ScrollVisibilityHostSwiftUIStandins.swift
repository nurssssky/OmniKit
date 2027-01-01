// Test-only minimal view builder/state shapes. Attachment sequencing is
// supplied separately by the owner fixture; no UIKit/SwiftUI renderer here.
@_exported import Foundation

public protocol View {}
public struct HostContent: View { public init() {} }
public struct HostBackground: View {
    public let background: Any
    public init(background: Any) { self.background = background }
}
public protocol ViewModifier {
    associatedtype Body: View
    func body(content: HostContent) -> Body
}
public extension ViewModifier { typealias Content = HostContent }
public extension View {
    func background<B: View>(_ background: B) -> HostBackground { HostBackground(background: background) }
    func modifier<M: ViewModifier>(_ modifier: M) -> M.Body { modifier.body(content: HostContent()) }
}
@propertyWrapper public struct State<Value> {
    public var wrappedValue: Value
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}

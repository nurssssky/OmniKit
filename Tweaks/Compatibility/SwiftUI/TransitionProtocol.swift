#if !OMNIKIT_SWIFTUI_PROVIDER
import SwiftUI
#endif

@frozen
public enum TransitionPhase: Hashable {
    case willAppear
    case identity
    case didDisappear

    public var isIdentity: Bool { self == .identity }
    public var value: Double {
        switch self {
        case .willAppear: return -1
        case .identity: return 0
        case .didDisappear: return 1
        }
    }
}

public struct TransitionProperties: Sendable {
    public var hasMotion: Bool

    public init(hasMotion: Bool = true) {
        self.hasMotion = hasMotion
    }
}

public struct _Transition_ContentTransition {}

// Swift 6 clients provide conformances using these three requirements in
// SDK order. Keep legacy conversion helpers outside the protocol.
@preconcurrency @MainActor
public protocol Transition {
    associatedtype Body: View
    typealias Content = PlaceholderContentView<Self>
    @ViewBuilder func body(content: Content, phase: TransitionPhase) -> Body
    static var properties: TransitionProperties { get }
    func _makeContentTransition(transition: inout _Transition_ContentTransition)
}

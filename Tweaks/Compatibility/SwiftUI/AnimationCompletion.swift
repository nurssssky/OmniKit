#if !OMNIKIT_SWIFTUI_PROVIDER
import Dispatch
import SwiftUI
#endif

public struct AnimationCompletionCriteria: Hashable, Sendable {
    private let rawValue: Int

    private init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let logicallyComplete = AnimationCompletionCriteria(rawValue: 0)
    public static let removed = AnimationCompletionCriteria(rawValue: 1)
}

public func withAnimation<Result>(
    _ animation: Animation? = .default,
    completionCriteria: AnimationCompletionCriteria = .logicallyComplete,
    _ body: () throws -> Result,
    completion: @escaping () -> Void
) rethrows -> Result {
    // A throwing body may already have changed animated state. Register
    // when the legacy call unwinds on either path, preserving its result/error.
    defer {
        var transaction = Transaction(animation: animation)
        transaction.addAnimationCompletion(criteria: completionCriteria, completion)
    }
    return try withAnimation(animation, body)
}

public extension Transaction {
    mutating func addAnimationCompletion(
        criteria: AnimationCompletionCriteria = .logicallyComplete, _ completion: @escaping () -> Void
    ) {
        // This starts at registration. The legacy renderer has no public
        // signal for commit, cancellation, or removal of a particular layer.
        let delay = disablesAnimations ? 0 : animation?.estimatedDuration(criteria) ?? 0
        guard delay.isFinite else { return }
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: completion)
        } else {
            DispatchQueue.main.async(execute: completion)
        }
    }
}

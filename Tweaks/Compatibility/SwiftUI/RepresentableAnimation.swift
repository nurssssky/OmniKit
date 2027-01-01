import SwiftUI
import UIKit

@MainActor
private func animateRepresentable(_ transaction: Transaction, changes: () -> Void, completion: (() -> Void)?) {
    guard !transaction.disablesAnimations, let animation = transaction.animation, UIView.areAnimationsEnabled else {
        UIView.performWithoutAnimation(changes)
        completion?()
        return
    }

    // Preserve an enclosing UIKit animation when present. For independent
    // changes approximate the SwiftUI interval with a single UIKit animation.
    let inherited = UIView.inheritedAnimationDuration
    let duration = inherited > 0 ? inherited : animation.estimatedDuration()
    withoutActuallyEscaping(changes) { update in
        UIView.animate(withDuration: duration.isFinite ? duration : 0.35, delay: 0,
                       options: .beginFromCurrentState, animations: update) { _ in
            completion?()
        }
    }
}

public extension UIViewRepresentableContext {
    func animate(changes: () -> Void, completion: (() -> Void)? = nil) {
        animateRepresentable(transaction, changes: changes, completion: completion)
    }
}

public extension UIViewControllerRepresentableContext {
    func animate(changes: () -> Void, completion: (() -> Void)? = nil) {
        animateRepresentable(transaction, changes: changes, completion: completion)
    }
}

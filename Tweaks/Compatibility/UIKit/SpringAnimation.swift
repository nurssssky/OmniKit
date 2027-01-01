public extension UIView {
    @MainActor
    class func animate(
        springDuration duration: TimeInterval = 0.5,
        bounce: CGFloat = 0.0,
        initialSpringVelocity: CGFloat = 0.0,
        delay: TimeInterval = 0.0,
        options: UIView.AnimationOptions = [],
        animations: () -> Void,
        completion: ((Bool) -> Void)? = nil
    ) {
        let clampedDuration = max(0.0, duration)
        let damping: CGFloat
        if bounce >= 0.0 {
            damping = max(0.01, min(1.0, 1.0 - bounce))
        } else {
            // iOS 16 UIKit caps usingSpringWithDamping effectively at 1.0 (no oscillation).
            damping = 1.0
        }
        withoutActuallyEscaping(animations) { escapingAnimations in
            UIView.animate(
                withDuration: clampedDuration,
                delay: delay,
                usingSpringWithDamping: damping,
                initialSpringVelocity: initialSpringVelocity,
                options: options,
                animations: escapingAnimations,
                completion: completion
            )
        }
    }
}

import SwiftUI

public extension View {
    func scrollIndicatorsFlash(onAppear: Bool) -> some View {
        background(ScrollAttachment(initial: false) { scroll, _, appeared in
            if onAppear && !appeared { scroll.flashScrollIndicators() }
            appeared = true
        })
    }

    func scrollIndicatorsFlash<Value: Equatable>(trigger: Value) -> some View {
        background(ScrollAttachment(initial: Optional<Value>.none) { scroll, _, previous in
            if let old = previous, old != trigger { scroll.flashScrollIndicators() }
            previous = .some(trigger)
        })
    }
}

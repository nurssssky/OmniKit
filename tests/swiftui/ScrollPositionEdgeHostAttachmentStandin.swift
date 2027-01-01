import SwiftUI
import UIKit

// A single owner keeps the real modifier's Sample between observations,
// matching the actual ScrollAttachment closure lifecycle. No offset policy.
protocol HostAttachment {
    @MainActor func owner() -> HostScrollOwner
}
final class HostScrollOwner {
    private let observeAction: @MainActor (UIScrollView) -> Void
    init(observe: @escaping @MainActor (UIScrollView) -> Void) { observeAction = observe }
    @MainActor func observe(_ scroll: UIScrollView) { observeAction(scroll) }
}
struct ScrollAttachment<Sample>: View, HostAttachment {
    let initial: Sample
    var observesChanges = false
    let update: @MainActor (UIScrollView, UIView, inout Sample) -> Void
    @MainActor func owner() -> HostScrollOwner {
        var sample = initial
        let marker = UIView()
        return HostScrollOwner { scroll in update(scroll, marker, &sample) }
    }
}

import SwiftUI

// Owned fake adapter only exchanges the real modifier's original restore /
// update closures in the same order as ScrollAttachment's actual reconnect:
// restore old sample, reset to initial, then update the replacement sample.
// It does not evaluate visibility, deduplicate callbacks or implement dates.
struct HostScroll {
    let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
}
struct HostMarker {
    let frame: CGRect
    var bounds: CGRect { CGRect(origin: .zero, size: frame.size) }
    func convert(_ bounds: CGRect, to scroll: HostScroll) -> CGRect { frame }
}
protocol HostAttachment {
    func owner() -> HostOwner
}
final class HostOwner {
    private let observeAction: (CGRect) -> Void
    private let detachAction: () -> Void
    init(observe: @escaping (CGRect) -> Void, detach: @escaping () -> Void) {
        observeAction = observe
        detachAction = detach
    }
    func observe(_ frame: CGRect) { observeAction(frame) }
    func detach() { detachAction() }
    func rematch(_ frame: CGRect) { detach(); observe(frame) }
}
struct ScrollAttachment<Sample>: View, HostAttachment {
    let initial: Sample
    var observesChanges = false
    var inContent = false
    var restore: ((HostScroll, Sample) -> Void)?
    let update: (HostScroll, HostMarker, inout Sample) -> Void

    func owner() -> HostOwner {
        var sample = initial
        var attached = false
        let scroll = HostScroll()
        return HostOwner(observe: { frame in
            attached = true
            update(scroll, HostMarker(frame: frame), &sample)
        }, detach: {
            guard attached else { return }
            attached = false
            restore?(scroll, sample)
            sample = initial
        })
    }
}

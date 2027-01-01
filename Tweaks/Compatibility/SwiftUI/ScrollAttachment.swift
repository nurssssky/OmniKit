import SwiftUI
import UIKit

// iOS 16 hosts a SwiftUI ScrollView and its background in sibling branches.
// Use only the unique scroll view with matching bounds in that local host.
// Never search a window or replace the scroll view's delegate.
struct ScrollAttachment<Sample>: UIViewRepresentable {
    let initial: Sample
    var observesChanges = false
    var inContent = false
    var allowsCenteredContent = false
    var restore: (@MainActor (UIScrollView, Sample) -> Void)?
    var outsideScroll: (@MainActor (UIView) -> Void)?
    var pan: (@MainActor (UIScrollView, inout Sample) -> Void)?
    let update: @MainActor (UIScrollView, UIView, inout Sample) -> Void

    func makeUIView(context: Context) -> Marker {
        Marker(self)
    }

    func updateUIView(_ view: Marker, context: Context) {
        view.configuration = self
        view.refresh(match: true)
    }

    static func dismantleUIView(_ view: Marker, coordinator: ()) {
        view.disconnect()
        view.configuration = nil
    }

    final class Marker: UIView {
        var configuration: ScrollAttachment?
        private var sample: Sample
        private weak var target: UIScrollView?
        private var observations: [NSKeyValueObservation] = []
        private var pending = false
        private var needsMatch = false

        init(_ configuration: ScrollAttachment) {
            self.configuration = configuration
            self.sample = configuration.initial
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            backgroundColor = .clear
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                disconnect()
            } else {
                refresh(match: true)
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            refresh(match: true)
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            if configuration?.outsideScroll != nil { refresh(match: true) }
        }

        private func resolve() -> UIScrollView? {
            guard window != nil, !bounds.isEmpty || configuration?.inContent == true else { return nil }
            var branch: UIView = self
            while let parent = branch.superview, !(parent is UIWindow) {
                if let enclosing = parent as? UIScrollView {
                    return configuration?.inContent == true ? enclosing : nil
                }
                if configuration?.inContent == false {
                    let frame = convert(bounds, to: parent)
                    let matches = parent.subviews.compactMap { $0 as? UIScrollView }.filter { view in
                        let candidate = view.frame
                        guard abs(candidate.midX - frame.midX) < 1, abs(candidate.midY - frame.midY) < 1 else {
                            return false
                        }
                        let sameWidth = abs(candidate.width - frame.width) < 1
                        let sameHeight = abs(candidate.height - frame.height) < 1
                        // A fixed frame can center a scroll view that shrank
                        // to its content along the non-scrolling dimension.
                        if configuration?.allowsCenteredContent == true {
                            return (sameWidth && candidate.height <= frame.height + 1)
                                || (sameHeight && candidate.width <= frame.width + 1)
                        }
                        return sameWidth && sameHeight
                    }
                    if !matches.isEmpty { return matches.count == 1 ? matches.first : nil }
                }
                branch = parent
            }
            return nil
        }

        func disconnect() {
            observations.removeAll()
            if let target {
                target.panGestureRecognizer.removeTarget(self, action: #selector(panChanged))
                configuration?.restore?(target, sample)
            }
            target = nil
            if let configuration { sample = configuration.initial }
        }

        private func connect(_ scroll: UIScrollView, configuration: ScrollAttachment) {
            sample = configuration.initial
            target = scroll
            guard configuration.observesChanges else { return }
            scroll.panGestureRecognizer.addTarget(self, action: #selector(panChanged))
            observations = [
                scroll.observe(\.bounds) { [weak self] _, _ in self?.refresh() },
                scroll.observe(\.contentSize) { [weak self] _, _ in self?.refresh() },
                scroll.observe(\.contentInset) { [weak self] _, _ in self?.refresh() },
            ]
        }

        @objc private func panChanged() {
            if let target, let pan = configuration?.pan {
                var value = sample
                pan(target, &value)
                if self.target === target { sample = value }
            }
            refresh()
        }

        // Coalesce UIKit observations and publish SwiftUI changes after layout.
        func refresh(match: Bool = false) {
            needsMatch = needsMatch || match
            guard !pending else { return }
            pending = true
            DispatchQueue.main.async { [weak self] in
                guard let self, let configuration = self.configuration else { return }
                self.pending = false
                if self.needsMatch {
                    self.needsMatch = false
                    let resolved = self.resolve()
                    if resolved !== self.target {
                        self.disconnect()
                        if let resolved { self.connect(resolved, configuration: configuration) }
                    }
                }
                if let target = self.target {
                    // A client callback can synchronously remove the view.
                    // Keep the sample local until the same target is confirmed.
                    var value = self.sample
                    configuration.update(target, self, &value)
                    if target === self.target { self.sample = value }
                } else if self.window != nil {
                    configuration.outsideScroll?(self)
                }
            }
        }
    }
}

extension UIScrollView {
    var omniOffsetLimits: CGRect {
        let inset = adjustedContentInset
        return CGRect(x: -inset.left, y: -inset.top,
                      width: max(0, contentSize.width + inset.left + inset.right - bounds.width),
                      height: max(0, contentSize.height + inset.top + inset.bottom - bounds.height))
    }
}

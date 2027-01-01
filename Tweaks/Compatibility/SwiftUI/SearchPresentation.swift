import SwiftUI
import UIKit

public struct SearchPresentationToolbarBehavior {
    fileprivate var keepsToolbar: Bool
    public static var automatic: Self { Self(keepsToolbar: false) }
    public static var avoidHidingContent: Self { Self(keepsToolbar: true) }
}

// Use SwiftUI's own search field, text binding, prompts, placement and
// environment. Only iOS 17's presentation switch needs a UIKit bridge.
private struct SearchPresentation: ViewModifier {
    @Binding var presented: Bool
    func body(content: Content) -> some View {
        content.background(SearchAttachment(request: .present(presented), binding: $presented))
    }
}

private struct SearchAttachment: UIViewRepresentable {
    enum Request: Equatable {
        case present(Bool)
        case keepToolbar(Bool)
    }

    let request: Request
    var binding: Binding<Bool>?

    func makeUIView(context: Context) -> Marker { Marker() }

    func updateUIView(_ marker: Marker, context: Context) {
        marker.request = request
        marker.binding = binding
        marker.scheduleUpdate()
    }

    static func dismantleUIView(_ marker: Marker, coordinator: ()) {
        marker.request = nil
        marker.binding = nil
        marker.detach()
    }

    final class Marker: UIView {
        var request: Request?
        var binding: Binding<Bool>?
        private weak var search: UISearchController?
        private var observation: NSKeyValueObservation?
        private var applied: Request?
        private var priorHiding: Bool?
        private var scheduled = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            accessibilityElementsHidden = true
            if window == nil { detach() } else { scheduleUpdate() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            scheduleUpdate()
        }

        func scheduleUpdate() {
            guard !scheduled, window != nil, request != nil else { return }
            scheduled = true
            // The navigation item gets its search controller after the
            // representables are mounted in the current SwiftUI update.
            DispatchQueue.main.async { [weak self] in
                self?.scheduled = false
                self?.apply()
            }
        }

        private func controller() -> UISearchController? {
            var nextResponder = next
            while let responder = nextResponder {
                if let host = responder as? UIViewController {
                    if let controller = host.navigationItem.searchController { return controller }
                    if host is UINavigationController { break }
                }
                nextResponder = responder.next
            }
            return nil
        }

        private func apply() {
            guard window != nil, let request else { return }
            let controller = controller()
            if controller !== search {
                detach()
                search = controller
            }
            guard let controller, applied != request else { return }
            applied = request
            switch request {
            case .present(let presented):
                if observation == nil {
                    // isSearching can lag until UIKit finishes presentation.
                    // Observe the actual controller without taking its delegate.
                    // Echoing our own change could overwrite a later dismissal.
                    observation = controller.observe(\.isActive, options: [.old, .new]) { [weak self] search, change in
                        guard let active = change.newValue, active != change.oldValue else { return }
                        DispatchQueue.main.async { [weak self, weak search] in
                            guard let self, let search, search === self.search, search.isActive == active,
                                  let binding = self.binding, self.request == .present(!active),
                                  binding.wrappedValue != active else { return }
                            binding.wrappedValue = active
                        }
                    }
                }
                if controller.isActive != presented { controller.isActive = presented }
            case .keepToolbar(let keep):
                if keep {
                    priorHiding = controller.hidesNavigationBarDuringPresentation
                    controller.hidesNavigationBarDuringPresentation = false
                } else {
                    restoreToolbar()
                }
            }
        }

        private func restoreToolbar() {
            if let search, let priorHiding, !search.hidesNavigationBarDuringPresentation {
                search.hidesNavigationBarDuringPresentation = priorHiding
            }
            priorHiding = nil
        }

        func detach() {
            observation?.invalidate()
            observation = nil
            restoreToolbar()
            search = nil
            applied = nil
        }
    }
}

public extension View {
    func searchable(text: Binding<String>, isPresented: Binding<Bool>,
                    placement: SearchFieldPlacement = .automatic, prompt: Text? = nil) -> some View {
        modifier(SearchPresentation(presented: isPresented))
            .searchable(text: text, placement: placement, prompt: prompt)
    }

    func searchable(text: Binding<String>, isPresented: Binding<Bool>,
                    placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    @_disfavoredOverload
    func searchable<S: StringProtocol>(text: Binding<String>, isPresented: Binding<Bool>,
                                       placement: SearchFieldPlacement = .automatic, prompt: S) -> some View {
        searchable(text: text, isPresented: isPresented, placement: placement, prompt: Text(prompt))
    }

    func searchPresentationToolbarBehavior(_ behavior: SearchPresentationToolbarBehavior) -> some View {
        background(SearchAttachment(request: .keepToolbar(behavior.keepsToolbar)))
    }
}

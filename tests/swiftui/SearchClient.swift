import Combine
import SwiftUI
import UIKit

private final class SearchModel: ObservableObject {
    @Published var text = "first"
    @Published var presented = false
    @Published var keepToolbar = true
}

private struct SearchFixture: View {
    @ObservedObject var model: SearchModel

    var body: some View {
        NavigationStack {
            Color.green
                .navigationTitle("OmniKit")
                .searchable(text: $model.text, isPresented: $model.presented,
                            placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Find"))
                .searchPresentationToolbarBehavior(model.keepToolbar ? .avoidHidingContent : .automatic)
        }
    }
}

extension SwiftUIClient {
    @MainActor
    static func verifySearch() {
        let model = SearchModel()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        let host = UIHostingController(rootView: SearchFixture(model: model))
        window.addSubview(host.view)
        host.view.frame = window.bounds
        host.beginAppearanceTransition(true, animated: false)
        host.endAppearanceTransition()
        host.view.layoutIfNeeded()
        func find(_ host: UIViewController) -> UISearchController? {
            if let search = host.navigationItem.searchController { return search }
            return host.children.compactMap(find).first
        }
        runFrames { find(host)?.hidesNavigationBarDuringPresentation == false }
        let controller = find(host)!
        let bar = controller.searchBar
        precondition(!controller.isActive && !controller.hidesNavigationBarDuringPresentation)
        precondition(bar.text == "first" && bar.placeholder == "Find")
        model.text = "next"
        model.presented = true
        runFrames { controller.isActive && bar.text == "next" }
        precondition(controller.isActive && bar.text == "next" && find(host) === controller)
        // The helper has no foreground scene. Supply the completion
        // callbacks UIKit would otherwise deliver at the end of the animation.
        controller.delegate?.didPresentSearchController?(controller)
        bar.delegate?.searchBarTextDidBeginEditing?(bar)
        bar.text = "typed"
        bar.delegate?.searchBar?(bar, textDidChange: "typed")
        runFrames { model.text == "typed" }
        precondition(model.text == "typed" && model.presented && controller.isActive)
        model.presented = false
        runFrames { !controller.isActive }
        precondition(!controller.isActive)
        controller.delegate?.didDismissSearchController?(controller)
        model.keepToolbar = false
        runFrames { controller.hidesNavigationBarDuringPresentation }
        precondition(controller.hidesNavigationBarDuringPresentation)
        // A command-line host has no active window scene to finish an
        // animated dismissal. Use a second stack for UIKit-originated changes.
        let other = SearchModel()
        let otherWindow = UIWindow(frame: window.bounds)
        let otherHost = UIHostingController(rootView: SearchFixture(model: other))
        otherWindow.addSubview(otherHost.view)
        otherHost.view.frame = otherWindow.bounds
        otherHost.beginAppearanceTransition(true, animated: false)
        otherHost.endAppearanceTransition()
        otherHost.view.layoutIfNeeded()
        runFrames { find(otherHost)?.hidesNavigationBarDuringPresentation == false }
        runFrames(for: 0.1)
        let second = find(otherHost)!
        second.isActive = true
        second.delegate?.didPresentSearchController?(second)
        second.searchBar.delegate?.searchBarTextDidBeginEditing?(second.searchBar)
        runFrames { other.presented }
        runFrames(for: 0.1)
        precondition(other.presented && second.isActive && !model.presented && !controller.isActive)
        second.isActive = false
        second.delegate?.didDismissSearchController?(second)
        runFrames { !other.presented }
        precondition(!other.presented)
        otherHost.view.removeFromSuperview()
        second.isActive = true
        runFrames(for: 0.05)
        precondition(!other.presented)
        model.keepToolbar = true
        runFrames { !controller.hidesNavigationBarDuringPresentation }
        precondition(!controller.hidesNavigationBarDuringPresentation)
        host.view.removeFromSuperview()
        precondition(controller.hidesNavigationBarDuringPresentation)
        print("SWIFTUI_SEARCH_PASS prompt=Find text=both presentation=both toolbar=restored")
    }
}

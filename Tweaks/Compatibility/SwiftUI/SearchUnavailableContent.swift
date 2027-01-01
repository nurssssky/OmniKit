import SwiftUI

public struct SearchUnavailableContent {
    public struct Label: View {
        fileprivate let query: String

        public var body: some View {
            SwiftUI.Label {
                if query.isEmpty {
                    Text("No Results")
                } else {
                    Text("No Results for “\(query)”")
                }
            } icon: {
                Image(systemName: "magnifyingglass")
            }
        }
    }

    public struct Description: View {
        public var body: some View { Text("Try a different search.") }
    }

    public struct Actions: View {
        public var body: some View { EmptyView() }
    }
}

public extension ContentUnavailableView where
    Label == SearchUnavailableContent.Label, Description == SearchUnavailableContent.Description,
    Actions == SearchUnavailableContent.Actions {
    static var search: Self { search(text: "") }

    static func search(text: String) -> Self {
        Self(label: { Label(query: text) }, description: { Description() }, actions: { Actions() })
    }
}

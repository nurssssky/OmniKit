import Foundation
import SwiftUI

private struct UnavailableLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 8) {
            configuration.icon.font(.largeTitle).foregroundStyle(.secondary)
            configuration.title
        }
    }
}

public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
    private let label: Label
    private let description: Description
    private let actions: Actions

    public init(@ViewBuilder label: () -> Label,
                @ViewBuilder description: () -> Description = { EmptyView() },
                @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.label = label()
        self.description = description()
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: 8) {
            label.font(.title2.bold()).labelStyle(UnavailableLabelStyle())
            description.font(.body).foregroundStyle(.secondary)
            actions
        }
        .multilineTextAlignment(.center)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

public extension ContentUnavailableView where
    Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) {
        self.init(label: { SwiftUI.Label(title, systemImage: name) }, description: { description })
    }

    init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) {
        self.init(label: { SwiftUI.Label(title, image: name) }, description: { description })
    }

    // Resolve the complete resource through the iOS 16 Foundation API.
    // Keep formatted argument attributes rather than treating the resource
    // key as its title. The SDK's resource overloads emit into the client.
    @_alwaysEmitIntoClient
    @_disfavoredOverload
    init(_ title: LocalizedStringResource, systemImage name: String, description: Text? = nil) {
        self.init(label: {
            SwiftUI.Label {
                Text(AttributedString(localized: title))
            } icon: {
                Image(systemName: name)
            }
        }, description: { description })
    }

    @_alwaysEmitIntoClient
    @_disfavoredOverload
    init(_ title: LocalizedStringResource, image name: String, description: Text? = nil) {
        self.init(label: {
            SwiftUI.Label {
                Text(AttributedString(localized: title))
            } icon: {
                Image(name)
            }
        }, description: { description })
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) {
        self.init(label: { SwiftUI.Label(title, systemImage: name) }, description: { description })
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, image name: String, description: Text? = nil) {
        self.init(label: { SwiftUI.Label(title, image: name) }, description: { description })
    }
}

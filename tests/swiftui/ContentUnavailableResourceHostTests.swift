import Foundation
import SwiftUI
import UnavailableHost

@main
struct ContentUnavailableResourceHostTests {
    static func main() {
        typealias LabelContent = SwiftUI.Label<Text, Image>
        typealias Placeholder = ContentUnavailableView<LabelContent, Text?, EmptyView>
        func fields(_ value: Placeholder) -> (LabelContent, Text?, EmptyView) {
            // The initializer stores its original content. Inspect this
            // owner's representation, not a native SwiftUI layout.
            let parts = Array(Mirror(reflecting: value).children.map(\.value))
            precondition(parts.count == 3)
            return (parts[0] as! LabelContent, parts[1] as! Text?, parts[2] as! EmptyView)
        }
        let resource = LocalizedStringResource(key: "account.unavailable", table: "Account",
                                               bundle: "AccountResources", locale: "fr")
        let marker = "account.unavailable|Account|AccountResources|fr"
        let named = fields(ContentUnavailableView(resource, image: "offline"))
        precondition(named.0.title.source == "attributed" && named.0.title.value == marker)
        precondition(named.0.icon.name == "offline" && named.0.icon.kind == "asset")
        precondition(named.1 == nil)

        let described = fields(ContentUnavailableView(resource, systemImage: "wifi.slash", description: Text("Retry")))
        precondition(described.0.title.source == "attributed" && described.0.title.value == marker)
        precondition(described.0.icon.name == "wifi.slash" && described.0.icon.kind == "system")
        precondition(described.1?.value == "Retry")

        let literalSystem = fields(ContentUnavailableView("Offline", systemImage: "wifi"))
        let literalNamed = fields(ContentUnavailableView("Offline", image: "offline"))
        precondition(literalSystem.0.title.source == "key" && literalNamed.0.title.source == "key",
                     "new overload must not make legacy literals ambiguous or change localization path")
        let dynamic: String = "Offline"
        let literalValue = fields(ContentUnavailableView(dynamic, systemImage: "wifi"))
        let substr = fields(ContentUnavailableView(dynamic.dropFirst(), image: "offline"))
        precondition(literalValue.0.title.source == "string" && substr.0.title.value == "ffline")

        // Existing builder overloads and defaults remain inferable.
        let _: ContentUnavailableView<Text, EmptyView, EmptyView> = ContentUnavailableView { Text("Label only") }
        let _: ContentUnavailableView<Text, Text, EmptyView> = ContentUnavailableView {
            Text("Label")
        } description: {
            Text("Detail")
        }
        let _: ContentUnavailableView<Text, EmptyView, Text> = ContentUnavailableView {
            Text("Label")
        } actions: {
            Text("Action")
        }
        print("CONTENT_UNAVAILABLE_RESOURCE_HOST_PASS resource=forwarded asset=correct system=correct description=optional literal=localized generic=retained builder=retained")
    }
}

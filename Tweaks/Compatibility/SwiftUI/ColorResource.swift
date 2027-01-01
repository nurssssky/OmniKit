import OmniKitResources
import SwiftUI

public extension Color {
    init(_ resource: ColorResource) {
        self.init(resource.name, bundle: resource.bundle)
    }
}

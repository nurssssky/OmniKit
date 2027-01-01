import OmniKitResources
import SwiftUI

public extension Image {
    init(_ resource: ImageResource) {
        self.init(resource.name, bundle: resource.bundle)
    }
}

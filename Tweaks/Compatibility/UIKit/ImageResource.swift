import OmniKitResources

extension UIImage {
    // An allocating class initializer receives the metatype and returns an
    // owned object. Preserve UIKit's asset selection and image cache.
    @_silgen_name("$sSo7UIImageC5UIKitE8resourceAB21DeveloperToolsSupport13ImageResourceV_tcfC")
    public static func __omniImage(resource: __owned ImageResource) -> UIImage {
        UIImage(named: resource.name, in: resource.bundle, compatibleWith: nil) ?? UIImage()
    }
}

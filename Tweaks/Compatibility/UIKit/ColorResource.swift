import OmniKitResources

extension UIColor {
    @_silgen_name("$sSo7UIColorC5UIKitE8resourceAB21DeveloperToolsSupport13ColorResourceV_tcfC")
    public static func __omniColor(resource: __owned ColorResource) -> UIColor {
        UIColor(named: resource.name, in: resource.bundle, compatibleWith: nil) ?? .clear
    }
}

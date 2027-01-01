import OmniKitTraitBridge

extension UIAction {
    // Match the allocating initializer, including ownership of the handler
    // and all reference-counted arguments transferred by modern callers.
    @_silgen_name("$sSo8UIActionC5UIKitE5title8subtitle5image13selectedImage10identifier20discoverabilityTitle10attributes5state7handlerABSS_SSSgSo7UIImageCSgAPSo0A10IdentifieraSgAMSo23UIMenuElementAttributesVSo0pQ5StateVyABctcfC")
    @MainActor
    public static func __omniAction(
        title: __owned String = "",
        subtitle: __owned String? = nil,
        image: __owned UIImage? = nil,
        selectedImage: __owned UIImage? = nil,
        identifier: __owned UIAction.Identifier? = nil,
        discoverabilityTitle: __owned String? = nil,
        attributes: UIMenuElement.Attributes = [],
        state: UIMenuElement.State = .off,
        handler: __owned @escaping UIActionHandler
    ) -> UIAction {
        omnikit_makeUIAction(
            title,
            subtitle,
            image,
            selectedImage,
            identifier,
            discoverabilityTitle,
            attributes,
            state,
            handler
        )
    }
}

#import "include/TraitBridge.h"

UIAction *omnikit_makeUIAction(
    NSString *title,
    NSString *_Nullable subtitle,
    UIImage *_Nullable image,
    UIImage *_Nullable selectedImage,
    UIActionIdentifier _Nullable identifier,
    NSString *_Nullable discoverabilityTitle,
    UIMenuElementAttributes attributes,
    UIMenuElementState state,
    UIActionHandler handler
) {
    UIImage *effectiveImage = (state == UIMenuElementStateOn && selectedImage) ? selectedImage : image;
    UIAction *action = [UIAction actionWithTitle:title image:effectiveImage identifier:identifier handler:handler];
    action.subtitle = subtitle;
    action.discoverabilityTitle = discoverabilityTitle;
    action.attributes = attributes;
    action.state = state;
    return action;
}

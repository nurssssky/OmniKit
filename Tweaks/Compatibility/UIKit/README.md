# Experimental UIKit adapter

This arm64 library compiles with `-module-name UIKit -import-underlying-module`
so its Swift protocol descriptors, witness tables, and built-in trait types
carry the real `5UIKit` module context. It exports 83 symbols missing on iOS 16:

- `UIView.animate(springDuration:bounce:initialSpringVelocity:delay:options:animations:completion:)` (`SpringAnimation.swift`)
- `UIAction.init(title:subtitle:image:selectedImage:identifier:discoverabilityTitle:attributes:state:handler:)` (`UIActionSelectedImage.swift` + `ActionBridge.m`), choosing `selectedImage` when `state == .on`
- `UIPopoverPresentationControllerSourceItem.frame(in:)` (`PopoverSourceItem.swift`)
- The iOS 17 `UITraitDefinition` / `_UICustomRawRepresentableTraitDefinition` /
  `UIMutableTraits` / `UITraitOverrides` family, 10 built-in `UITrait*`
  definitions (`DisplayScale`, `LayoutDirection`, `VerticalSizeClass`,
  `HorizontalSizeClass`, `UserInterfaceStyle`, `PreferredContentSizeCategory`,
  `ActiveAppearance`, `LegibilityWeight`, `AccessibilityContrast`,
  `SceneCaptureState`), `UITraitCollection` subscripts and
  `modifyingTraits(_:)`, and `traitOverrides` on `UIView`, `UIViewController`,
  and `UIWindowScene` (`Traits.swift`).
- `registerForTraitChanges(_:handler:)` on `UIView`, `UIViewController`, and
  `UIWindowScene` plus `UIView.unregisterForTraitChanges(_:)`
  (`TraitRegistration.swift`), backed by associated storage and a one-time
  `traitCollectionDidChange:` forwarder installed only on first registration.
- `UITextSelectionDisplayInteraction` (`TextSelectionDisplayInteraction.m`),
  `UITab` (`Tab.m`), `UIUpdateActionPhase` (`UpdateActionPhase.m`), and
  `UIUpdateLink` + `UIUpdateInfo` (`UpdateLink.m`, backed by `CADisplayLink`).

Build on Linux with the Theos iOS 16.5 SDK and Swift 5.8 toolchain by setting
`OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and `OMNIKIT_EXPERIMENTAL_UIKIT=1`
when running `make package`. Clients must explicitly link
`@rpath/libOmniKitUIKit.dylib`; it is excluded from ordinary and early-launch
packages.

## Known limits

- Negative `bounce` values clamp to damping ratio `1.0` because iOS 16's
  `UIView.animate(withDuration:delay:usingSpringWithDamping:...)` models
  non-oscillating springs at damping `1.0` rather than overdamped values.
- `UIPopoverPresentationControllerSourceItem.frame(in:)` returns `nil` when
  the source item and reference view are not attached to the same `UIWindow`
  (except when the source item is `referenceView` itself), and uses
  `responds(to:)` for non-custom `UIBarButtonItem` / `UITabBarItem` views.
- `UIWindowScene` has no `traitCollectionDidChange:` selector on iOS 16, so
  registrations on `UIWindowScene` are stored without automatic callbacks.
- `traitCollectionDidChange:` dispatches registered handlers on trait changes
  without per-trait diff filtering.
- `UIAccessibilityTraitToggleButton`, `UIAccessibilityCustomActionCategoryEdit`,
  `UIAccessibilityPriorityHigh`,
  `UIAccessibilitySpeechAttributeAnnouncementPriority`, and
  `UIImage.init(resource:)` are not included here (their iOS 17/18 constant
  values or `DeveloperToolsSupport.ImageResource` types are absent from the
  iOS 16.5 SDK).
- `UIUpdateLink` drives handlers via `CADisplayLink` rather than iOS 18's
  phase-ordered UI update scheduler, so all registered phases run together on
  each display-link tick and `UIUpdateInfo` derives timestamps from
  `CADisplayLink.timestamp` / `targetTimestamp`.
- `UITab` stores metadata and resolves `viewController` lazily from its
  provider, without modifying iOS 16 `UITabBarController` layout.
- `tests/uikit/test-packaged-device.sh` verifies explicit linkage (65 bound
  symbols in `UIKitClient`) and runtime behavior on `iPad6,4`
  (`iPadOS 16.7.16`).

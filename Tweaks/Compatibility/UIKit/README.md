# Experimental UIKit adapter

This arm64 library compiles with `-module-name UIKit -import-underlying-module`
so its Swift protocol descriptors, witness tables, and built-in trait types
carry the real `5UIKit` module context. Its explicit manifest has 99 compatibility exports:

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
  Opaque cancellation tokens carry only identity: unregistering or destroying
  the observed object releases the list-owned closure even if its token is
  retained separately. A closure that strongly captures its observer can
  still create the usual reference cycle.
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
- The existing `traitCollectionDidChange:` forwarder compares known built-in
  trait values directly using their declared types (including raw values for
  imported enums). On the legacy Swift runtime, dynamic `Equatable` discovery
  for an imported size-class enum can be unavailable even for equal native
  values. Custom values retain the dynamic `Equatable` comparison and
  conservative notification when comparison is unavailable. This is not
  native automatic trait propagation.
- A concrete `UIView.traitOverrides.layoutDirection` projects immediate
  content layout through the public iOS 16 `semanticContentAttribute` only
  when the caller's attribute was unspecified. It restores only a value the
  adapter assigned and still owns, and leaves explicit playback, spatial,
  or forced attributes and detectable external native assignments intact.
  An external assignment of the identical current value cannot be distinguished
  from no assignment without a hook. This is not native trait-collection or
  subtree propagation; controller and scene override behavior is unchanged.
- Resource initializers use the existing named bundle image/color APIs; an
  unavailable asset yields an empty image or clear color. The toggle-button
  accessibility trait uses the legacy button trait.
- `UIUpdateLink` drives handlers via `CADisplayLink` rather than iOS 18's
  phase-ordered UI update scheduler, so all registered phases run together on
  each display-link tick and `UIUpdateInfo` derives timestamps from
  `CADisplayLink.timestamp` / `targetTimestamp`. The link starts enabled, as
  documented, but does not allocate a legacy display link before its first
  action. Explicit disable prevents action registration from starting the
  driver, and reenable preserves the frame-rate preference. Expired weak
  target actions are pruned even for hidden windows; a link with no remaining
  live actions stops polling without changing its requested enabled state,
  and a newly registered live action can restart it. A view-based link
  keeps a weak reference to its view and dispatches actions only while it belongs to a
  non-hidden window; detach/hide stops actions without changing the requested
  enabled state, reattach/show resumes them, and a released view stops its
  display link. The adapter may still poll display ticks while a live view is
  detached/hidden; it does not reproduce passive update observation, scene
  activation, display retargeting, or native update phases.
- `UITab` stores metadata and resolves `viewController` lazily from its
  provider, without modifying iOS 16 `UITabBarController` layout.
- `UITextSelectionDisplayInteraction` positions only caller-supplied views
  using public iOS 16 `UITextInput` caret and selection rectangles, converted
  from the input's coordinate view. Selection update requests coalesce on the
  main queue; deactivation, empty or invalid geometry, and detachment clear
  stale display. A single plain highlight view can draw a continuous band,
  not disjoint or multiline highlights. Endpoint handle positions preserve
  their supplied sizes but are only approximate. The documented optional
  `selectionContainerViewBelowText(for:)` delegate callback can choose the
  parent for caller-supplied highlight, handles, and caret in the same view
  hierarchy; geometry is converted into that parent. Nil keeps the existing
  host fallback, and invalid containers, removal, or deactivation do not draw
  stale selection UI. Managed views migrate only from their previous parent;
  independent owner reparenting is preserved. The adapter does not provide
  system cursor/handle widgets, newer selection-view protocol behavior,
  blinking, vertical writing, or selection gestures.
- `tests/uikit/test-packaged-device.sh` verifies explicit linkage (65 bound
  symbols in `UIKitClient`) and runtime behavior on `iPad6,4`
  (`iPadOS 16.7.16`).

## Owned host-only selection, update-link and layout-direction link gate

Run this test against a built experimental package (or a directory containing
`libOmniKitUIKit.dylib` and `libOmniKitResources.dylib`) with the configured
Linux Theos toolchain and `llvm-nm` on `PATH`:

```sh
THEOS=/path/to/theos bash tests/uikit/test-host-link.sh path/to/package.deb
```

By default all temporary output is removed. To retain only the three unsigned
owned client executables after successful linkage, specify a new or empty
(non-symlink) output directory whose parent already exists:

```sh
OUTPUT_DIR=/path/to/empty-or-new-folder THEOS=/path/to/theos \
    bash tests/uikit/test-host-link.sh path/to/package.deb
```

The script prints the SHA-256 for each retained executable and refuses to
overwrite existing files. The RTL client expects the same UIKit and Resources
provider dylibs from the original package at runtime; they are not copied
into the artifact directory. The two direct-source fixtures use only public
legacy system frameworks, not the package implementations of their classes.

This test never signs, installs, runs, or contacts a device. It compiles and
ordinarily links three owned arm64 iOS 16 clients:

- `TextSelectionGeometryClient.m` includes the adapter's own class implementation
  and supplies deterministic public UIKit text-input geometry. It must not also
  link the package implementation of the class. Its runtime assertions cover
  converted caret/highlight geometry, update coalescing, disjoint/invalid/absent
  selection, activation, replacement, and clean detachment.
- `UpdateLinkVisibilityClient.m` includes the owned update-link implementation
  and links the existing phase implementation separately. Its original
  dispatcher assertions cover detached/hidden, visible, reattached and released
  views, default-enable/zero-action driver ownership, disabled registration,
  disable/reenable, frame-rate preference forwarding and persistence,
  convenience/generic factory behavior, weak link ownership, and reentrant
  detachment. Preserve this compile/link coverage, but its synthetic UIWindow
  visibility getter is not a valid command-line substitute for a real
  UIWindowScene: an authorized 141 command-line run hit UIKit's scene/window
  assertion before acceptance markers. Visible-window/mid-dispatch native
  acceptance needs a separate ordinary app with an OS-supplied active scene
  and real visibility changes. It must not also link the package classes.
- `UIKitClient.swift` uses a host-link-only compilation branch to invoke the
  **same** layout-direction regression as its full owned client. The host test
  builds the real source import modules using the configured iOS 16.5 SDK and
  compiler resources, then verifies each expected import is bound to the actual
  supplied UIKit adapter. Its runtime assertions cover the real native
  immediate-content direction, explicit semantics, restoration and existing
  style behavior.

The full `test-packaged-device.sh` still exercises its existing suite and the
layout-direction regression when run in an authorized environment. It does not
exercise the separate direct-source fixtures. Their runtime acceptance requires
an ordinary authorized iOS execution environment and the following markers:

- `UIKIT_SELECTION_GEOMETRY_PASS`, `UIKIT_SELECTION_BAND_PASS`,
  `UIKIT_SELECTION_CONTAINER_PASS`, and `UIKIT_SELECTION_CONTAINER_LIFETIME_PASS`
  for the selection fixture;
- `UIKIT_UPDATE_LINK_VISIBILITY_PASS`, `UIKIT_UPDATE_LINK_DEFAULT_PASS`,
  and `UIKIT_UPDATE_LINK_EXPIRED_TARGET_PASS` for the update-link fixture
  (`UIKIT_UPDATE_DEFAULT_PASS` in the complete packaged client also checks
  the provider's default enabled property);
- `UIKIT_LAYOUT_DIRECTION_PASS` and `UIKIT_TRAIT_TOKEN_LIFETIME_PASS` for the
  shared host-link fixture or full packaged client.

The original update-link markers remain separate acceptance requirements; the
command-line fixture's failed scene context did not establish them. Real
visible-window dispatch and display refresh require an ordinary owned app with
an OS-supplied visible scene. The existing packaged client emits its
`updateFired` result but does not require `true`, and its hidden window is not
proof of a live visible-window scheduler. The host-link and
`UIKIT_HOST_ARTIFACTS_RETAINED` markers are not runtime or visual verification.
No device execution is required by this host gate.

For the distinct no-window update-link lifecycle and expired-target diagnostic,
see [the owned detached fixture](../../../tests/uikit/README.md#owned-detached-update-link-diagnostic).
Its separate host-only runner does not change this three-client gate. An
owned 141 native run passed both detached modes; those results do not replace
any original visibility, mid-dispatch, or full packaged-client marker.

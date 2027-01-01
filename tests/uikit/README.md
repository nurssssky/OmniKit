# Owned UIKit client geometry regression

`UIKitClient.verifyPopoverGeometry()` is shared by the existing host-link-only
branch and the complete packaged client. It exercises the existing iOS 17
`UIPopoverPresentationControllerSourceItem.frame(in:)` adapter, linking its
real symbol from the supplied package. The iOS 16.5 SDK already declares the
source-item protocol and the `UIView` and `UILayoutGuide` conformances.

The fixture lays out a guide with an explicitly nonzero origin using absolute
left/top and dimensional constraints, then converts its owning-view-local
`layoutFrame` into a nested same-window reference coordinate space. It also
scales a nested view about its center with a nonzero bounds origin, following
UIKit's documented `bounds`, `center`, `transform`, and `convert` behavior
rather than reading an undefined transformed `frame`. Both checks first
assert exact native public UIKit conversion against independently calculated
geometry and then assert the same result from the source-item adapter.

Public references:

- [UILayoutGuide.layoutFrame](https://developer.apple.com/documentation/uikit/uilayoutguide/layoutframe)
- [UIView.layoutIfNeeded()](https://developer.apple.com/documentation/uikit/uiview/layoutifneeded())
- [UIView.transform](https://developer.apple.com/documentation/uikit/uiview/transform)
- [UIView.convert(_:to:) rectangle conversion](https://developer.apple.com/documentation/uikit/uiview/convert(_:to:)-2kf3d)

Host compilation/linkage is the existing command in the UIKit adapter README;
its binding check explicitly requires the packaged Popover symbol. Only normal
authorized iOS execution can emit the new runtime acceptance marker:

```text
POPOVER_GEOMETRY_PASS guide=39,55,50,35 transformed=85,75,60,60 sameWindow=ok
```

This test is limited to public same-window geometry. It does not infer
cross-window or noncustom bar-item behavior, use private selectors, require
visible UI, or establish native modern UIKit parity.

## Owned detached UpdateLink diagnostic

`UpdateLinkDetachedClient.m` is a distinct, direct-source fixture for a
command-line UIKit context without a `UIWindowScene`. It includes the owning
UpdateLink source and normally links the existing phase implementation. It
never creates a UIWindow, fabricates visibility, uses a nil scene factory, or
invokes a private UIKit method. It exercises only genuinely detached UIViews,
public CADisplayLink properties, and the owned adapter's tick/lifetime logic;
reflection is restricted to that owned direct-source class.

Compile and link on Linux with the same iOS 16.5 Theos toolchain without a
package, device, signing, or modern SDK:

```sh
THEOS=/path/to/theos bash tests/uikit/test-detached-update-link-host.sh
```

An optional unused output executable path whose parent already exists retains
that one unsigned binary and prints its SHA-256. The default cleans all private
temporary output. Every host PASS remains `runtime=not-run`.

In an ordinary authorized native environment, the fixture has two separate
arguments, `lifecycle` and `expired-targets`. Its 141-source native run emitted
both final acceptance markers and every preceding checkpoint:

```text
UIKIT_UPDATE_DETACHED_LIFECYCLE_PASS default=enabled ranges=forwarded disabled=quiet reenabled=driver owner=released view=released
UIKIT_UPDATE_DETACHED_EXPIRED_TARGET_PASS detached=stopped disabled=quiet restart=driverOnly mixed=preserved callbacks=none
```

These verify detached driver ownership, range forwarding, quiet disabled and
detached state, weak owner/view cleanup, expired-target pruning before the
visibility gate, restart driver creation, and preservation of a mixed live
action. The fixture intentionally makes no claim about real visible-window
callbacks, actual refresh cadence, mid-dispatch expiry, nested dispatch, or
reentrant reset. Those original `UpdateLinkVisibilityClient.m` checks remain
separate. Its command-line synthetic window/getter hit a UIKit scene assertion;
a genuine native visibility acceptance run requires an ordinary owned UIKit
app with an OS-supplied active UIWindowScene and real window visibility. Do not
substitute detached markers or host-link results for those checks or for
`test-packaged-device.sh` runtime acceptance.

## Owned controlled trait callback filtering

`TraitsFilterDifferential.swift` and `TraitComparatorMatrix.swift` are
separate direct-source Swift fixtures. Each compiles the existing owning
`Traits.swift` and `TraitRegistration.swift` and their existing bridge into
its uniquely named owned executable module, with the real iOS 16.5 UIKit
module imported implicitly. Neither links the UIKit/Resources package
providers or invents a legacy SDK conformance. The host runner is deliberately
separate from `test-host-link.sh` and `test-packaged-device.sh`:

```sh
THEOS=/path/to/theos bash tests/uikit/test-trait-registration-host.sh
```

An optional new or empty non-symlink output directory with an existing parent
retains both unsigned executables and prints their SHA-256 values. Otherwise
all temporary output is removed. This command never signs, installs, invokes
an iOS executable, or contacts a device. Host PASS means only compile/link.

The controlled diagnostics use a detached owned UIView subclass, actual
public SDK `UITraitCollection` values, and an explicitly driven superclass
`traitCollectionDidChange` callback. This is not automatic UIKit callback
propagation and requires no window or scene. `TraitsFilterDifferential`
accepts one of `keys`, `control`, `style`, `size`, `nil`, `sequence`. Its
`control` mode exercises the public callback with no registrations; `style`
and `size` isolate changed keys; `nil` checks suppression with no previous
collection; `sequence` checks unchanged, either/both keys, callback identity,
empty/mistyped interests and unregister. The diagnostic logs exact native
raw values, collection identity, and dynamic equality availability during
callback delivery. A 141-source native differential reproduced an unchanged
size-class false positive with `Equatable` unavailable (even the same
collection), then verified the typed built-in comparator correction.

Run only in an ordinary authorized native environment; require the respective
`OWNED_TRAIT_FILTER_DIFF_ENTRY mode=...` and
`OWNED_TRAIT_FILTER_DIFF_PASS mode=...` as well as these substantive markers:

```text
UIKIT_TRAIT_DIAG_KEYS_PASS native=3 style+size=owned-subscript
UIKIT_TRAIT_DIAG_CONTROL_PASS detached-super-callback=returned registration=none
UIKIT_TRAIT_DIAG_STYLE_PASS style=1 size=0 context=controlled-detached
UIKIT_TRAIT_DIAG_SIZE_PASS style=0 size=1 context=controlled-detached
UIKIT_TRAIT_DIAG_NIL_PASS style=0 size=0 context=controlled-detached
UIKIT_TRAIT_DIAG_SEQUENCE_PASS style=2 size=2 combined=4 unchanged=quiet unregister=quiet environment=typed previous=preserved context=controlled-detached
```

`TraitComparatorMatrix` has no arguments. It verifies all 11 known comparator
branches, including stable active appearance on iOS, the adapter's own
stored capture-state value and default Bool, and both custom Equatable and
deliberately non-Equatable values. It requires its own entry/final markers
`OWNED_TRAIT_COMPARATOR_MATRIX_ENTRY` and `OWNED_TRAIT_COMPARATOR_MATRIX_PASS`
plus:

```text
UIKIT_TRAIT_COMPARATOR_MATRIX_PASS known=11 active-default=quiet customEquatable=filtered customOpaque=conservative context=controlled-detached
```

The 141-source native before/after matrix failed the baseline's stable case
for both size classes, active appearance, legibility, contrast and the owned
capture-state value, then passed all fixed-case checks. Only the deliberately
non-Equatable custom value notified for unchanged collections, as intended.

A wrapper exit or host success alone is not acceptance. These direct-source
markers do not establish packaged-provider linkage, native scene propagation,
window visibility or any of the original full packaged runtime acceptance
markers. Separate layout-direction and token-lifetime checks in
`UIKitClient.swift` remain unchanged.

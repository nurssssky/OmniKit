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

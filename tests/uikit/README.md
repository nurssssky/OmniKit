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

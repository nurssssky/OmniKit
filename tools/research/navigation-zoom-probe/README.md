# Owned navigation zoom research probe

**Research only.** No production module, Mach-O export or library linkage is
added. This is not a declaration of iOS 18 `NavigationTransition` ABI
compatibility or a SwiftUI `NavigationStack` backport. The older SDK has no
matched navigation zoom API.

The narrow experiment is a real geometry-driven zoom in an **owned**
`UINavigationController`. The prototype registers UIKit source views by host
scope, namespace and identifier, converts the selected source's frame to the
actual transition container, and animates a detail snapshot from that frame to
the detail frame (and in reverse on pop). It deliberately resolves the current
source anew on pop: replacement, teardown, disappearance or motion cannot
reuse old push coordinates. An unavailable source takes a fade path instead of
a stale zoom. The registry does not own its source views. The controller's
delegate is installed only on its own navigation controller.

## Host regression

Run with a Swift compiler installed on the host:

```sh
OMNIKIT_HOST_SWIFTC=/path/to/swiftc bash tools/research/navigation-zoom-probe/test-host.sh
```

The test checks matching IDs in different namespaces/scopes, first/mid/last
geometry, out-of-range and non-finite progress, re-registration after source
recycling, stale unregister, moved source between push and pop, disappeared
source fallback and deallocation of a weakly held marker. Success prints
`NAVIGATION_ZOOM_GEOMETRY_PASS`.

## UIKit fixture (not executed automatically)

`UIKitProbe.swift` contains an explicit owned navigation controller fixture,
not application code. Compile it and `ZoomGeometry.swift` with the already
configured iOS 16.5 toolchain, in an isolated output directory:

```sh
mkdir -p /tmp/omnikit-zoom-probe
"$THEOS/toolchain/linux/iphone/bin/swiftc" -frontend \
  -target arm64-apple-ios16.0 -sdk "$THEOS/sdks/iPhoneOS16.5.sdk" \
  -resource-dir "$THEOS/toolchain/linux/iphone/lib/swift" \
  -module-name NavigationZoomProbe -module-cache-path /tmp/omnikit-zoom-probe/cache \
  -parse-as-library -swift-version 5 -O -c \
  tools/research/navigation-zoom-probe/ZoomGeometry.swift \
  tools/research/navigation-zoom-probe/UIKitProbe.swift \
  -o /tmp/omnikit-zoom-probe/NavigationZoomProbe.o
```

A future, separately authorized **owned** iOS host using an active window
scene should retain an `OwnedNavigationZoomProbe` strongly, call
`verifySourceConversion()` before mounting its navigation controller, mount
`navigationController` as its root controller, then do these operations,
waiting for each transition to complete:

1. Push `firstKey` and record `lastGeometry`. It must originate from the
   orange source, not the blue source with the same ID in another namespace.
2. While the detail is pushed, replace the orange source using
   `installSource(firstKey, frame: ..., color: .systemOrange)` with a
   distinct visible rectangle. Pop. `lastGeometry.end` must match the new
   source in container coordinates rather than the old push origin.
3. Push from `secondKey`; it should originate from the blue source.
   Remove that source while detail is shown, then pop. `fallbackCount` must
   increment; there must be no zoom to an old rectangle.
4. Instantiate a second probe and check there is no cross-controller source
   lookup. Verify the views at rest retain their prior alpha and no snapshots
   remain in the transition containers.

`verifySourceConversion()` itself asserts actual UIKit coordinate conversion,
separate namespace geometry, replacement and teardown without requiring an
active transition. It must still be run on iOS before asserting its result.

## Explicit limits

Only noninteractive push/pop in this fixture is attempted. No interactive
gestures, modals, exact system animation physics, visual parity, matched source
background/clip interpolation, or actual iOS 18 ABI are claimed. SwiftUI may not
expose destination geometry early enough in its privately managed navigation
lifecycle; the next research gate is an inert marker timing trace on a native
`NavigationStack` that does not take its delegate. Do not copy the prototype into
the production adapter before that gate, matching modern SDK signatures and
runtime fixture verification.

The Linux host tests exercise the real geometry and registry logic shared with
the UIKit animator. An arm64 object build checks that UIKit source compiles,
not its runtime behavior or rendered transition.

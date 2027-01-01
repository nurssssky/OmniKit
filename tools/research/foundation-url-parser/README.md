# Experimental URL parser differential

This research-only prototype adapts `URLParser.swift` from the Swift Foundation `swift-6.0-RELEASE` tag. The upstream file, `IDNA.c`, `URLComponentsInit.swift`, and `LICENSE.md` now live in [`Tweaks/Compatibility/Foundation/`](../../../Tweaks/Compatibility/Foundation/). The standalone differential runs outside applications. The separate initializer probe below uses the same parser in a research library.

The adaptation supplies the otherwise internal component and byte helpers, replaces the unavailable internal output buffer and UTF-8 validation helpers with public equivalents, and connects IDNA conversion to the iPad's ICU library through `IDNA.c`. The bridge has a fixed 2048-byte buffer and is an experiment, not a complete implementation. Its handling of ICU versions, Unicode, length limits, concurrency, and all URL component properties still needs investigation.

Run `./tools/research/foundation-url-parser/test-device.sh [ssh-host]` with an iPad available over SSH, the configured iOS SDK, `ldid`, and a macOS SDK supporting the newer initializer. This builds disposable standalone executables and compares synthetic strings; it does not access application data or inject into SpringBoard. The first fixture uses 2,000 deterministic inputs; the second adds 48 targeted cases. The macOS host is a comparative reference, not an iOS 18 oracle. The script reports mismatches and cleans up the temporary device executable.

On macOS 26.7.1 and iPadOS 16.7.16, both fixtures produced zero string mismatches in strict and encoding modes. This establishes only the parser's output for these inputs. Passing the parsed string to iPadOS 16 `URLComponents(string:)` yielded 37 strict and 334 encoding mismatches out of 2,000 because the old Foundation object reinterprets some URLs. Therefore this is **not an implementation of the missing initializer**, and it does not solve dyld's two-level binding to system Foundation. Do not deploy it as a compatibility fix without solving object representation, binding, property semantics, and expanded differential tests.

`./tools/research/foundation-url-parser/test-setters-device.sh [ssh-host]` tests a different construction strategy: setting the old `NSURLComponents` object's percent-encoded properties from the new parser. The Objective-C test helper catches exceptions solely so the comparison can finish; swallowing these exceptions is not a proposed production behavior. On the same devices it reported 4 strict and 13 encoding string mismatches in 2,000 inputs. Empty ports can disappear, some user/password information can be lost, and one input caused `setPercentEncodedPassword:` to throw when the direct Swift setter version was run without the test helper. The host-first setter order and avoiding a nil port did not change those counts. The script reports mismatches as observations, not a passing compatibility assertion. Property-level equivalence and app integration remain untested.

## Initializer probe

On Linux with the cached Theos Swift 5.8 toolchain, run
`./build-initializer.sh /path/to/libFdn.dylib /tmp/url-check`.
Use the original Foundation carrier with install name
`/var/jb/tmp/np/libFdn.dylib`. The output library re-exports that carrier.
The independent `check-url` client expects the new library at
`/var/jb/tmp/np/libURL.dylib` on the test device. The build performs no upload.

The probe returns nil if the legacy object changes any UTF-8 bytes when
rendered. Valid inputs can be rejected. Round trips alone cannot establish
property equality. All six client cases passed on iPadOS 16.7.16, including
spaces, malformed escapes and non-ASCII input. The Swift 5.8 build uses
module-internal IDNA helpers. Keep this experiment outside normal packages.

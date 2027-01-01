# Owner SDK import objects (compile only)

Use this host-only check to reproduce the eight independent modern client
objects from the owner SDK import survey. It accepts an **existing,
user-authorized** iOS 26.5 SDK and its Swift resource directory, plus Swift
6.4.4. It does not acquire, copy, or package an SDK. LLVM's `llvm-nm` and
`llvm-objdump` must already be installed too.

For example, on an authorized Linux build host with the SDK installed:

```sh
A="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle"
SDK="$A/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk"
RES="$A/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift"
tests/swiftui/compile-owner-sdk-imports.sh "$SDK" "$RES" \
    "$(command -v swiftc)" /path/to/new-output-directory
```

The output parent must exist, and the output directory must be new and outside
the checkout, SDK and resource directory. Optional
fifth and sixth arguments select specific LLVM nm/objdump executables if they
are not on PATH. The script records tool versions and the hashes of the
unchanged source inputs. It uses a temporary private module cache, not a
shared or pre-populated cache.

The two Symbols research fixtures (effects and transition) are compiled with
`-O`, just as their original independent object survey. Six existing SwiftUI
fixtures (TextRenderer, TextBaseline, Scroll, Gesture, KeyPress and Mesh) are
compiled individually with `-parse-as-library -Onone -whole-module-optimization`.
A generated namespace contains only `struct SwiftUIClient {}` so extension
fixtures compile independently, without changing their source. KeyPress also
includes the real AnimationClock fixture. All eight use Swift 5 language mode,
ARM64 iOS 18.0, against SDK 26.5. No provider module or library is linked.

Each object has a sorted, deduplicated undefined-import list (`.imports`),
LLVM LC_BUILD_VERSION report (`.platform`), and SHA-256 entry. ARM64
relocatable object type, iOS platform, minimum OS 18.0, SDK 26.5 and nonempty
imports must all be checked before the final `COMPILE_ONLY_PASS` marker.
A partial output directory after a failed compile is not a pass. These
artifacts establish source-owned compiler import requirements only; they do
not establish availability on the legacy OS, provider ABI correctness, a
complete OmniKit package, or device/third-party app runtime. Neither fixtures
nor objects are executed or signed.

This is separate from the iOS 18.5 Xcode SDK research/reference script
(`tools/research/symbols-abi-probe/build-sdk-clients.sh`) and from the actual
packaged-client link and authorized-device checks in `test-packaged-device.sh`.

Historical result: the owner previously compiled these eight fixtures on the
existing Linux PC xtool 1.27.0, Swift 6.4.4, SDK 26.5 installation from
OmniKit commit `b660eccba307dc88efa3f5e34f4205843658cde5`. That independently
produced eight ARM64 objects with minOS 18.0 and SDK 26.5. This new wrapper is
not itself a record of that compile. The host-only wrapper tests
(`python3 -B -m unittest discover -s tests/swiftui -p test_owner_sdk_imports.py`)
use synthetic tool outputs for CLI validation and orchestration only.
Run the wrapper with the actual authorized toolchain to obtain new
compile-only evidence.

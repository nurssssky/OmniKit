# Owner Symbols 26.5 build-only fixture

This standalone owner-authored experiment builds the production partial
Symbols value adapter and the existing `variable-color-contract.swift`
fixture against an **already installed, user-authorized** iOS 26.5 SDK with
Swift 6.4.4. It does not acquire or redistribute any SDK. The fixture
uses ordinary explicit linkage to its own unique
`@rpath/libOmniKitOwnerSymbols26.dylib`, not the system Symbols identity.
It is not a full package build, renderer or compatibility claim about an
external application.

On a host with authorized tools already installed, for example:

```sh
A="$HOME/.swiftpm/swift-sdks/darwin.artifactbundle"
SDK="$A/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.5.sdk"
RES="$A/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift"
tools/research/symbols-abi-probe/build-owner-symbols26.sh "$SDK" "$RES" \
    "$(command -v swiftc)" "$A/toolset/bin/ld64.lld" /path/to/new-output-directory
```

The output parent must exist; the output must be new and outside the
repository, SDK and resource directory. Supply an optional sixth argument for
an installed `llvm-nm` executable if it is not on PATH. The script uses a
temporary isolated module/cache directory, then removes it. Only the owner
dylib, owner executable, small metadata, linker logs and import/export
evidence remain in the output.

Both outputs must be thin ARM64 iOS binaries with minOS 16.0 and SDK 26.5,
without a code signature. The dylib is version 1.0, with only native SwiftCore
and libSystem dependencies, and no rpath. The executable additionally
links exactly that own dylib, with only `@executable_path` runpath. The
historical sorted export set (150) and direct owner binding set (18) are
checked by digest, along with object-import coverage and static presence of
the fixture's expected output literal. Changes to these pinned sets require
review against new genuine build evidence. `BUILD_ONLY_PASS` indicates
compilation, ordinary link and static verification only. The literal is not
proof that the fixture ran.

The original xtool linker reported that iOS linking was experimental/not
supported. The script preserves both link logs, and checks the actual
resulting binaries rather than treating a zero linker status as sufficient.
The build script never signs or executes either output, installs software,
uses loader overrides, or connects to a device. No SDK/module-cache content
belongs in Git. Neither the new script nor its synthetic tests claim that
ordinary packages or third-party applications run successfully.

## Historical owned build

The independent owner PC build used xtool 1.27.0, Swift 6.4.4, SDK 26.5,
and the exact production Symbols source and contract fixture from
`b660eccba307dc88efa3f5e34f4205843658cde5` (unchanged at the wrapper's
base revision). Before any separate execution step, the two owner-generated
artifacts had SHA-256:

- `libOmniKitOwnerSymbols26.dylib`:
  `084af14befbdc8df0d6cab8abd600315b894a303a8222aadc9d80c419318453a`
- `OwnerSymbolsContract.arm64.unsigned`:
  `95f37c88e1296d3f525ec0c9a2f6d1be01f21e482a1808b72721daf1a533ea41`

A separate authorized owned-device run of those verified artifacts on
iPadOS 16.7.16 completed with exit 0 and the exact marker `PASS: variable color value semantics`.
That checks the 27-value equality/configuration contract for this owned
fixture only, not a separately compiled external client, rendering, or app
compatibility. The new build wrapper is not itself that historical run;
it must be executed with the actual authorized toolchain to obtain fresh
evidence.

The synthetic checks exercise metadata rejection and command orchestration
without Swift, an SDK or a device:

```sh
python3 -B -m unittest discover -s tools/research/symbols-abi-probe -p test_owner_symbols26.py
```

This does not replace the existing host reference comparison, compile-only
modern SDK import survey, or actual package/device test scripts.

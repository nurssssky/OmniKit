# RangeSet runtime references: compile-only evidence

[Owner-native CI run 53290439618](https://github.com/nurssssky/OmniKit/actions/runs/53290439618)
at commit `70a086f6be7fa60382be6646906d738d60132f0d` completed
successfully on both official Xcode lanes (after a cancelled job was retried).
Both verified report ZIPs contain 49 relative, text-only metadata entries;
their lengths, SHA-256 digests and ZIP CRCs were checked. The job IDs
are from the successful latest attempt; the 26.5 artifact was already
published before the retry.

| Xcode (build), compiler, SDK | Successful job | Verified artifact ID / bytes / SHA-256 |
| --- | --- | --- |
| 16.4 (16F6), Swift 6.1.2, iOS 18.5 | [165045287066](https://github.com/nurssssky/OmniKit/actions/runs/53290439618/job/165045287066) | 18464022397 / 66758 / `ae0cd9aaafa56a83aef363ff4fd89d0fc6df03ce6bb489f860faaaee93f30b86` |
| 26.5 (17F42), Swift 6.3.2, iOS 26.5 | [165045287876](https://github.com/nurssssky/OmniKit/actions/runs/53290439618/job/165045287876) | 18462950965 / 67545 / `9471878d13ad2184b6a4f217d008657c06f14a3c50bd1d5923cc38bfb5a46275` |

Both reports record 15/15 PASS: eight owner clients targeting iOS 18.0
and seven owner providers/contract objects targeting iOS 16.0.
These include the five pure provider source gates (RangeSet, JSONConfiguration,
UnitCurve, Spring and KeyframeMath). The script checks relocatable ARM64
Mach-O headers; all fifteen `LC_BUILD_VERSION` records in each artifact
specify iOS and the expected minimum OS and SDK. The transient owner Symbols
module is type-checked without producing a linked image.

## Measured RangeSet references

The report `OwnerRangeSetProvider.references.tsv` classifies only these two
references using Darwin `nm -m -u`, cross-checked against the separate
`nm -uj` inventory. An unsupported or inconsistent record yields `unknown`
and fails the report gate; neither successful artifact contains unknowns.

| Exact undefined name | Xcode 16.4 / SDK 18.5 | Xcode 26.5 / SDK 26.5 |
| --- | --- | --- |
| `_swift_coroFrameAlloc` | absent | weak |
| `_swift_getTypeByMangledNameInContextInMetadataState` | absent | strong |

RangeSet has 141 undefined names and 84 defined external names with
Xcode 16.4, versus 142 and 95 with Xcode 26.5. The two measured references
are the only newer-only imports; `_$sBoWV` is the only older-only import.
An absent label means the exact name is absent from both undefined
inventories of this object, not from an operating system. Defined object
names are not linked exports.

## Interpretation and next gate

The public Swift 6.3.2 source associates the
[metadata-state lookup](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/include/swift/Runtime/RuntimeFunctions.def#L2286-L2290)
with the [abstract metadata state availability feature](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/lib/IRGen/IRGenModule.cpp#L814-L821)
and the [coroutine allocator](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/include/swift/Runtime/RuntimeFunctions.def#L2096-L2102)
with typed coroutine allocation. The [feature definitions](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/include/swift/AST/FeatureAvailability.def#L46-L84)
and [OS mapping](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/utils/availability-macros.def#L37-L48)
place them at Swift 5.2 / iOS 13.4 and Swift 6.2 / iOS 26.0 respectively.
For older targets the compiler treats the allocator as conditionally
available ([IRGen](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/lib/IRGen/IRGenModule.cpp#L887-L892));
its [weak-reference code generation](https://github.com/swiftlang/swift/blob/swift-6.3.2-RELEASE/lib/IRGen/GenFunc.cpp#L865-L899)
checks the function's address and falls back to `malloc` if absent. The
newer object's observed weak reference is consistent with that source,
not evidence that the object necessarily requires an iOS 26 runtime or an
additional allocator implementation. This is a compiler-source availability
contract, not confirmation of the iOS 16 runtime's actual exported symbols
or the generated object's executed fallback.

Prefer Xcode 16.4 as the conservative compile baseline for these owned
providers because this measurement has fewer distinct RangeSet undefined
names and avoids both newer references. Keep the 26.5 lane to catch newer
compiler/source regressions. Neither lane establishes an old SwiftUI ABI
witness, linked provider compatibility, package installation or app launch.
Native linking and runtime/device checks are separate, unverified gates.

## Reproduce the metadata-only check

Use the reviewed, installed Xcode versions at this revision and the
[owner-native workflow](../../../.github/workflows/owner-native-compile.yml).
With both Xcodes already installed, verify each selected Xcode's build
using `xcodebuild -version` as the workflow does. Then run the same
compile-only entry point into fresh report directories:

```sh
report_root=$(mktemp -d)
DEVELOPER_DIR=/Applications/Xcode_16.4.app/Contents/Developer \
  bash tools/research/owner-native-compile/compile.sh 18.5 "$report_root/18.5"
DEVELOPER_DIR=/Applications/Xcode_26.5.app/Contents/Developer \
  bash tools/research/owner-native-compile/compile.sh 26.5 "$report_root/26.5"
```

Check each `summary.tsv` for exactly fifteen PASS rows, the platform/minOS
fields, and the two rows in `OwnerRangeSetProvider.references.tsv`. Each
successful report has fifteen triples of `*.imports`, `*.defined` and
`*.platform`, plus `summary.tsv`, `compiler.version`, `sdk.version` and
the single references TSV (49 entries). The workflow retains only these
metadata files, no objects, modules or SDK contents. It does not link, sign
or execute any binary.

# Owner compile-only import name coverage

This offline research report compares already-generated **owner-authored
fixture** `.imports` files (one exact, raw `llvm-nm -uj` name per line)
against one checked-in own-provider export manifest and both actual name tables
from the same own provider dylib. It consumes lists, not binaries. It neither
compiles nor links a client, identifies which library a relocatable import
will bind to, loads a library, examines an installed app, nor accesses a device.
The production package verifier still owns package/profile/identity checks, and
`tests/swiftui/test-packaged-device.sh` owns its separate link/runtime gate.

Example from the repository root, using an already extracted, owner-built
provider and a fresh directory of owner compile-only imports:

```sh
llvm-nm --arch=arm64 -gUj "$owned_provider" > "$scratch/actual.nm"
llvm-objdump --macho --arch=arm64 --exports-trie "$owned_provider" > "$scratch/actual.trie"

python3 tools/research/owned-client-import-coverage/report.py \
    --imports-dir "$owned_imports" \
    --manifest Tweaks/Compatibility/SwiftUI/exports.txt \
    --provider-nm "$scratch/actual.nm" \
    --provider-trie "$scratch/actual.trie" \
    --related-name SwiftUI \
    --output "$scratch/coverage.json"
```

Use the **same own dylib** for both export commands; don't substitute the source
manifest for actual export evidence. The report hashes all input lists and
does not overwrite an existing output. This supports compile-only artifacts
produced independently from a package build (including the separate owner SDK
harness). Preserve the compiler/source/artifact provenance from that harness;
this comparison cannot itself establish the origin of a supplied text list.

Targeted names are the exact intersection of each fixture's raw undefined
names and the selected manifest. A targeted name is confirmed only when
present in both export tables. The command exits 1 with a report if the
manifest/nm/trie sets differ or a reviewed expectation fails. Malformed input
exits 2. A fixture with no target names is `not-targeted`, not a pass; if none
of the fixtures has targets, the overall result is `no-targets` and exits 1. A successful
coverage result is **name evidence only**, not a link, ABI or runtime pass.
Run separately for any other own provider.

Non-target names are **not** missing APIs. An optional
`--legacy-linked-references` one-name-per-line list identifies exact names
previously witnessed as linked to the legacy system library, not names
independently proven available at runtime. For example, from a historical own
provider built with the authorized legacy SDK, collect only names explicitly
qualified by the selected legacy library by LLVM (here SwiftUI):

```sh
llvm-nm --arch=arm64 -um "$legacy_owned_provider" \
    | awk '/\(undefined\) (weak )?external .* \(from SwiftUI\)$/ {print $(NF-2)}' \
    | LC_ALL=C sort -u > "$scratch/legacy-linked.txt"
```

Then add `--legacy-linked-references "$scratch/legacy-linked.txt"`. Remaining
non-target names are unknown at exact-name availability level. The optional
`--related-name SwiftUI` only groups raw spellings that mention SwiftUI
(including type signatures); it is not library attribution. Other compiler,
native and unrelated names remain non-target unknowns.

## Independent TextRendering historical expectation

`expectations-text-rendering-sdk26.5.json` freezes observed targeted names
from the independent owner-source SDK 26.5 / Swift 6.4.4 ARM64 minOS 18.0
compilation of source tree `b660eccba307dc88efa3f5e34f4205843658cde5`.
The two fixtures are the distinct checked-in `TextRendererClient.swift`
and `TextBaselinePublicClient.swift` sources. This is intentionally a separate
fixture-side evidence set, not a second provider manifest: it records 80
TextRendering names in the former and 28 plus the existing Layout adapter in
the latter (81 distinct overall). The matching historical 142 own provider
had all 1,509 manifest names in both its external-name table and export trie.
For the same historical compile profile, add:

```sh
--expectations tools/research/owned-client-import-coverage/expectations-text-rendering-sdk26.5.json
```

This checks that neither fixture nor any of its required historical names
silently disappears from the input, manifest or provider evidence, even if an
intersection would otherwise be empty. It is an opt-in historical profile
gate, not a requirement for unrelated sources, different SDKs or compiler
optimization modes; new names may be added without failing purely for being
new. Reviewed expectations for other owner fixtures can use the same schema.
No generated objects, SDK contents or device logs belong here.

Synthetic tests (Python standard library only):

```sh
python3 -m unittest discover -s tools/research/owned-client-import-coverage
```

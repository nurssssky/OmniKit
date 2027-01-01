# Direct-import compatibility inventory

`inventory.py` extracts direct Mach-O binding names from a local binary using LLVM and uses `dlopen`/`dlsym` in an explicitly specified running process to compare Foundation, UIKit, SwiftUI and libswiftCore. It separates symbols seen as strong from symbols seen only as weak imports. It does not execute or modify the input Mach-O or read network credentials. `dlopen` can load a framework and run its initializers in the selected process; use an isolated test process rather than a system service. The Frida client and endpoint must already be configured.

Example: `python inventory.py --macho /absolute/path/to/binary --pid 1234 --output /tmp/inventory.json`. These are scoped `dlsym` lookup results, not a guarantee of actual dyld binding, ABI compatibility, application behavior, or completeness across app extensions and dynamically loaded code. Weak imports are not automatically fatal. The output may include third-party symbol names; handle it as research data.

The optional `--compare-global` flag also loads SwiftUI and the libswiftFoundation/libswiftUIKit overlays into the selected process and reports unresolved names found elsewhere in its global namespace. Each overlay's load result is recorded. A global match does not prove that the original two-level reference binds to that image. JSON reports identify the local Mach-O by SHA-256 and include lookup errors; an empty input or any per-library lookup failure produces a nonzero exit. Run parser and error-path tests with the existing Vesper Python environment: `python -m unittest discover -s tools/research/compatibility-inventory -p 'test_*.py'`.

`python3 bundle_inventory.py /path/to/Example.app --output /tmp/example-bundle.json` performs a separate, offline pass across the bundle, reading its Info.plist and every regular Mach-O file it finds. It records SHA-256, main/framework/extension/other role, per-architecture platform, minimum OS, SDK and linked dylibs including weak-link attributes. It does not execute or decrypt the binary. Symlinks are skipped, dynamically loaded libraries are not inferred, and this pass does not yet compare any dependency or symbol against the device; use the direct-import tool for its narrower device lookup. Per-file failures are recorded and make the command exit nonzero, including a missing or uninspectable main executable. The report can contain private app identifiers and paths; keep it local as appropriate.

If `dyld_info` rejects an image, the bundle inventory falls back to `lipo` and `otool -l` for its load-command metadata and records the tool used. This does not imply the image is runnable. For example, the installed Sora NoFace framework required the fallback and remained protected; the resulting eight-image bundle metadata is saved in `docs/research/sora-bundle-inventory.json`.

`python check_bundle_paths.py /tmp/example-bundle.json --pid 1234 --output /tmp/paths.json` checks absolute dependencies against the shared cache and filesystem in a specific disposable process. The result reflects that process's filesystem view; it does not resolve `@rpath` or prove that a dependency can load.

`python compare_adapter_exports.py --macho /path/to/Executable --adapter /path/to/Adapter.dylib --library libswiftObservation --output /tmp/coverage.json` compares imported and exported names for arm64 by default. `--arch` selects another architecture. A matching name is not proof of binding, ABI compatibility, or behavior.


## Offline import and export name inventory

`static_import_inventory.py` is an alternative when no target process/device is
available. Supply an owner-authorized local Mach-O image; it does not fetch,
execute, decrypt, patch, or load the image. With LLVM on PATH, from the root:

```sh
python3 tools/research/compatibility-inventory/static_import_inventory.py \
  --macho /private/authorized-image --arch arm64 \
  --library SwiftUI \
  --export-list SwiftUI=Tweaks/Compatibility/SwiftUI/exports.txt \
  --output /private/new-static-inventory.json
```

Omit `--library` to select the four historical survey libraries, or repeat it
with exact LLVM library labels. The optional export list is one exact Mach-O
symbol name per line; it may describe a declared manifest or, if generated with
`llvm-nm --arch=arm64 -gUj /private/owned-provider.dylib`, a measured provider
export list. Its SHA-256 is recorded. No adapter list is treated as a complete
system framework inventory. A strong binding always wins over a weak duplicate
for the same library-qualified name; distinct providers are kept separate.
The report uses the same lookup-name spelling as the existing surveys. Exact
raw Mach-O names are used to compare against the supplied export list.

To cross-check historical unresolved classifications, add
`--recorded-survey /private/previous-inventory.json` only for an existing
`inventory.py` report of the **identical input SHA-256**. The static tool rejects
mismatched image identity, architecture (legacy reports are arm64), distinct
name totals, duplicate names, or inconsistent strong/weak membership, and
refuses incomplete library lookup evidence. It does not create unresolved
system counts from an unmatched or absent adapter name. The recorded evidence is
kept separate from current name comparisons and is not a new runtime check.

The static CLI also cross-checks unmarked legacy lazy-bind rows against the
provider-qualified undefined symbol table (`llvm-nm -m`): LLVM's lazy table
can omit the weak-import flag that is present in the regular bind/nlist output.
An explicit non-weak regular binding still wins; a lazy row that cannot be
classified for that exact provider and symbol makes the report fail rather than
guess. Chained import records carry explicit weak bits and need no nlist
fallback. The older parser's default behavior and saved surveys are unchanged;
historical strong/weak totals need a fresh scan to verify whether this lazy-row
formatting affected them.

The historical Sora report in `docs/research/sora-runtime-compatibility.md`
contains aggregate scoped lookup counts (including UIKit names observed in
other loaded images), not the per-name unresolved survey needed for this
cross-check. Aggregate counts alone cannot reconstruct its symbol-name
coverage or prove native binding. Keep authorized future input/report files
private: the output includes symbol names and an input hash. The output path
must be new to avoid overwriting existing evidence; Unix report files are
created with owner-only permissions.

The current evidence ledger is `docs/research/adapter-catalog.json`. It records the target app build and per-adapter evidence stage, including explicit false values for unverified ABI, normal launch, and package inclusion. It is intentionally not read by runtime code and does not activate the experimental adapters.

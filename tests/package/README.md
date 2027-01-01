# Offline package gates

`test-compatibility-gate.sh` is the existing three-package payload/settings
boundary (normal, experimental early-launch, libraries-only). Keep using it
when those three package artifacts are available. It does not install or run
them. Opt-in companions, including TextSelection, must be absent in that gate's
flag-free profiles.

## Owned provider load-command gate

`verify_providers.py` complements the payload gate. It accepts a previously built
OmniKit `.deb` and an **explicit** build profile; it does not build, install,
execute or contact any device. Only known regular mode-0755 provider files at
`var/jb/Library/OmniKit/` are copied to a temporary directory. Unknown/misplaced,
duplicate, linked, non-directory ancestor, early-launch or unexpectedly present
optional provider payloads fail. It does not use a general archive extract or
read third-party application binaries. The package digest must stay unchanged
throughout verification. `--output` requires a fresh, nonexistent report path:
it never replaces an existing report, package or symlink (including dangling
links). Use a new path for each run, or omit `--output` for a summary only.

Use the existing pinned LLVM toolchain (`llvm-nm` with Mach-O dyld export
support, `llvm-objdump`, `dpkg-deb`) and Python 3.11+. Examples:

```sh
python3 tests/package/verify_providers.py normal.deb --profile normal
python3 tests/package/verify_providers.py libraries.deb --profile libraries --uikit \
  --output /tmp/omnikit-owned-baseline.json
python3 tests/package/verify_providers.py optional.deb --profile libraries --uikit \
  --core-extras --text-selection --compare-common /tmp/omnikit-owned-baseline.json \
  --output /tmp/omnikit-owned-optional.json
python3 -m unittest discover -s tests/package -v
```

Profiles: `normal` has no compatibility provider libraries; `libraries` is the
separate explicit-client rootless build; `embedded` declares the existing
explicit `@rpath` install-name variant. Flags `--uikit`, `--core-extras`,
`--text-selection`, `--static-arrays`, `--concurrency`, `--foundation` correspond
to the Makefile opt-ins. Text selection requires core extras. `normal` cannot
have opt-ins. Early-launch is intentionally not accepted by this verifier; the
existing payload gate is separate. `--sdk` defaults to the pinned link SDK
16.5. Current recorded minOS and rpath policy derives from the provider build
scripts; if intentionally changing toolchain/packaging, review and update this
policy with new actual build evidence rather than weakening a failed check.

For each actual thin arm64, two-level iOS dylib, the binary load-command parser
checks bounds and extracts install name/version, exact minOS/SDK, runpath list,
load/weak/re-export/upward/lazy dependency names and compatibility/current
versions. Exactly one platform version command is allowed: either an iOS-device
`LC_BUILD_VERSION` or legacy `LC_VERSION_MIN_IPHONEOS`. Legacy macOS, tvOS or
watchOS commands fail, including conflicting or duplicate declarations. Package-owned edges must resolve by exact install ID and match the
intended graph, including SwiftUI → Resources/Symbols/Observation, UIKit →
Resources and opt-in TextSelection → Core extras. Darwin shims must re-export
native libswiftDarwin with no local exports. Unknown `@rpath` dependencies,
non-system external paths, duplicate/ambiguous IDs and unexpected internal
edges fail. Noncanonical load paths with dot segments or empty path components
are rejected rather than being treated as external aliases of package IDs.
This records legitimate system dylib/framework references; it does not assert
those OS symbols/providers are available on a target device. The
recorded `LC_RPATH` list alone is not proof that an explicit client resolves an
`@rpath` edge: manual provider builds intentionally have none and the owning
client supplies its runpath.

The two LLVM readers, `llvm-nm --dyldinfo-only -gjU` and
`llvm-objdump --macho --exports-trie`, must agree exactly on export names. All
provider manifest files declared by the project are compared as exact sets,
not counts. Symbols, Observation and Synchronization have no separate checked-in
export allowlist: for those, this verifies the two actual name inventories
agree and reports the actual count and sorted-name digest, not a fictional
manifest check. New export trie record formats (e.g. unexpected flagged records)
fail closed until their parser support is explicitly reviewed; do not silently
skip them. The Darwin re-export-only providers have zero local names. JSON has
only package-owned metadata, approved system install/dependency paths, counts
and hashes, not third-party app imports or local filesystem paths.

`--compare-common` accepts a previous JSON report from this verifier for the same
or subset profile. Duplicate JSON object members are rejected, including nested
provider fields. The prior report must be trusted local evidence; parsing does
not authenticate its origin or bind a separately supplied report to a package.
The comparison requires every baseline provider remain, and compares exact
install IDs/versions, platform/minOS/SDK/header flags, ordered load-command
kinds/names/versions, ordered rpaths, and export-name digests/count/manifest
status. Rebuilt file SHA/size and trie byte size are excluded from equality
because valid code/address changes can change them. Intentional ABI/load graph
changes require review, not a dropped comparison. These gates check static
package facts only; they do not prove ABI layout, runtime binding, native
behavior, compatibility with other apps, or successful launch.

### Release version identity check (opt-in)

Metadata compatibility alone is not release version safety: two independently
built profiles share OmniKit's package identifier. Use the same verifier's
`--release-check` with a prior generated `--compare-common` JSON report for
release candidates. Debian's own `dpkg --validate-version` and
`dpkg --compare-versions` determine version identity (equivalent text such as
an explicit zero epoch still collides). The same profile must strictly increase
its version; separate explicit profiles must use Debian-distinct versions
regardless of their relative ordering. A reused version with different
package SHA-256 is rejected; reports claiming one digest for different versions
are also inconsistent. This does not change ordinary `--compare-common`,
which still supports comparing metadata of same-version independent rebuilds.
For example:

```sh
python3 tests/package/verify_providers.py next-default.deb --profile libraries --uikit \
  --compare-common /tmp/omnikit-owned-baseline.json --release-check \
  --output /tmp/omnikit-owned-next-release.json
```

This is a release-candidate identity check only, not a local device installed
version check or an instruction to install either profile.

## Source-owned Settings payload check

`verify_settings_payload.py` is a separate offline check for the ordinary
Settings bundle, not a package-wide verifier and not a provider gate. For a
previously built normal, libraries-only or embedded rootless release, run:

```sh
python3 tests/package/verify_settings_payload.py package.deb
```

Only three exact source-owned paths are read into bounded memory: `OmniKitPrefs`
(mode 0755), its `Info.plist`, and its PreferenceLoader entry plist (both 0644).
Missing, duplicate, linked, unsafe-ancestor, nonregular or incorrect-mode
payloads fail. With the existing static Mach-O parser, require a thin arm64,
two-level iOS dylib, OS 15.0, link SDK 16.5 (override with `--sdk` only for an
intentional toolchain change), and the actual rootless bundle install ID.
Compare the bundle executable, identifier, package type and principal class,
and the loader bundle, detail, cell and controller flag to repository source;
check that those executable/bundle/controller references agree. `--json`
prints only source-owned static metadata, sizes and digests to stdout. This
check never extracts unknown members, loads code, installs a package or
contacts a device. It does not prove that Settings opens, that the controller
class is registered at runtime or that all other payloads are complete. Keep the
provider and three-profile payload gates separate.

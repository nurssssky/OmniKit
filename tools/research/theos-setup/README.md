# Theos setup (Linux)

Idempotent setup script matching the pinned revisions and checksum in
[`.github/workflows/symbols.yml`](../../../.github/workflows/symbols.yml):

- Theos `8167f59de02fd32cf45b16bfcb1330dfa5c9974c`
- `iPhoneOS16.5.sdk` from `theos/sdks` `0222fd5413cf4b9af096f37b4621afa2688572f7`
- `swift-5.8-ubuntu20.04.tar.xz` (SHA-256 verified) with `swift`/`swiftc`
  symlinks to `swift-driver`

Default destination is `$HOME/.cache/omnikit-theos`, which matches the paths
used by `tools/research/ordinal-patch-probe/`.

## Usage

```sh
bash tools/research/theos-setup/setup-theos.sh --check   # inspect only
bash tools/research/theos-setup/setup-theos.sh           # install missing parts
bash tools/research/theos-setup/setup-theos.sh --dir /path/to/theos
bash tools/research/theos-setup/setup-theos.sh --sdk-from /path/to/iPhoneOS16.5.sdk
```

The script does not invoke `sudo` or a distro package manager; it reports any
missing host tools (`git`, `curl`, `tar`, `xz`, `sha256sum`, `make`,
`fakeroot`, `dpkg-deb`, `perl`, `python3`) and checks optional locations for
`ldid` and `ld64.lld`. When `swift-driver` cannot find `libncurses.so.6` and
`/usr/lib/libncursesw.so.6` exists (for example on Arch Linux), it adds a
local symlink under `$THEOS_DIR/compat/` and prints the `LD_LIBRARY_PATH`
export. Existing Theos installations at a different commit are warned about
and left untouched.

## Linux host regressions only (no iOS SDK)

For the pure Linux host tests, use the separate **opt-in** companion instead
of `setup-theos.sh`. It does not clone Theos, extract the iPhone compiler,
copy/download an SDK or vendor Apple headers/libraries, use device/SSH keys,
or install distro packages. The full-build recipe above is unchanged. The
host companion targets Debian 13 amd64 and Python 3.12+ (safe tar extraction).
It creates only an explicitly chosen private, absolute `.omnikit-toolchain-cache`
outside the project checkout, and refuses symlinked paths or an existing
full/iOS toolchain directory.

The companion is offline by default. Put previously obtained, authorized
pinned archives in the cache's `recovery-v3/` directory, or use `--archives`
to reference a separate existing absolute read-only archive directory. It
accepts the exact `swift-5.8-ubuntu20.04.tar.xz` and the ten pinned official
Debian amd64 `.deb` files (either raw files or the previously saved
`OmniKit-Debian-tools-cache.zip` and `OmniKit-Debian-gold-cache.zip` containing
those files). Both ZIP and individual package digests are checked. Do not
supply an SDK or a different compiler archive. Archives remain available for
subsequent pin verification; no duplicate download occurs if valid bytes
already exist. If an archive must be fetched and network access is approved,
explicitly use `--download` to fetch **missing** exact public releases from
the fixed upstream GitHub and Debian archive URLs only. A missing, changed,
or denied archive stops the setup without substitution or fallback.

```sh
CACHE=/absolute/existing/parent/.omnikit-toolchain-cache
# Offline: uses the pinned local archives. --archives is optional when
# they are already in "$CACHE/recovery-v3".
python3 tools/research/theos-setup/setup_host_toolchain.py --dir "$CACHE" \
  --archives /absolute/path/to/verified-public-archives

# Explicit opt-in to download missing pinned public archives instead:
# python3 tools/research/theos-setup/setup_host_toolchain.py --dir "$CACHE" --download

source "$CACHE/activate-host-only.sh"
bash tests/swiftui/test-scroll-phase-idle-host.sh

# Offline check: verifies archive identity, installed host bytes/links,
# pinned Debian package bytes, tool versions, and a real compile/link/run.
# Retain --archives here if the Swift archive was supplied externally.
python3 tools/research/theos-setup/setup_host_toolchain.py --check --dir "$CACHE" \
  --archives /absolute/path/to/verified-public-archives
```

The compiler archive is size/SHA256 verified and safely inspected. Only
`linux/host` members are extracted; setup refuses SDK-style archive records
and cross-host links. The `--check` invocation uses temporary files under the
private cache to compare extracted Debian package bytes and compile a tiny
Linux executable. Valid existing host and Debian tool trees are checked
rather than overwritten. A mismatch fails closed; choose a fresh cache or
recover the exact pinned bytes instead of adopting unverified binaries.
`--check` never downloads, installs, or creates/rewrites activation files.

The activation sets `THEOS` only as a directory convention for host fixtures,
plus `SWIFTC`, `OMNIKIT_HOST_SWIFTC`, `PATH` and `TMPDIR` so scripts that
normally default to the iPhone frontend use the actual pinned Linux driver.
`OMNIKIT_HOST_TOOLCHAIN_PASS host_only=true sdk=not-restored` is **Linux host
behavior evidence only**, not a Mach-O package build, modern SDK/ABI link,
or native iOS/device runtime pass. An authorized SDK and separate full toolchain
are still required for those gates. To run the synthetic setup guard tests:

```sh
python3 -m unittest discover -s tools/research/theos-setup -p 'test_setup_host_toolchain.py'
```

### Run the offline SwiftUI and Foundation regressions

With a trusted native Linux Swift compiler and GNU `ld.bfd` already installed,
run the reviewed host suites without setting up an SDK, a device or Theos:

```sh
python3 tools/research/theos-setup/run_linux_host_suite.py --list
python3 tools/research/theos-setup/run_linux_host_suite.py --swiftc /path/to/linux/bin/swiftc
# Run only named suites (option repeatable):
python3 tools/research/theos-setup/run_linux_host_suite.py --swiftc /path/to/linux/bin/swiftc \
  --only foundation/anchored-date --only swiftui/text-line-equality
```

The runner checks the driver's default target, then compiles, links and runs a
native ELF Foundation probe. Its explicit allowlist covers 6 Foundation, 1 SwiftCore and 32
SwiftUI shell suites. It does not discover scripts by filename: UIKit's host
link tests require an iOS SDK and are intentionally excluded. New suites need
review before addition. Legacy scripts receive a private temporary `THEOS`
directory containing only a forwarding Linux host compiler; no target or SDK
is fabricated and no network or device command is used. Each test uses its own
temporary build products. The first failing suite records its name, exit code
and the number not run; a nonzero exit never denotes a completed pass. Passing
proves host behavior only, not iOS rendering, ABI, package build or app launch.

To verify the launcher guards and real-compiler failure propagation:

```sh
OMNIKIT_TEST_LINUX_SWIFTC=/path/to/linux/bin/swiftc \
  python3 -m unittest discover -s tools/research/theos-setup -p 'test_run_linux_host_suite.py'
```

### Alternative: official upstream Swift 5.8 for Linux host tests

When only the host compiler is missing, the official Swift.org Linux release
can be used independently of the community-repacked compiler above. This
alternative was tested on Debian 13 amd64 with the Ubuntu 22.04 Swift 5.8
release and the already verified Debian host linker helper (`ld.gold` in
the cache's `bin/`). It needs about 2.3 GB of archive and extracted data,
and neither restores an iOS SDK nor builds a `.deb`.

The exact archive is `swift-5.8-RELEASE-ubuntu22.04.tar.gz`, 544139004 bytes,
SHA-256 `352575d5f14d59978d27449b61ca4d6e5f638b83258fac0d66cd7d99034e2760`
(measured from the verified release). The [official release listing](https://www.swift.org/install/linux/ubuntu/22_04/)
and [Swift signing keys](https://www.swift.org/keys/active/) identify the
Swift 5.x signing fingerprint `A62AE125BBBFBB96A6E042EC925CC1CCED3D1561`.
The detached signature was made on 2023-03-30, before the key's expiration
on 2025-03-19. GnuPG reported a good historical signature and `VALIDSIG`, with
an expired-key warning; this is not a currently unexpired signing key.
Check both the pinned digest and signature. Stop on any verification failure;
do not disable signature checks or change the system clock.

For a fresh, private absolute directory outside the checkout (`HOST`), with
network access authorized, Bash and Python 3.12+:

```bash
set -euo pipefail
HOST=/absolute/existing/parent/swift-host-upstream-58
mkdir -m 700 "$HOST"
(
    cd "$HOST"
    mkdir -m 700 gpg
    archive=swift-5.8-RELEASE-ubuntu22.04.tar.gz
    url=https://download.swift.org/swift-5.8-release/ubuntu2204/swift-5.8-RELEASE
    curl -q --proto '=https' --proto-redir '=https' -fLsS --max-time 420 -o "$archive" "$url/$archive"
    curl -q --proto '=https' --proto-redir '=https' -fLsS --max-time 30 -o "$archive.sig" "$url/$archive.sig"
    curl -q --proto '=https' --proto-redir '=https' -fLsS --max-time 30 -o release.asc https://www.swift.org/keys/release-key-swift-5.x.asc
    test "$(wc -c < "$archive")" -eq 544139004
    echo "352575d5f14d59978d27449b61ca4d6e5f638b83258fac0d66cd7d99034e2760  $archive" | sha256sum -c -
    fingerprint=A62AE125BBBFBB96A6E042EC925CC1CCED3D1561
    test "$(gpg --no-options --homedir "$PWD/gpg" --batch --with-colons --show-keys release.asc | awk -F: '$1=="fpr" {print $10}')" = "$fingerprint"
    gpg --no-options --homedir "$PWD/gpg" --batch --dearmor --output "$PWD/swift58.gpg" release.asc
    gpg --no-options --homedir "$PWD/gpg" --batch --no-auto-key-retrieve --no-default-keyring \
        --keyring "$PWD/swift58.gpg" --status-fd 1 --verify "$archive.sig" "$archive" >signature-status.txt
    grep -F "[GNUPG:] VALIDSIG $fingerprint 2023-03-30 " signature-status.txt
    python3 - <<'PY'
from pathlib import Path, PurePosixPath
import tarfile

top = "swift-5.8-RELEASE-ubuntu22.04"
destination = Path("toolchain").resolve()
destination.mkdir(mode=0o700, exist_ok=False)
with tarfile.open(top + ".tar.gz", "r|gz") as archive:
    def host_members():
        for member in archive:
            path = PurePosixPath(member.name)
            assert path.parts and path.parts[0] == top and not path.is_absolute()
            assert ".." not in path.parts
            assert member.isfile() or member.isdir() or member.issym() or member.islnk()
            assert not any(part.endswith(".sdk") for part in path.parts)
            assert path.name not in {"SDKSettings.plist", "SDKSettings.json"}
            yield member
    archive.extractall(destination, members=host_members(), filter="data")
PY
)
```

Reuse the exact verified archive and extracted compiler while present; do
not substitute an unrelated download. With the verified host-tool cache
already available (no system package installation), run from the project root:

```bash
CACHE=/absolute/existing/parent/.omnikit-toolchain-cache
export PATH="$CACHE/bin:/usr/bin:$PATH"
export TMPDIR="$CACHE/tmp"
export SWIFTC="$HOST/toolchain/swift-5.8-RELEASE-ubuntu22.04/usr/bin/swiftc"
export OMNIKIT_HOST_SWIFTC="$SWIFTC"
export THEOS="$HOST/toolchain"  # host fixture directory convention only
export PATH="$(dirname "$SWIFTC"):$PATH"
"$SWIFTC" --version
printf 'print("OMNIKIT_OFFICIAL_SWIFT58_HOST_SMOKE_PASS")\n' > "$HOST/smoke.swift"
"$SWIFTC" -module-cache-path "$HOST/smoke-cache" "$HOST/smoke.swift" -o "$HOST/smoke"
"$HOST/smoke"
bash tests/swiftui/test-animation-math-host.sh
```

Actual Linux smoke output was Swift 5.8, `x86_64-unknown-linux-gnu`, and
`OMNIKIT_OFFICIAL_SWIFT58_HOST_SMOKE_PASS`. The animation suite passed all
six checks, including `KEYFRAME_PLAYBACK_LIFECYCLE_PASS` with
`cancel_reentry=play,stop`. To reproduce the red cancellation test using
the previous, unmodified player with the new regression fixture, without
changing the checkout:

```bash
S=Tweaks/Compatibility/SwiftUI
T=tests/swiftui
W=$(mktemp -d "$HOST/reentry.XXXXXX")
git show "fe64ad8fb5428e1b8f59e278b1fde235d61efa10:$S/KeyframePlayback.swift" > "$W/KeyframePlayback.swift"
for pair in SwiftUI:AnimationMathHostStandins Combine:KeyframePlaybackHostCombineStandins; do
    name=${pair%:*}
    "$SWIFTC" -module-cache-path "$W/cache" -module-name "$name" -parse-as-library \
        -emit-module -emit-library -emit-module-path "$W/$name.swiftmodule" \
        "$T/${pair#*:}.swift" -o "$W/lib$name.so"
done
"$SWIFTC" -module-cache-path "$W/cache" -I "$W" -L "$W" -lSwiftUI -lCombine \
    -Xlinker -rpath -Xlinker "$W" -Onone -g "$S/Keyframes.swift" "$S/KeyframeBuilders.swift" \
    "$S/Spring.swift" "$S/UnitCurve.swift" "$S/KeyframeTimeline.swift" \
    "$W/KeyframePlayback.swift" "$T/KeyframePlaybackLifecycleTest.swift" -o "$W/player"
if (ulimit -c 0; "$W/player"); then
    echo "Expected baseline cancellation regression to fail" >&2
    exit 1
else
    test "$?" -eq 132  # observed Linux precondition trap (SIGILL)
fi
```

The baseline failed the nested-play precondition; the current-source suite
above passed. A separate injected-clock probe
compiled the actual KeyframePlayback and timeline sources with the existing
SwiftUI/Combine host stand-ins: the old cancellation-reentry path scheduled
three timers, rendered `20 → 105 → 25`, cancelled `[0, 2]`, and exited 1;
the corrected path scheduled two timers, rendered `100 → 105 → 105`,
cancelled `[0, 1]`, and exited 0. This is native Linux host behavior,
not an iOS ABI, app-launch, or package verification result.

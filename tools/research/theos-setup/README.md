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

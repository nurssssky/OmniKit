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

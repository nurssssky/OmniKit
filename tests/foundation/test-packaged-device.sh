#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Supply the experimental package}
tablet=${2:-root@192.168.0.190}
ssh_opts=(-o BatchMode=yes -o ConnectTimeout=6)
[[ -f "$HOME/.ssh/ipad" ]] && ssh_opts+=(-i "$HOME/.ssh/ipad")
work=$(mktemp -d)
remote=
cleanup() {
    if [[ $remote =~ ^/var/jb/tmp/omnikit-foundation\.[a-zA-Z0-9]{6}$ ]]; then
        ssh "${ssh_opts[@]}" "$tablet" "rm -r '$remote'" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT

dpkg-deb -x "$package" "$work/package"
cp "$work/package/var/jb/Library/OmniKit/"libOmniKit{Foundation,SwiftMetadata}.dylib "$work/"
compile_client 18.0 -Onone "$here/FoundationClient.swift" -o "$work/FoundationClient.o"
legacy_sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
    -L"$legacy_sdk/usr/lib/swift" -ignore_auto_link \
    "$work/FoundationClient.o" "$work/libOmniKitFoundation.dylib" "$work/libOmniKitSwiftMetadata.dylib" \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -framework Foundation -lswiftFoundation -lswiftCore -lswiftDarwin -lswiftObjectiveC \
    -lswiftDispatch -lswiftCoreFoundation -lSystem -lobjc -rpath @executable_path \
    -o "$work/FoundationClient"
awk '/\(undefined\) external .* \(from libOmniKitFoundation\)/ {print $3}' <<< "$(llvm-nm -um "$work/FoundationClient")" \
    | sort -u > "$work/bindings"
for sym in \
    '_$s10Foundation24FloatingPointFormatStyleV8CurrencyV8notationyAEyx_GAA06NumberdE13ConfigurationO8NotationVF' \
    '_$s10Foundation4DateV11FormatStyleV010attributedD0AE10AttributedVvg' \
    '_$s10Foundation4DateV27AnchoredRelativeFormatStyleV6formatySSACF' \
    '_$s10Foundation4DateV27AnchoredRelativeFormatStyleV13discreteInput5afterACSgAC_tF' \
    '_$s10Foundation4DateV27AnchoredRelativeFormatStyleV13discreteInput6beforeACSgAC_tF' \
    '_$s10Foundation4DateV27AnchoredRelativeFormatStyleVAA08DiscreteeF0AAMc'; do
    grep -Fxq "$sym" "$work/bindings" || { echo "Missing binding: $sym" >&2; exit 1; }
done
"$OMNIKIT_LDID" -S "$work/FoundationClient"

[[ $(ssh "${ssh_opts[@]}" "$tablet" 'uname -m') == iPad6,4 ]]
remote=$(ssh "${ssh_opts[@]}" "$tablet" 'mktemp -d /var/jb/tmp/omnikit-foundation.XXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-foundation\.[a-zA-Z0-9]{6}$ ]]
scp -q "${ssh_opts[@]}" "$work/FoundationClient" "$work/"libOmniKit{Foundation,SwiftMetadata}.dylib "$tablet:$remote/"
output=$(ssh "${ssh_opts[@]}" "$tablet" "sh -s '$remote'" <<'DEVICE'
set -eu
cd "$1"
uname -m
run="timeout 15 ./FoundationClient && echo FOUNDATION_COMPLETE"
if [ "$(id -u)" = 0 ]; then
    chmod 755 "$1"
    exec /var/jb/usr/bin/su mobile -c "cd '$1' && $run"
fi
exec sh -c "$run"
DEVICE
)
printf '%s\n' "$output"
grep -Fxq 'CHARACTERS_PASS graphemes=6 scalars=10 limited=nil' <<< "$output"
grep -Fxq 'ENCODING_PASS utf8 ascii lossy empty nul' <<< "$output"
grep -Fxq 'URL_PASS componentEncoding semicolon strict URL longHost jsonConfig=42' <<< "$output"
grep -q '^FORMAT_STYLES_PASS currency=ok attributed=ok anchored=.* discrete=ok$' <<< "$output"
[[ $(tail -n1 <<< "$output") == FOUNDATION_COMPLETE ]]

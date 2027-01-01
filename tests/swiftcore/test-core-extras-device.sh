#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Supply the package built with OMNIKIT_EXPERIMENTAL_CORE_EXTRAS=1}
tablet=${2:-root@192.168.0.190}
ssh_opts=(-o BatchMode=yes -o ConnectTimeout=6)
[[ -f "$HOME/.ssh/ipad" ]] && ssh_opts+=(-i "$HOME/.ssh/ipad")
work=$(mktemp -d)
remote=
cleanup() {
    if [[ $remote =~ ^/var/jb/tmp/omnikit-core\.[a-zA-Z0-9]{6}$ ]]; then
        ssh "${ssh_opts[@]}" "$tablet" "rm -r '$remote'" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT

dpkg-deb -x "$package" "$work/package"
cp "$work/package/var/jb/Library/OmniKit/"libOmniKit{SwiftCore,StaticArrays,SwiftMetadata}.dylib "$work/"
compile_client 18.0 -O "$here/CoreExtrasClient.swift" -o "$work/CoreExtrasClient.o"
legacy_sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
    -L"$legacy_sdk/usr/lib/swift" -ignore_auto_link \
    "$work/CoreExtrasClient.o" "$work/libOmniKitSwiftCore.dylib" "$work/libOmniKitStaticArrays.dylib" "$work/libOmniKitSwiftMetadata.dylib" \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -framework Foundation -lswiftFoundation -lswiftCore -lswiftDarwin -lswiftObjectiveC \
    -lswiftDispatch -lswiftCoreFoundation -lSystem -lobjc -rpath @executable_path \
    -o "$work/CoreExtrasClient"
llvm-nm -um "$work/CoreExtrasClient" | grep libOmniKitSwiftCore || true
"$OMNIKIT_LDID" -S "$work/CoreExtrasClient"

[[ $(ssh "${ssh_opts[@]}" "$tablet" 'uname -m') == iPad6,4 ]]
remote=$(ssh "${ssh_opts[@]}" "$tablet" 'mktemp -d /var/jb/tmp/omnikit-core.XXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-core\.[a-zA-Z0-9]{6}$ ]]
scp -q "${ssh_opts[@]}" "$work/CoreExtrasClient" "$work/"libOmniKit{SwiftCore,StaticArrays,SwiftMetadata}.dylib "$tablet:$remote/"
output=$(ssh "${ssh_opts[@]}" "$tablet" "sh -s '$remote'" <<'DEVICE'
set -eu
cd "$1"
uname -m
run="timeout 15 ./CoreExtrasClient && echo CORE_EXTRAS_COMPLETE"
if [ "$(id -u)" = 0 ]; then
    chmod 755 "$1"
    exec /var/jb/usr/bin/su mobile -c "cd '$1' && $run"
fi
exec sh -c "$run"
DEVICE
)
printf '%s\n' "$output"
grep -Fxq 'STRING_VALIDATE_PASS utf8=ok invalid=nil utf16=ok surrogate=nil' <<< "$output"
grep -Fxq 'NEVER_CODABLE_PASS nil_roundtrip=ok direct_decode_throws=true' <<< "$output"
grep -Fxq 'ARRAY_ANYOBJECT_PASS array=20 cow=6 contiguous=20' <<< "$output"
grep -Fxq 'RANGESET_PASS merged=1..<15 subset=true sub=1..<4,12..<15' <<< "$output"
[[ $(tail -n1 <<< "$output") == CORE_EXTRAS_COMPLETE ]]

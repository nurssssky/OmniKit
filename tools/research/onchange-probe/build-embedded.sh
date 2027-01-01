#!/usr/bin/env bash
# Build the owned native SwiftUI client with explicitly linked OmniKit providers.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
source "$root/Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Usage: build-embedded.sh package.deb new-output-directory}
out=${2:?Supply a new output directory}
[[ ! -e "$out" ]] || { echo "Output exists: $out" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dpkg-deb -x "$package" "$work/package"
libdir="$work/package/var/jb/Library/OmniKit"
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
sdk_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["Version"])' "$modern_sdk/SDKSettings.json")

# Narrow link-time declarations keep the three Darwin re-exports distinct.
# Otherwise the first of them can supply all six Darwin references.
python3 "$here/../binding-gate/build_claude_client.py" --embedded "$work/imports"
"$THEOS/toolchain/linux/iphone/bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" \
    -Wall -Wextra -Werror -DCHECK_STORAGE -DEMBEDDED_CHECK -c "$work/imports/client.c" -o "$work/check.o"
printf '%s\n' 'int omniCheckImports(void);' > "$work/check.h"
compile_client 18.0 -Onone -whole-module-optimization -D OD_COMPAT -D OD_EMBEDDED \
    -import-objc-header "$work/check.h" "$here/Reference.swift" \
    "$root/tests/concurrency/"{StreamClient,GroupClient}.swift -o "$work/App.o"
app="$work/result/OmniChangeCompat.app"
mkdir -p "$app/Frameworks"
cp "$libdir"/libOmniKit{Symbols,Resources,SwiftUI,Concurrency,SwiftMetadata,StaticArrays}.dylib \
    "$libdir"/libswift{Observation,Synchronization,_errno,_signal,_stdio}.dylib "$app/Frameworks/"
cp -R "$libdir/Licenses" "$app/"
executable="$app/OmniChangeCompat"
ld64.lld -arch arm64 -platform_version ios 16.0 "$sdk_version" -syslibroot "$modern_sdk" \
    -L"$modern_sdk/usr/lib/swift" -ignore_auto_link "$work/App.o" "$work/check.o" \
    "$work/imports/"*.tbd "$app/Frameworks/"libOmniKit{Resources,Concurrency,StaticArrays,SwiftMetadata,SwiftUI}.dylib -rpath @executable_path/Frameworks \
    -framework SwiftUI -framework Combine -framework Foundation -framework QuartzCore -framework UIKit \
    -lswiftCore -lswiftFoundation -lswift_Concurrency -lswiftOSLog -lswiftObjectiveC \
    -lswiftUIKit -lswiftQuartzCore -lswiftDarwin -lswiftDispatch -lswiftCoreFoundation -lswiftos -lSystem -lobjc \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" -o "$executable"
sed -e 's/ChangeProbe/OmniChangeCompat/g' -e 's/changeprobe.fallback/changeprobe.overloads/' \
    -e "s|</dict></plist>|<key>DTSDKName</key><string>iphoneos$sdk_version</string></dict></plist>|" \
    "$here/Info.plist" > "$app/Info.plist"
"$OMNIKIT_LDID" -S "$executable"
llvm-nm -um "$executable" > "$work/result/bindings.txt"
llvm-objdump --macho --dylibs-used "$executable" > "$work/result/dependencies.txt"

for lib in "$app/Frameworks/"*.dylib; do
    name="@rpath/${lib##*/}"
    id=$(llvm-objdump --macho --arch=arm64 --dylib-id "$lib" | sed -n '2p')
    [[ "$id" == "$name" ]] || { echo "Expected $name, got $id" >&2; exit 1; }
    awk -v name="$name" '$1 == name { found=1 } END { exit !found }' "$work/result/dependencies.txt"
done
llvm-objdump --macho --arch=arm64 --dylibs-used "$app/Frameworks/libOmniKitSwiftUI.dylib" > "$work/ui-deps"
grep -Fq '@rpath/libOmniKitSymbols.dylib ' "$work/ui-deps"
grep -Fq '@rpath/libOmniKitResources.dylib ' "$work/ui-deps"
bindings="$work/result/bindings.txt"
# Check every packaged export, then just the references emitted by this
# client. A provider can implement additional APIs used by other clients.
llvm-nm -uj "$work/App.o" | sort -u > "$work/client"
for module in SwiftUI Concurrency; do
    manifest="$root/Tweaks/Compatibility/$module/exports.txt"
    llvm-nm -gjU "$app/Frameworks/libOmniKit$module.dylib" | sort > "$work/exports"
    diff -u "$manifest" "$work/exports"
    comm -12 "$work/client" "$manifest" > "$work/expected"
    awk -v library="libOmniKit$module)" '$1 == "(undefined)" && $2 == "external" && $NF == library {print $3}' \
        "$bindings" | sort -u > "$work/$module"
    diff -u "$work/expected" "$work/$module"
done
[[ $(grep -c '4ViewPAAE8onChange2of7initial_.*lF$' "$work/SwiftUI") == 2 ]]
grep -Fq 'ScS10makeStream' "$work/Concurrency"
grep -Fq '13withTaskGroup2of9returning9isolation' "$work/Concurrency"
grep -Fq '_swift_getOpaqueTypeConformance2 (from libOmniKitSwiftMetadata)' "$bindings"
grep -Fq '_$ss20__StaticArrayStorageCN (from libOmniKitStaticArrays)' "$bindings"
python3 "$here/../binding-gate/build_claude_client.py" --verify-embedded "$bindings"

mkdir "$out"
cp -R "$work/result/." "$out/"
echo 'PASS: app-local providers for the 39 required imports, static storage and the SwiftUI client'

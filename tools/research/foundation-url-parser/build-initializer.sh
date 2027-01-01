#!/usr/bin/env bash
# Build the research library and an independent client against an existing carrier.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
theos=${THEOS:-$HOME/.cache/omnikit-theos}
sdk=${SDK:-$theos/sdks/iPhoneOS16.5.sdk}
bin=$theos/toolchain/linux/iphone/bin
ld=${LD64_LLD:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle/toolset/bin/orig/ld64.lld}
export LD_LIBRARY_PATH="$theos/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
carrier=$(realpath "${1:?pass the original libFdn.dylib and an output directory}")
out=${2:?pass an output directory}
mkdir -p "$out"
cd "$out"
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
# Avoid picking up the Linux CoreFoundation and Dispatch module maps.
ln -s "$bin/../lib/swift/clang" "$work/clang"
swift=("$bin/swiftc" -resource-dir "$work" -target arm64-apple-ios16.0 -sdk "$sdk" -O
       -whole-module-optimization -parse-as-library -emit-object)
link=("$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk"
      -L"$sdk/usr/lib/swift" -lswiftCore -lswiftFoundation -framework Foundation -lSystem -lobjc)
foundation_dir="$here/../../../Tweaks/Compatibility/Foundation"
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -c "$foundation_dir/IDNA.c" -o "$work/idna.o"
"${swift[@]}" "$foundation_dir/URLParser.swift" "$foundation_dir/URLComponentsInit.swift" -o "$work/url.o"
"${link[@]}" "$work/url.o" "$work/idna.o" -licucore -dylib -install_name /var/jb/tmp/np/libURL.dylib \
    -reexport_library "$carrier" -dead_strip -exported_symbol '_$s10Foundation13URLComponentsV6string25encodingInvalidCharactersACSgSSh_SbtcfC' -o libURL.dylib
"${swift[@]}" "$here/CheckInitializer.swift" -o "$work/check.o"
"${link[@]}" "$work/check.o" -L"$(dirname "$carrier")" libURL.dylib -o check-url
"$bin/ldid" -S libURL.dylib check-url

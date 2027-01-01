#!/usr/bin/env bash
# Actual owned ARM64 native fixture compile/link only, no device/signing I/O.
# Usage: <checkout> <standalone hosted fixture.swift> <isolated output>.
set -euo pipefail
export LC_ALL=C
repo=$(realpath "${1:?Supply OmniKit checkout}")
fixture=$(realpath "${2:?Supply ScrollTargetNativeHostedClient.swift}")
out=$(realpath -m "${3:?Supply isolated output outside checkout}")
case "$out/" in "$repo/"*) echo 'Output directory must be outside checkout' >&2; exit 2 ;; esac
: "${THEOS:?Set THEOS to the authorized legacy toolchain}"
mkdir -p "$out/module-cache"
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
resources="$THEOS/toolchain/linux/iphone/lib/swift"
compiler="$THEOS/toolchain/linux/iphone/bin/swiftc"
linker="$THEOS/toolchain/linux/iphone/bin/ld"
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
args=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$resources" \
      -module-cache-path "$out/module-cache" -parse-as-library -enable-library-evolution \
      -swift-version 5 -whole-module-optimization)
links=(-arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
       -framework SwiftUI -framework Foundation -framework UIKit \
       -lswiftCore -lswiftFoundation -lswiftUIKit -lSystem -e _main)
axis_inputs=("$source_dir/ScrollTargetBehavior.swift" "$source_dir/ViewAlignedScrollTargetBehavior.swift" \
             "$repo/tests/swiftui/ViewAlignedAxisLimitTest.swift")
hosted_inputs=("$source_dir/"{ScrollAttachment,ScrollTargetBehavior,ScrollTargetLayout,ScrollTargetAttachment,ViewAlignedScrollTargetBehavior,PagingScrollTargetBehavior}.swift "$fixture")
sha256sum "${axis_inputs[@]}" "${hosted_inputs[@]}" > "$out/source-sha256.txt"
"$compiler" "${args[@]}" -O -module-name OwnedViewAlignedAxisNative -c "${axis_inputs[@]}" -o "$out/axis.o"
"$linker" "${links[@]}" "$out/axis.o" -o "$out/ViewAlignedAxisNativeTest"
"$compiler" "${args[@]}" -Onone -module-name OwnedScrollTargetNativeHosted -c "${hosted_inputs[@]}" -o "$out/hosted.o"
"$linker" "${links[@]}" -framework Combine "$out/hosted.o" -o "$out/ScrollTargetNativeHostedClient"
sha256sum -c "$out/source-sha256.txt"
for name in ViewAlignedAxisNativeTest ScrollTargetNativeHostedClient; do
    llvm-nm -um "$out/$name" > "$out/$name.imports.txt"
    if grep -Fq 'libOmniKitSwiftUI' "$out/$name.imports.txt"; then
        echo 'Unexpected package provider import in source-linked smoke' >&2
        exit 1
    fi
done
echo 'SCROLL_TARGET_NATIVE_HOST_LINK_PASS mode=source-linked pure=109 hosted=public modern-package-ABI=not-tested'
echo 'SCROLL_TARGET_NATIVE_RUNTIME_NOT_RUN'

#!/usr/bin/env bash
# Actual owned native source-linked compile/link only. No device/signing I/O.
# Usage: <checkout> <standalone fixture.swift> <isolated output outside checkout>.
set -euo pipefail
export LC_ALL=C
repo=$(realpath "${1:?Supply OmniKit checkout}")
fixture=$(realpath "${2:?Supply ScrollVisibilityNativeRematchClient.swift}")
out=$(realpath -m "${3:?Supply isolated output directory}")
case "$out/" in "$repo/"*) echo 'Output directory must be outside checkout' >&2; exit 2 ;; esac
: "${THEOS:?Set THEOS to the authorized legacy toolchain}"
mkdir -p "$out/module-cache"
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
resources="$THEOS/toolchain/linux/iphone/lib/swift"
compiler="$THEOS/toolchain/linux/iphone/bin/swiftc"
linker="$THEOS/toolchain/linux/iphone/bin/ld"
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
inputs=("$source_dir/ScrollAttachment.swift" "$source_dir/ScrollVisibilityChange.swift")
# Runner can also build a pre-140 original checkout against the same fixture.
if [[ -f "$source_dir/ScrollVisibilityDelivery.swift" ]]; then
    inputs+=("$source_dir/ScrollVisibilityDelivery.swift")
fi
inputs+=("$fixture")
sha256sum "${inputs[@]}" > "$out/source-sha256.txt"
"$compiler" -target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$resources" \
    -module-cache-path "$out/module-cache" -parse-as-library -enable-library-evolution \
    -swift-version 5 -Onone -whole-module-optimization \
    -module-name OwnedScrollVisibilityNativeClient -c "${inputs[@]}" -o "$out/client.o"
"$linker" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
    -framework SwiftUI -framework Foundation -framework UIKit -framework Combine \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lSystem -e _main "$out/client.o" \
    -o "$out/ScrollVisibilityNativeRematchClient"
sha256sum -c "$out/source-sha256.txt"
llvm-nm -um "$out/ScrollVisibilityNativeRematchClient" > "$out/imports.txt"
if grep -Fq 'libOmniKitSwiftUI' "$out/imports.txt"; then
    echo 'Unexpected package provider import in source-linked smoke' >&2
    exit 1
fi
echo 'SCROLL_VISIBILITY_NATIVE_REMATCH_HOST_LINK_PASS mode=source-linked modern-package-ABI=not-tested'
echo 'SCROLL_VISIBILITY_NATIVE_REMATCH_RUNTIME_NOT_RUN'

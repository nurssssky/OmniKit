#!/usr/bin/env bash
# Actual production-source ARM64 compile/link and export check. No device I/O.
set -euo pipefail
export LC_ALL=C
repo=$(realpath "${1:?Supply OmniKit checkout}")
fixture=$(realpath "${2:?Supply owned GestureAttachmentDismantleClient.swift}")
requested_out=${3:?Supply a new or empty isolated output directory}
: "${THEOS:?Set THEOS to the authorized legacy toolchain}"
here=$(cd "$(dirname "$0")" && pwd)
source "$here/source-link-output.sh"
out=$(prepare_source_link_output "$requested_out" "$repo")
mkdir -p "$out/module-cache"
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
resources="$THEOS/toolchain/linux/iphone/lib/swift"
compiler="$THEOS/toolchain/linux/iphone/bin/swiftc"
linker="$THEOS/toolchain/linux/iphone/bin/ld"
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
inputs=("$source_dir/GestureAttachment.swift" "$source_dir/CoordinateSpaceProtocol.swift" \
        "$source_dir/GestureCoordinateSpace.swift" "$source_dir/UIGestureRecognizerRepresentable.swift")
compile_flags=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$resources" \
               -module-cache-path "$out/module-cache" -parse-as-library -enable-library-evolution \
               -swift-version 5 -O -whole-module-optimization)
link_flags=(-arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
            -framework SwiftUI -framework Foundation -framework UIKit -framework Combine \
            -lswiftCore -lswiftFoundation -lswiftUIKit -lSystem)
sha256sum "${inputs[@]}" "$fixture" > "$out/source-sha256.txt"
"$compiler" "${compile_flags[@]}" -module-name OwnedGestureAttachmentClient \
    -c "${inputs[@]}" "$fixture" -o "$out/client.o"
"$linker" "${link_flags[@]}" -e _main "$out/client.o" -o "$out/GestureAttachmentDismantleClient"
llvm-nm -um "$out/GestureAttachmentDismantleClient" > "$out/client-imports.txt"
if grep -Fq 'libOmniKitSwiftUI' "$out/client-imports.txt"; then
    echo 'Unexpected package-provider import in source-linked fixture' >&2
    exit 1
fi
"$compiler" "${compile_flags[@]}" -module-name OmniKitSwiftUI \
    -Xfrontend -module-abi-name -Xfrontend SwiftUI -c "${inputs[@]}" -o "$out/provider.o"
grep -E 'GestureRecognizerRepresentable|CoordinateSpaceConverter' "$source_dir/exports.txt" | \
    sort -u > "$out/expected-exports.txt"
"$linker" -dylib "${link_flags[@]}" -exported_symbols_list "$out/expected-exports.txt" \
    -install_name @rpath/libOwnedGestureAttachment.dylib "$out/provider.o" \
    -o "$out/libOwnedGestureAttachment.dylib"
llvm-nm -gjU "$out/libOwnedGestureAttachment.dylib" | sort -u > "$out/actual-exports.txt"
diff -u "$out/expected-exports.txt" "$out/actual-exports.txt"
sha256sum -c "$out/source-sha256.txt"
printf 'SWIFTUI_GESTURE_ATTACHMENT_HOST_LINK_PASS mode=source-linked exports=%s\n' "$(wc -l < "$out/actual-exports.txt")"
echo 'SWIFTUI_GESTURE_ATTACHMENT_RUNTIME_NOT_RUN'

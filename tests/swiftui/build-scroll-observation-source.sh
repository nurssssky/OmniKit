#!/usr/bin/env bash
# Host-only source-level compiler/link test, no device access or package ABI claims.
set -euo pipefail
export LC_ALL=C
repo=${1:?Supply OmniKit checkout}
fixture=${2:?Supply owned ScrollObservationLifecycleClient.swift}
requested_out=${3:?Supply a new or empty isolated output directory}
repo=$(cd "$repo" && pwd -P)
fixture=$(realpath "$fixture")
: "${THEOS:?Set THEOS to the authorized legacy toolchain}"
here=$(cd "$(dirname "$0")" && pwd)
source "$here/source-link-output.sh"
out=$(prepare_source_link_output "$requested_out" "$repo")
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
resources="$THEOS/toolchain/linux/iphone/lib/swift"
compiler="$THEOS/toolchain/linux/iphone/bin/swiftc"
linker="${LD64_LLD:-$THEOS/toolchain/linux/iphone/bin/ld64.lld}"
runtime="$THEOS/toolchain/linux/iphone/lib/clang/13.0.0/lib/darwin/libclang_rt.ios.a"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
cache=$(realpath -m "${OMNIKIT_SCROLL_MODULE_CACHE:-$out/module-cache}")
case "$cache/" in "$repo/"*) echo 'Module cache must be outside checkout' >&2; exit 2 ;; esac
mkdir -p "$cache"
[[ -d "$sdk" && -d "$resources" && -x "$compiler" && -x "$linker" && -f "$runtime" ]] || {
    echo 'Missing authorized legacy SDK/compiler/linker resources' >&2
    exit 2
}
source_dir="$repo/Tweaks/Compatibility/SwiftUI"
inputs=("$source_dir/ScrollAttachment.swift" "$source_dir/ScrollGeometry.swift" "$source_dir/ScrollPhase.swift")
# The same owned fixture can probe the baseline or the proposed fix.
if [[ -f "$source_dir/ScrollPhaseIdleConfirmation.swift" ]]; then
    inputs+=("$source_dir/ScrollPhaseIdleConfirmation.swift")
fi
inputs+=("$fixture")
sha256sum "${inputs[@]}" > "$out/source-sha256.txt"
"$compiler" -frontend -emit-object -Onone -target arm64-apple-ios16.0 -parse-as-library \
    -module-name OmniKitScrollObservationSourceSmoke -sdk "$sdk" -resource-dir "$resources" \
    -module-cache-path "$cache" -swift-version 5 "${inputs[@]}" -o "$out/client.o"
"$linker" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -ignore_auto_link "$out/client.o" "$runtime" \
    -framework SwiftUI -framework Foundation -framework Combine -framework CoreGraphics \
    -framework UIKit -framework QuartzCore \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswiftCoreFoundation \
    -lswiftDispatch -lswift_Concurrency -lswiftObjectiveC -lSystem -lobjc \
    -rpath @executable_path -o "$out/ScrollObservationLifecycleClient"
sha256sum -c "$out/source-sha256.txt"
llvm-nm -um "$out/ScrollObservationLifecycleClient" > "$out/imports.txt"
if grep -Fq 'libOmniKitSwiftUI' "$out/imports.txt"; then
    echo 'Unexpected package provider import in source-linked smoke' >&2
    exit 1
fi
echo 'SWIFTUI_SCROLL_OBSERVATION_HOST_LINK_PASS mode=source-linked modern-package-ABI=not-tested'
echo 'SWIFTUI_SCROLL_OBSERVATION_RUNTIME_NOT_RUN'

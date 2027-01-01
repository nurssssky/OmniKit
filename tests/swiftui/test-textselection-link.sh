#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility"
libraries=${1:?Supply the existing staged Core and TextSelection libraries directory}
: "${THEOS:?Set THEOS to the Linux Theos installation}"
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
toolchain="$THEOS/toolchain/linux/iphone"
compiler="$toolchain/bin/swiftc"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
core="$libraries/libOmniKitSwiftCore.dylib"
companion="$libraries/libOmniKitSwiftUITextSelection.dylib"
[[ -f "$core" && -f "$companion" ]] || {
    echo 'Staged explicitly gated Core and TextSelection libraries are both required' >&2
    exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
common=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$toolchain/lib/swift"
        -module-cache-path "$work/cache" -parse-as-library -swift-version 5)

# Only compile declaration modules and a fresh client object. Link against
# the already-built independent libraries, not extra adapter objects.
"$compiler" "${common[@]}" -enable-library-evolution -module-name OmniKitRangeSetTypes \
    -Xfrontend -module-abi-name -Xfrontend Swift -emit-module \
    -emit-module-path "$work/OmniKitRangeSetTypes.swiftmodule" "$source_dir/SwiftCore/RangeSet.swift"
"$compiler" "${common[@]}" -enable-library-evolution -I "$work" -module-name OmniKitTextSelectionTypes \
    -Xfrontend -module-abi-name -Xfrontend SwiftUI -emit-module \
    -emit-module-path "$work/OmniKitTextSelectionTypes.swiftmodule" \
    "$source_dir/SwiftUI/TextSelection/TextSelection.swift"
"$compiler" "${common[@]}" -I "$work" -Onone -whole-module-optimization -module-name TextSelectionValueClient \
    -c "$here/TextSelectionValueClient.swift" -o "$work/Client.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
    -ignore_auto_link "$work/Client.o" "$companion" "$core" \
    -lswiftCore -lswiftDarwin -lSystem -rpath @executable_path -o "$work/Client"

llvm-nm -uj "$work/Client.o" | sort -u > "$work/imports"
grep -E '^_\$s7SwiftUI(13TextSelectionV|21TextSelectionAffinityO)' "$work/imports" > "$work/selection-imports"
grep '^_\$ss8RangeSet' "$work/imports" > "$work/core-imports"
diff -u "$source_dir/SwiftUI/TextSelection/exports.txt" "$work/selection-imports"
llvm-nm -gjU "$companion" | sort > "$work/exports"
diff -u "$source_dir/SwiftUI/TextSelection/exports.txt" "$work/exports"

llvm-nm -um "$work/Client" | awk '/\(from libOmniKitSwiftUITextSelection\)/ {print $(NF-2)}' \
    | sort -u > "$work/selection-bound"
diff -u "$work/selection-imports" "$work/selection-bound"
llvm-nm -um "$work/Client" | awk '/\(from libOmniKitSwiftCore\)/ {print $(NF-2)}' \
    | grep '^_\$ss8RangeSet' | sort -u > "$work/core-bound"
diff -u "$work/core-imports" "$work/core-bound"
echo "TEXT_SELECTION_OWNER_LINK_PASS selection=$(wc -l < "$work/selection-bound") core=$(wc -l < "$work/core-bound")"

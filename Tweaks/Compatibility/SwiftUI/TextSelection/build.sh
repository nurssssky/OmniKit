#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
destination=${1:?Supply the existing core-extras staging directory}
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
toolchain="$THEOS/toolchain/linux/iphone"
compiler="$toolchain/bin/swiftc"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
ldid="$toolchain/bin/ldid"
core="$destination/libOmniKitSwiftCore.dylib"

[[ -f "$core" ]] || {
    echo 'TextSelection requires the explicitly built core-extras provider first' >&2
    exit 1
}
if [[ $("$compiler" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
common=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$toolchain/lib/swift"
        -module-cache-path "$work/cache" -parse-as-library -enable-library-evolution -swift-version 5)

# Emit a compiler-visible module only, from the existing Core source and
# the same Swift ABI identity. No second RangeSet implementation/object is
# emitted into or linked with this companion.
"$compiler" "${common[@]}" -module-name OmniKitRangeSetTypes \
    -Xfrontend -module-abi-name -Xfrontend Swift -emit-module \
    -emit-module-path "$work/OmniKitRangeSetTypes.swiftmodule" \
    "$here/../../SwiftCore/RangeSet.swift"
"$compiler" "${common[@]}" -I "$work" -module-name OmniKitTextSelectionTypes \
    -Xfrontend -module-abi-name -Xfrontend SwiftUI -O \
    -c "$here/TextSelection.swift" -o "$work/TextSelection.o"

llvm-nm -uj "$work/TextSelection.o" | grep '^_\$ss8RangeSet' | sort -u > "$work/ranges"
llvm-nm -gjU "$core" | sort -u > "$work/core-exports"
if [[ -n $(comm -23 "$work/ranges" "$work/core-exports") ]]; then
    echo 'Existing Core provider lacks a required RangeSet export:' >&2
    comm -23 "$work/ranges" "$work/core-exports" >&2
    exit 1
fi

"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -dylib -install_name @rpath/libOmniKitSwiftUITextSelection.dylib \
    -exported_symbols_list "$here/exports.txt" -dead_strip \
    "$work/TextSelection.o" "$core" -lswiftCore -lswiftDarwin -lSystem \
    -o "$work/libOmniKitSwiftUITextSelection.dylib"
llvm-nm -gjU "$work/libOmniKitSwiftUITextSelection.dylib" | sort > "$work/exports"
diff -u "$here/exports.txt" "$work/exports"
llvm-nm -um "$work/libOmniKitSwiftUITextSelection.dylib" \
    | awk '/\(from libOmniKitSwiftCore\)/ {print $(NF-2)}' | grep '^_\$ss8RangeSet' | sort -u > "$work/bindings"
diff -u "$work/ranges" "$work/bindings"
"$ldid" -S "$work/libOmniKitSwiftUITextSelection.dylib"
install -Dm755 "$work/libOmniKitSwiftUITextSelection.dylib" "$destination/libOmniKitSwiftUITextSelection.dylib"
echo "TEXT_SELECTION_COMPANION_PASS exports=$(wc -l < "$work/exports") core_bindings=$(wc -l < "$work/bindings")"

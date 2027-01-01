#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
destination=${1:?Supply the package staging directory}
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
bin="$THEOS/toolchain/linux/iphone/bin"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Avoid picking up Linux CoreFoundation and Dispatch module maps.
ln -s "$bin/../lib/swift/clang" "$work/clang"

"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -O2 -c "$here/IDNA.c" -o "$work/idna.o"
"$bin/swiftc" -resource-dir "$work" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -O -whole-module-optimization -enable-library-evolution -parse-as-library -module-name OmniKitFoundation \
    -emit-object "$here/"*.swift -o "$work/foundation.o"

alias_flags=()
while read -r local_sym export_sym; do
    [[ -n "$local_sym" && -n "$export_sym" ]] || continue
    alias_flags+=(-alias "$local_sym" "$export_sym")
done < "$here/aliases.txt"

"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -dylib -install_name @rpath/libOmniKitFoundation.dylib \
    "${alias_flags[@]}" \
    -exported_symbols_list "$here/exports.txt" -dead_strip \
    "$work/foundation.o" "$work/idna.o" \
    -licucore -lswiftCore -lswiftFoundation -framework Foundation -lSystem -lobjc \
    -o "$work/libOmniKitFoundation.dylib"

llvm-nm -gjU "$work/libOmniKitFoundation.dylib" | sort > "$work/exports"
diff -u "$here/exports.txt" "$work/exports"
"$bin/ldid" -S "$work/libOmniKitFoundation.dylib"
install -Dm755 "$work/libOmniKitFoundation.dylib" "$destination/libOmniKitFoundation.dylib"

#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
destination=${1:?Supply the package staging directory}
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
toolchain="$THEOS/toolchain/linux/iphone"
frontend="$toolchain/bin/swift-frontend"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
ldid="$toolchain/bin/ldid"
interface="$sdk/usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

if [[ $("$frontend" -version) != "Swift version 5.8 (swift-5.8-RELEASE)"* ]]; then
    echo 'Requires the Swift 5.8 release compiler' >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
compile() {
    "$frontend" -target arm64-apple-ios16.0 -sdk "$sdk" \
        -resource-dir "$toolchain/lib/swift" "$@"
}

python3 "$here/swift58_layout.py" "$interface" > "$work/Swift.swiftinterface"
compile -compile-module-from-interface "$work/Swift.swiftinterface" -parse-stdlib \
    -module-name Swift -o "$work/Swift.swiftmodule"

for pair in "StringValidate.swift:StringValidate.o" \
            "ArrayAnyObjectSpecializations.swift:specializations.o" \
            "NeverCodable.swift:figure.o" \
            "RangeSet.swift:rangeset.o"; do
    src="${pair%%:*}"
    obj="${pair##*:}"
    compile -parse-stdlib -parse-as-library -disable-objc-attr-requires-foundation-module \
        -enable-objc-interop -enable-library-evolution -swift-version 5 -O \
        -enable-experimental-concise-pound-file -module-name Swift \
        -primary-file "$here/$src" "$work/Swift.swiftmodule" \
        -c -o "$work/$obj"
    python3 "$here/localize.py" "$work/$obj" "$here/core-exports.txt"
done

"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -dylib -install_name @rpath/libOmniKitSwiftCore.dylib \
    -exported_symbols_list "$here/core-exports.txt" -dead_strip \
    "$work/StringValidate.o" "$work/specializations.o" "$work/figure.o" "$work/rangeset.o" \
    -lswiftCore -lswiftDarwin -lSystem \
    -o "$work/libOmniKitSwiftCore.dylib"

llvm-nm -gjU "$work/libOmniKitSwiftCore.dylib" | sort > "$work/exports"
diff -u <(sort "$here/core-exports.txt") "$work/exports"
"$ldid" -S "$work/libOmniKitSwiftCore.dylib"
install -Dm755 "$work/libOmniKitSwiftCore.dylib" "$destination/libOmniKitSwiftCore.dylib"

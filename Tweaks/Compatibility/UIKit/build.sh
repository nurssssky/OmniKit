#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
destination=${1:?Supply the package staging directory}
module_dir=${2:?Supply the arm64 directory containing the OmniKitResources module}
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
bin="$THEOS/toolchain/linux/iphone/bin"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -s "$bin/../lib/swift/clang" "$work/clang"

# Compile as the underlying UIKit Swift overlay so protocol descriptors,
# witness tables, and built-in UITrait* structs carry the real `5UIKit` context.
objects=()
for src in AccessibilityActionCategory.m AccessibilityAnnouncementPriority.m AccessibilityToggleButton.m \
    ActionBridge.m TextSelectionDisplayInteraction.m Tab.m UpdateActionPhase.m UpdateLink.m; do
    "$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
        -c "$here/$src" -o "$work/${src%.m}.o"
    objects+=("$work/${src%.m}.o")
done
"$bin/swiftc" -resource-dir "$work" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -O -whole-module-optimization -enable-library-evolution -swift-version 5 \
    -parse-as-library -module-name UIKit -import-underlying-module \
    -I "$here/include" -I "$module_dir" \
    -emit-object "$here/"*.swift -o "$work/uikit.o"

"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -dylib -install_name @rpath/libOmniKitUIKit.dylib \
    -exported_symbols_list "$here/exports.txt" -dead_strip \
    "$work/uikit.o" "${objects[@]}" \
    "$destination/libOmniKitResources.dylib" \
    -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency \
    -lSystem -lobjc \
    -o "$work/libOmniKitUIKit.dylib"

llvm-nm -gjU "$work/libOmniKitUIKit.dylib" | sort > "$work/exports"
diff -u <(sort "$here/exports.txt") "$work/exports"
"$bin/ldid" -S "$work/libOmniKitUIKit.dylib"
install -Dm755 "$work/libOmniKitUIKit.dylib" "$destination/libOmniKitUIKit.dylib"

#!/usr/bin/env bash
# Host-only compile/link gate for the owned UIKit selection, update-link and
# layout-direction regressions. It does not sign, install, run, or contact any
# device. Set OUTPUT_DIR to retain the three unsigned fixture executables.
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
: "${THEOS:?Set THEOS to the Linux Theos installation}"
provider=${1:?Supply an experimental .deb or a directory containing the UIKit and Resources dylibs}
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
bin="$THEOS/toolchain/linux/iphone/bin"
resources="$bin/../lib/swift"
ld="${LD64_LLD:-$bin/ld64.lld}"
nm="${LLVM_NM:-llvm-nm}"
module="$root/Tweaks/Compatibility/UIKit"
resource_module="$root/Tweaks/Compatibility/DeveloperToolsSupport"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

# Opt-in artifact retention. Require a new or empty directory and do not
# follow a destination-directory symlink or overwrite any existing file.
output_dir=
validate_output_dir() {
    if [[ -L $output_dir || ( -e $output_dir && ! -d $output_dir ) ]]; then
        echo "OUTPUT_DIR must be a new or empty directory, not a file or symlink: $output_dir" >&2
        exit 1
    fi
    if [[ -d $output_dir ]]; then
        local first_entry
        first_entry=$(find "$output_dir" -mindepth 1 -maxdepth 1 -print -quit)
        if [[ -n $first_entry ]]; then
            echo "OUTPUT_DIR must be empty: $output_dir" >&2
            exit 1
        fi
    elif [[ ! -d $(dirname -- "$output_dir") ]]; then
        echo "OUTPUT_DIR parent must already exist: $output_dir" >&2
        exit 1
    fi
}
if [[ ${OUTPUT_DIR+x} ]]; then
    if [[ -z $OUTPUT_DIR ]]; then
        echo 'OUTPUT_DIR must not be empty' >&2
        exit 1
    fi
    # Normalize relative paths without resolving away a destination symlink.
    output_dir=$(realpath -ms -- "$OUTPUT_DIR")
    validate_output_dir
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Swift 5.8 can retain TemporaryDirectory.* compiler intermediates. Confine
# that spill to this exact private workdir so the existing trap removes it.
export TMPDIR="$work"
if [[ -f $provider ]]; then
    dpkg-deb -x "$provider" "$work/package"
    provider="$work/package/var/jb/Library/OmniKit"
fi
cp "$provider/libOmniKitUIKit.dylib" "$provider/libOmniKitResources.dylib" "$work/"
"$nm" --dyldinfo-only -gjU "$work/libOmniKitUIKit.dylib" | sort -u > "$work/exports"
diff -u <(sort -u "$module/exports.txt") "$work/exports"

# Selection is the distinct direct-source fixture; linking the same class from
# the package would duplicate its implementation. Build a normal unsigned
# owned executable using only this source and public iOS 16 frameworks.
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
    -Wall -Wextra -Werror -c "$here/TextSelectionGeometryClient.m" \
    -o "$work/TextSelectionGeometryClient.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/TextSelectionGeometryClient.o" -framework UIKit -framework Foundation \
    -framework CoreGraphics -lSystem -lobjc -o "$work/TextSelectionGeometryClient"
grep -Fxq '_OBJC_CLASS_$_UITextSelectionDisplayInteraction' "$work/exports"

# UIUpdateLink has its own deterministic direct-source dispatcher fixture.
# Link its owning phase implementation separately, never the duplicate package
# classes. As with the selection client, do not run the executable here.
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
    -Wall -Wextra -Werror -c "$here/UpdateLinkVisibilityClient.m" \
    -o "$work/UpdateLinkVisibilityClient.o"
"$bin/clang" -target arm64-apple-ios16.0 -isysroot "$sdk" -fobjc-arc -O2 \
    -Wall -Wextra -Werror -c "$module/UpdateActionPhase.m" \
    -o "$work/UpdateActionPhase.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    "$work/UpdateLinkVisibilityClient.o" "$work/UpdateActionPhase.o" \
    -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics \
    -lSystem -lobjc -o "$work/UpdateLinkVisibilityClient"
for symbol in UIUpdateLink UIUpdateInfo UIUpdateActionPhase; do
    grep -Fxq "_OBJC_CLASS_\$_$symbol" "$work/exports"
done
echo 'UIKIT_UPDATE_LINK_VISIBILITY_HOST_LINK_PASS updateLink=linked runtime=not-run'

# Build real import modules from the same existing source as the provider. The
# complete configured compiler resource directory supplies Clang and API notes;
# the module cache is private to this host-only test.
mkdir "$work/resources-module" "$work/uikit-module" "$work/module-cache"
swift_common=(
    -resource-dir "$resources" -target arm64-apple-ios16.0 -sdk "$sdk"
    -module-cache-path "$work/module-cache" -enable-library-evolution
    -swift-version 5 -parse-as-library
)
"$bin/swiftc" "${swift_common[@]}" -O -whole-module-optimization \
    -module-name OmniKitResources -Xfrontend -module-abi-name -Xfrontend DeveloperToolsSupport \
    -emit-module -emit-module-path "$work/resources-module/OmniKitResources.swiftmodule" \
    "$resource_module/ImageResource.swift" "$resource_module/ColorResource.swift"
"$bin/swiftc" "${swift_common[@]}" -O -whole-module-optimization \
    -module-name UIKit -import-underlying-module -I "$module/include" \
    -I "$work/resources-module" -emit-module -emit-module-path "$work/uikit-module/UIKit.swiftmodule" \
    "$module/"*.swift

# Reuse the exact layout-direction function from the complete owned client,
# without compiling its unrelated newer-SDK tests or copying the regression.
"$bin/swiftc" -resource-dir "$resources" -target arm64-apple-ios16.0 -sdk "$sdk" \
    -module-cache-path "$work/module-cache" -Onone -swift-version 5 -parse-as-library \
    -D OMNIKIT_LAYOUT_DIRECTION_HOST -I "$work/uikit-module" -I "$module/include" \
    -I "$work/resources-module" -emit-object "$here/UIKitClient.swift" \
    -o "$work/LayoutDirectionClient.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
    -L"$sdk/usr/lib/swift" -ignore_auto_link \
    "$work/LayoutDirectionClient.o" "$work/libOmniKitUIKit.dylib" "$work/libOmniKitResources.dylib" \
    -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency \
    -lswiftObjectiveC -lswiftDispatch -lswiftCoreFoundation -lswiftDarwin -lswiftCoreImage \
    -lswiftMetal -lswiftFileProvider -lswiftQuartzCore -lSystem -lobjc -rpath @executable_path \
    -o "$work/LayoutDirectionClient"
"$nm" -uj "$work/LayoutDirectionClient.o" | sort -u > "$work/imports"
"$nm" -um "$work/LayoutDirectionClient" | awk '/\(undefined\) external .* \(from libOmniKitUIKit\)/ {print $3}' \
    | sort -u > "$work/bindings"
comm -12 "$work/imports" "$work/exports" > "$work/expected"
diff -u "$work/expected" "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE23registerForTraitChanges_7handlerSo25UITraitChangeRegistration_pSayAC0H10Definition_pXpG_yx_So0H10CollectionCtctSo0H11EnvironmentRzlF' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF' "$work/bindings"
grep -Fxq '_$sSo41UIPopoverPresentationControllerSourceItemP5UIKitE5frame2inSo6CGRectVSgSo6UIViewC_tF' "$work/bindings"
grep -Fxq '_$s5UIKit15UIMutableTraitsPAAE15layoutDirectionSo024UITraitEnvironmentLayoutE0Vvs' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE14traitOverridesAC07UITraitD0Vvg' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE14traitOverridesAC07UITraitD0Vvs' "$work/bindings"
printf 'UIKIT_HOST_BOUND_COUNT=%s\n' "$(wc -l < "$work/bindings")"
echo 'UIKIT_HOST_LINK_PASS selection=linked layoutDirection=linked runtime=not-run'

# The default remains an ephemeral host test. Retain only the three owned
# client executables after every compile/link/export check has succeeded.
# Direct-source clients must never also link the packaged copies of the same
# classes; the RTL client instead requires the original package providers.
if [[ -n $output_dir ]]; then
    validate_output_dir
    if [[ ! -d $output_dir ]]; then
        mkdir -- "$output_dir"
    fi
    fixtures=(TextSelectionGeometryClient UpdateLinkVisibilityClient LayoutDirectionClient)
    for fixture in "${fixtures[@]}"; do
        # -n prevents accidental overwriting even if a file appears after the
        # empty-directory check. cmp verifies the retained bytes.
        cp -n -- "$work/$fixture" "$output_dir/$fixture"
        cmp -- "$work/$fixture" "$output_dir/$fixture"
        printf 'UIKIT_HOST_ARTIFACT_SHA256 '
        (cd "$output_dir" && sha256sum -- "$fixture")
    done
    echo 'UIKIT_HOST_ARTIFACTS_RETAINED count=3 runtime=not-run'
fi

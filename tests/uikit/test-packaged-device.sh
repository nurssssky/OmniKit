#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Supply the experimental package}
tablet=${2:-root@192.168.0.190}
ssh_opts=(-o BatchMode=yes -o ConnectTimeout=6)
[[ -f "$HOME/.ssh/ipad" ]] && ssh_opts+=(-i "$HOME/.ssh/ipad")
work=$(mktemp -d)
remote=
cleanup() {
    if [[ $remote =~ ^/var/jb/tmp/omnikit-uikit\.[a-zA-Z0-9]{6}$ ]]; then
        ssh "${ssh_opts[@]}" "$tablet" "rm -r '$remote'" || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT

dpkg-deb -x "$package" "$work/package"
cp "$work/package/var/jb/Library/OmniKit/"libOmniKit{UIKit,SwiftMetadata,Resources}.dylib "$work/"
llvm-nm -gjU "$work/libOmniKitUIKit.dylib" | sort > "$work/exports"
diff -u "$here/../../Tweaks/Compatibility/UIKit/exports.txt" "$work/exports"
compile_client 18.0 -Onone "$here/UIKitClient.swift" -o "$work/UIKitClient.o"
legacy_sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
    -L"$legacy_sdk/usr/lib/swift" -ignore_auto_link \
    "$work/UIKitClient.o" "$work/libOmniKitUIKit.dylib" "$work/libOmniKitSwiftMetadata.dylib" "$work/libOmniKitResources.dylib" \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -framework UIKit -framework Foundation -framework CoreGraphics \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency \
    -lswiftObjectiveC -lswiftDispatch -lswiftDarwin -lswiftCoreFoundation \
    -lSystem -lobjc -rpath @executable_path \
    -o "$work/UIKitClient"
llvm-nm -um "$work/UIKitClient" | awk '/\(undefined\) external .* \(from libOmniKitUIKit\)/ {print $3}' \
    | sort -u > "$work/bindings"
llvm-nm -uj "$work/UIKitClient.o" | sort -u > "$work/imports"
comm -12 "$work/imports" "$work/exports" > "$work/expected"
diff -u "$work/expected" "$work/bindings"
grep -Fxq '_$s5UIKit17UITraitDefinitionMp' "$work/bindings"
grep -Fxq '_$s5UIKit15UIMutableTraitsPAAE15layoutDirectionSo024UITraitEnvironmentLayoutE0Vvs' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE14traitOverridesAC07UITraitD0Vvg' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE14traitOverridesAC07UITraitD0Vvs' "$work/bindings"
grep -Fxq '_$sSo17UITraitCollectionC5UIKitE15modifyingTraitsyAByAC09UIMutableE0_pzXEF' "$work/bindings"
grep -Fxq '_$sSo41UIPopoverPresentationControllerSourceItemP5UIKitE5frame2inSo6CGRectVSgSo6UIViewC_tF' "$work/bindings"
grep -Fxq '_$sSo6UIViewC5UIKitE7animate14springDuration6bounce21initialSpringVelocity5delay7options10animations10completionySd_12CoreGraphics7CGFloatVANSdSo0A16AnimationOptionsVyyXEySbcSgtFZ' "$work/bindings"
grep -Fxq '_OBJC_CLASS_$_UITab' "$work/bindings"
grep -Fxq '_OBJC_CLASS_$_UITextSelectionDisplayInteraction' "$work/bindings"
grep -Fxq '_OBJC_CLASS_$_UIUpdateActionPhase' "$work/bindings"
grep -Fxq '_OBJC_CLASS_$_UIUpdateLink' "$work/bindings"
grep -Fxq '_$sSo7UIImageC5UIKitE8resourceAB21DeveloperToolsSupport13ImageResourceV_tcfC' "$work/bindings"
grep -Fxq '_$sSo7UIColorC5UIKitE8resourceAB21DeveloperToolsSupport13ColorResourceV_tcfC' "$work/bindings"
for symbol in CustomActionCategoryEdit PriorityHigh PriorityDefault PriorityLow SpeechAttributeAnnouncementPriority TraitToggleButton; do
    grep -Fxq "_UIAccessibility$symbol" "$work/bindings"
done
grep -Fxq '_$sSo16UIViewControllerC5UIKitE25unregisterForTraitChangesyySo25UITraitChangeRegistration_pF' "$work/bindings"
echo "UIKIT_BOUND_COUNT=$(wc -l < "$work/bindings")"
"$OMNIKIT_LDID" -S "$work/UIKitClient"

[[ $(ssh "${ssh_opts[@]}" "$tablet" 'uname -m') == iPad6,4 ]]
remote=$(ssh "${ssh_opts[@]}" "$tablet" 'mktemp -d /var/jb/tmp/omnikit-uikit.XXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-uikit\.[a-zA-Z0-9]{6}$ ]]
scp -q "${ssh_opts[@]}" "$work/UIKitClient" "$work/"libOmniKit{UIKit,SwiftMetadata,Resources}.dylib "$tablet:$remote/"
output=$(ssh "${ssh_opts[@]}" "$tablet" "sh -s '$remote'" <<'DEVICE'
set -eu
cd "$1"
uname -m
run="timeout 15 ./UIKitClient && echo UIKIT_COMPLETE"
if [ "$(id -u)" = 0 ]; then
    chmod 755 "$1"
    exec /var/jb/usr/bin/su mobile -c "cd '$1' && $run"
fi
exec sh -c "$run"
DEVICE
) || { printf '%s\n' "$output" >&2; exit 1; }
printf '%s\n' "$output"
grep -Fxq 'UIKIT_ACTION_LIFETIME_PASS capture=released image=released' <<< "$output"
grep -Fxq 'UIKIT_LAYOUT_DIRECTION_PASS rtl=applied ltr=applied explicit=preserved restored=unspecified' <<< "$output"
grep -Fxq 'UIKIT_ACCESSIBILITY_PASS toggle=button categories=isolated priorities=3' <<< "$output"
grep -Fxq 'UIKIT_UPDATE_DEFAULT_PASS enabled=true' <<< "$output"
grep -Fxq 'UIKIT_UPDATE_LIFETIME_PASS active=released stopped=released' <<< "$output"
grep -Fxq 'UIKIT_TRAIT_FILTER_PASS unchanged=0 unrelated=0 mixed=1 unregister=ok' <<< "$output"
grep -Fxq 'UIKIT_TRAIT_TOKEN_LIFETIME_PASS unregister=released independent=preserved owner=released token=retained' <<< "$output"
grep -Fxq 'UIKIT_TRAIT_RESTORE_PASS view=restored controller=light external=preserved' <<< "$output"
grep -Fxq 'UIKIT_RESOURCES_PASS bundle=7x3 missingImage=empty missingColor=clear' <<< "$output"
grep -Fxq 'POPOVER_FRAME_PASS child=20,40,80,50 self=bounds orphan=nil barCustom=ok barBare=nil' <<< "$output"
grep -Fxq 'POPOVER_GEOMETRY_PASS guide=39,55,50,35 transformed=85,75,60,60 sameWindow=ok' <<< "$output"
grep -Fxq 'SPRING_ANIMATE_PASS alpha=0.5->1.0 completed=true' <<< "$output"
grep -Fxq 'UIKIT_TRAITS_PASS custom=2.5 style=dark overrides=ok viewReg=1 vcReg=1' <<< "$output"
grep -Fxq 'UIACTION_PASS off=image on=selectedImage subtitle=ok' <<< "$output"
grep -q '^UIKIT_OBJC_CLASSES_PASS selection=ok tab=home updatePhase=ok updateFired=' <<< "$output"
[[ $(tail -n1 <<< "$output") == UIKIT_COMPLETE ]]

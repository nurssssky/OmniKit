#!/usr/bin/env bash
# Host-only direct-source trait comparison diagnostics. Ordinary ARM64 link,
# no packaged provider, signing, device contact, or target execution.
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
module="$here/../../Tweaks/Compatibility/UIKit"
: "${THEOS:?Set THEOS to the Linux Theos installation}"
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
bin="$THEOS/toolchain/linux/iphone/bin"
resources="$bin/../lib/swift"
ld="${LD64_LLD:-$bin/ld64.lld}"
objdump="${LLVM_OBJDUMP:-llvm-objdump}"
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

output_dir=
validate_output_dir() {
    if [[ -L $output_dir || ( -e $output_dir && ! -d $output_dir ) || ! -d $(dirname -- "$output_dir") ]]; then
        echo "Output must be a new or empty directory with an existing parent: $output_dir" >&2
        exit 1
    fi
    if [[ -d $output_dir && -n $(find "$output_dir" -mindepth 1 -maxdepth 1 -print -quit) ]]; then
        echo "Output directory must be empty: $output_dir" >&2
        exit 1
    fi
}
if [[ $# -gt 1 || ( $# -eq 1 && -z ${1:-} ) ]]; then
    echo 'Usage: test-trait-registration-host.sh [new-or-empty-output-directory]' >&2
    exit 2
fi
if [[ $# -eq 1 ]]; then
    output_dir=$(realpath -ms -- "$1")
    validate_output_dir
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work"
mkdir "$work/module-cache"
fixtures=(TraitsFilterDifferential TraitComparatorMatrix)
for fixture in "${fixtures[@]}"; do
    # The unique owned module uses real SDK UIKit declarations implicitly;
    # never give the executable the system UIKit or package provider identity.
    "$bin/swiftc" -resource-dir "$resources" -target arm64-apple-ios16.0 -sdk "$sdk" \
        -module-cache-path "$work/module-cache" -O -whole-module-optimization \
        -enable-library-evolution -swift-version 5 -parse-as-library \
        -module-name OmniKitOwnedTraitsSource -Xfrontend -import-module -Xfrontend UIKit \
        -I "$module/include" -emit-object "$module/Traits.swift" \
        "$module/TraitRegistration.swift" "$here/$fixture.swift" -o "$work/$fixture.o"
    "$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" \
        -L"$sdk/usr/lib/swift" -ignore_auto_link "$work/$fixture.o" \
        -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
        -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency \
        -lswiftObjectiveC -lswiftDispatch -lswiftCoreFoundation -lswiftDarwin -lswiftCoreImage \
        -lswiftMetal -lswiftFileProvider -lswiftQuartzCore -lSystem -lobjc -o "$work/$fixture"
    "$objdump" --macho --private-headers "$work/$fixture" > "$work/$fixture.headers"
    grep -Eq 'MH_MAGIC_64[[:space:]]+ARM64' "$work/$fixture.headers"
    if grep -Eq 'LC_CODE_SIGNATURE|LC_RPATH|LC_ID_DYLIB' "$work/$fixture.headers"; then
        echo "Unexpected signature, rpath or dylib identity in owned executable: $fixture" >&2
        exit 1
    fi
    "$objdump" --macho --dylibs-used "$work/$fixture" > "$work/$fixture.dependencies"
    if grep -Eq 'libOmniKit|Symbols.framework' "$work/$fixture.dependencies"; then
        echo "Direct-source fixture must not link a packaged provider: $fixture" >&2
        exit 1
    fi
    printf 'UIKIT_TRAIT_HOST_LINK_PASS fixture=%s source=linked runtime=not-run\n' "$fixture"
done
if [[ -n $output_dir ]]; then
    validate_output_dir
    if [[ ! -d $output_dir ]]; then
        mkdir -- "$output_dir"
    fi
    for fixture in "${fixtures[@]}"; do
        cp -nT -- "$work/$fixture" "$output_dir/$fixture"
        cmp -- "$work/$fixture" "$output_dir/$fixture"
        printf 'UIKIT_TRAIT_ARTIFACT_SHA256 '
        (cd "$output_dir" && sha256sum -- "$fixture")
    done
    echo 'UIKIT_TRAIT_ARTIFACTS_RETAINED count=2 runtime=not-run'
fi

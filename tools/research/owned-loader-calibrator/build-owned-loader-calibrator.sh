#!/usr/bin/env bash
# Build only; no device operations, signing, environment loader overrides,
# app modification, system-identity replacement or runtime injection.
set -euo pipefail
export LC_ALL=C
: "${THEOS:?Set THEOS to the authorized legacy toolchain}"
here=$(cd "$(dirname "$0")" && pwd -P)
requested=${1:?Supply unused private output directory (existing parent)}
optional=${2:-}
if (( $# > 2 )) || [[ -n "$optional" && "$optional" != --include-missing-export-only ]]; then
    echo 'Usage: build-owned-loader-calibrator.sh OUT [--include-missing-export-only]' >&2; exit 2
fi
repo=$(cd "$here/../../.." && pwd -P)
parent=$(realpath -e -- "$(dirname -- "$requested")")
out="$parent/$(basename -- "$requested")"
case "$out/" in "$repo/"*) echo 'Output must be outside checkout' >&2; exit 2 ;; esac
sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
compiler="$THEOS/toolchain/linux/iphone/bin/clang"
linker="$THEOS/toolchain/linux/iphone/bin/ld64.lld"
[[ -d "$sdk" && -x "$compiler" && -x "$linker" ]] || { echo 'Missing authorized legacy SDK/compiler/linker' >&2; exit 2; }
for command in llvm-objdump llvm-nm sha256sum; do command -v "$command" >/dev/null || { echo "Missing host build tool: $command" >&2; exit 2; }; done
# Only the host compiler/linker process uses Theos's support-library path.
# No environment variable is provided to any target runtime by this script.
export LD_LIBRARY_PATH="$THEOS/compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
umask 077
mkdir -m 700 -- "$out" # exclusive, no reuse of prior evidence
mkdir "$out/artifacts" "$out/evidence" "$out/cases"
name='libOmniKitOwnerLoaderCalibrator_7cb3a1de.dylib'
id="@rpath/$name"
a="$out/artifacts"
e="$out/evidence"
s="$here/src"
sha256sum "$s/"{Client.c,Good.c,MissingExport.c,good-exports.txt,missing-exports.txt} > "$e/source-sha256.txt"
for src in Client Good MissingExport; do
    "$compiler" -target arm64-apple-ios16.0 -isysroot "$sdk" -Wall -Wextra -Werror -O0 -c "$s/$src.c" -o "$a/$src.o"
done
link=(-arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk")
for flavor in Good MissingExport; do
    if [[ "$flavor" == Good ]]; then exports="$s/good-exports.txt"; else exports="$s/missing-exports.txt"; fi
    "$linker" "${link[@]}" -dylib -install_name "$id" -compatibility_version 1.0 -current_version 1.0 \
        -exported_symbols_list "$exports" "$a/$flavor.o" -lSystem -o "$a/$flavor.arm64.unsigned"
    llvm-objdump --macho --dylib-id "$a/$flavor.arm64.unsigned" > "$e/$flavor.id"
    grep -Fxq "$id" "$e/$flavor.id"
    llvm-objdump --macho --private-header "$a/$flavor.arm64.unsigned" > "$e/$flavor.header"
    grep -q 'ARM64.*DYLIB.*NOUNDEFS.*TWOLEVEL' "$e/$flavor.header"
    llvm-objdump --macho --dylibs-used "$a/$flavor.arm64.unsigned" > "$e/$flavor.dependencies"
    awk '/compatibility version/ {print $1}' "$e/$flavor.dependencies" | sort > "$e/$flavor.loads"
    printf '%s\n' "$id" /usr/lib/libSystem.B.dylib | sort > "$e/$flavor.expected-loads"
    diff -u "$e/$flavor.expected-loads" "$e/$flavor.loads"
    llvm-nm -gjU "$a/$flavor.arm64.unsigned" | sort > "$e/$flavor.exports"
    diff -u "$exports" "$e/$flavor.exports"
done
# Link the client exactly once, with its strong import bound to the GOOD
# uniquely named OWN provider. All scenario copies are the SAME client bytes.
client="$a/Client.arm64.unsigned"
"$linker" "${link[@]}" "$a/Client.o" "$a/Good.arm64.unsigned" -lSystem \
    -rpath @executable_path/primary -rpath @executable_path/fallback -o "$client"
llvm-objdump --macho --private-header "$client" > "$e/client-header"
grep -q 'ARM64.*EXECUTE.*NOUNDEFS.*TWOLEVEL.*PIE' "$e/client-header"
llvm-objdump --macho --private-headers "$client" > "$e/client-load-commands"
llvm-objdump --macho --dylibs-used "$client" > "$e/client-dependencies"
awk '/compatibility version/ {print $1}' "$e/client-dependencies" | sort > "$e/client-loads"
printf '%s\n' "$id" /usr/lib/libSystem.B.dylib | sort > "$e/client-expected-loads"
diff -u "$e/client-expected-loads" "$e/client-loads"
grep -A2 'cmd LC_RPATH' "$e/client-load-commands" | awk '/path @executable_path\// {print $2}' > "$e/client-rpaths"
printf '%s\n' @executable_path/primary @executable_path/fallback > "$e/expected-rpaths"
diff -u "$e/expected-rpaths" "$e/client-rpaths"
[[ "$(grep -c 'cmd LC_RPATH' "$e/client-load-commands")" -eq 2 ]]
llvm-nm -um "$client" > "$e/client-imports"
grep -F 'external _omni_owner_loader_7cb3a1de_required (from libOmniKitOwnerLoaderCalibrator_7cb3a1de)' "$e/client-imports"
if grep -Fq 'weak external _omni_owner_loader_7cb3a1de_required' "$e/client-imports"; then
    echo 'Unexpected weak required import' >&2; exit 1
fi
llvm-objdump --macho --bind "$client" > "$e/client-nonlazy-bind"
llvm-objdump --macho --lazy-bind "$client" > "$e/client-lazy-bind"
# Verify exactly one strong non-lazy data pointer to the own provider.
awk '$1 == "__DATA" && $2 == "__data" && $4 == "pointer" && $6 == "libOmniKitOwnerLoaderCalibrator_7cb3a1de" && $7 == "_omni_owner_loader_7cb3a1de_required" {n++} END {exit n != 1}' "$e/client-nonlazy-bind"
[[ "$(grep -Fc '_omni_owner_loader_7cb3a1de_required' "$e/client-nonlazy-bind")" -eq 1 ]]
if grep -Fq '_omni_owner_loader_7cb3a1de_required' "$e/client-lazy-bind"; then
    echo 'Unexpected lazy required import' >&2; exit 1
fi
sha256sum -c "$e/source-sha256.txt"
# Four owner-only fresh scenario directories; no symlinks or environment
# variables. All clients identical; only presence/version of our OWN
# provider at the two normal named rpath locations differs.
for scenario in good-primary missing-image good-fallback missing-export; do
    dir="$out/cases/$scenario"
    mkdir -p "$dir/primary" "$dir/fallback"
    cp "$client" "$dir/Client.arm64.unsigned"
    case "$scenario" in
      good-primary) cp "$a/Good.arm64.unsigned" "$dir/primary/$name" ;;
      missing-image) : ;;
      good-fallback) cp "$a/Good.arm64.unsigned" "$dir/fallback/$name" ;;
      missing-export)
        cp "$a/MissingExport.arm64.unsigned" "$dir/primary/$name"
        cp "$a/Good.arm64.unsigned" "$dir/fallback/$name" ;;
    esac
    cmp "$client" "$dir/Client.arm64.unsigned"
done
# Optional discriminator for a future unexpected positive fallback result;
# copied from the exact same artifacts, never part of the four default cases.
if [[ "$optional" == --include-missing-export-only ]]; then
    dir="$out/cases/missing-export-only"
    mkdir -p "$dir/primary" "$dir/fallback"
    cp "$client" "$dir/Client.arm64.unsigned"
    cp "$a/MissingExport.arm64.unsigned" "$dir/primary/$name"
    cmp "$client" "$dir/Client.arm64.unsigned"
fi
(cd "$out"; sha256sum artifacts/{Client,Good,MissingExport}.arm64.unsigned; find cases -type f -print0 | sort -z | xargs -0 sha256sum) > "$out/unsigned-sha256.txt"
(cd "$out"; sha256sum -c unsigned-sha256.txt)
echo 'OWNED_LOADER_CALIBRATOR_HOST_LINK_PASS strong=nonlazy twolevel=true own-id=true rpaths=primary,fallback runtime=not-run'

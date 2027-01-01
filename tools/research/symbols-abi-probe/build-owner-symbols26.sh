#!/usr/bin/env bash
# Build the owned Symbols adapter and variable-color client; never run either.
set -euo pipefail
export LC_ALL=C
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
repo=$(cd -- "$here/../../.." && pwd -P)
usage() {
    echo 'Usage: build-owner-symbols26.sh SDK RESOURCE_DIR SWIFTC LD64_LLD NEW_OUTPUT_DIR [LLVM_NM]'
    echo 'Existing authorized iOS SDK 26.5 and Swift 6.4.4 required; build only.'
}
fail() { echo "$*" >&2; exit 2; }
if [[ ${1:-} == --help ]]; then usage; exit 0; fi
if (( $# < 5 || $# > 6 )); then usage >&2; exit 2; fi
[[ -f "$1/SDKSettings.json" && -d "$1/usr/lib/swift" ]] || fail 'Missing existing authorized iOS SDK.'
[[ -d "$2" ]] || fail 'Missing existing Swift resource directory.'
sdk=$(cd -- "$1" && pwd -P)
resources=$(cd -- "$2" && pwd -P)
resolve_tool() {
    local tool
    tool=$(command -v -- "$1") || fail "Missing executable: $1"
    [[ -f "$tool" && -x "$tool" ]] || fail "Not an executable file: $1"
    printf '%s/%s\n' "$(cd -- "$(dirname -- "$tool")" && pwd -P)" "$(basename -- "$tool")"
}
swiftc=$(resolve_tool "$3")
ld64=$(resolve_tool "$4")
nm=$(resolve_tool "${6:-llvm-nm}")
command -v python3 >/dev/null || fail 'Missing python3.'
command -v sha256sum >/dev/null || fail 'Missing sha256sum.'
sdk_version=$(python3 - "$sdk/SDKSettings.json" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as settings:
    version = json.load(settings).get("Version")
if version != "26.5":
    sys.exit("Select the existing iOS 26.5 SDK for this owner fixture.")
print(version)
PY
)
compiler_version=$("$swiftc" --version)
grep -Eq '(^|[[:space:]])Swift version 6\.4\.4([[:space:]]|$)' <<<"$compiler_version" \
    || fail 'Select Swift 6.4.4 for this owner fixture.'
ld_version=$("$ld64" --version)
nm_version=$("$nm" --version)
provider_src=Tweaks/Compatibility/Symbols/Symbols.swift
client_src=tools/research/symbols-abi-probe/variable-color-contract.swift
[[ -f "$repo/$provider_src" && -f "$repo/$client_src" ]] || fail 'Missing owned fixture source.'
out_parent=$(cd -- "$(dirname -- "$5")" && pwd -P)
out="$out_parent/$(basename -- "$5")"
case "$out/" in
    "$repo/"*|"$sdk/"*|"$resources/"*) fail 'Output must be outside the checkout, SDK and resource directory.' ;;
esac
[[ ! -e "$out" && ! -L "$out" ]] || fail 'Output directory must not already exist.'

umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -- "$work/tmp" "$work/module-cache"
export TMPDIR="$work/tmp"
export CLANG_MODULE_CACHE_PATH="$work/module-cache"
mkdir -m 700 -- "$out"
printf '%s\n' "$sdk_version" > "$out/sdk.version"
printf '%s\n' "$compiler_version" > "$out/compiler.version"
printf '%s\n' "$ld_version" > "$out/linker.version"
printf '%s\n' "$nm_version" > "$out/nm.version"
(cd -- "$repo"; sha256sum "$provider_src" "$client_src") > "$out/sources.sha256"
common=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$resources"
        -module-cache-path "$work/module-cache" -swift-version 5)
provider_flags=(-parse-as-library -enable-library-evolution -module-name Symbols)
link_flags=(-arch arm64 -platform_version ios 16.0 26.5)
lib="$out/libOmniKitOwnerSymbols26.dylib"
client="$out/OwnerSymbolsContract.arm64.unsigned"

"$swiftc" "${common[@]}" "${provider_flags[@]}" -emit-object "$repo/$provider_src" -o "$work/Symbols.o"
"$ld64" "${link_flags[@]}" -dylib -install_name @rpath/libOmniKitOwnerSymbols26.dylib \
    -compatibility_version 1.0 -current_version 1.0 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
    "$work/Symbols.o" -lswiftCore -lSystem -o "$lib" 2>&1 | tee "$out/provider-link.log"
"$swiftc" "${common[@]}" "${provider_flags[@]}" -emit-module \
    -emit-module-path "$work/Symbols.swiftmodule" "$repo/$provider_src"
"$swiftc" "${common[@]}" -I "$work" -O -module-name OwnerSymbolsContract \
    -emit-object "$repo/$client_src" -o "$work/OwnerSymbolsContract.o"
"$ld64" "${link_flags[@]}" -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
    "$work/OwnerSymbolsContract.o" "$lib" -rpath @executable_path \
    -lswiftCore -lSystem -o "$client" 2>&1 | tee "$out/client-link.log"

# Independently audit the actual binary headers without loading either binary.
python3 -B "$here/verify-owner-symbols.py" "$lib" "$client" > "$out/metadata.json"
"$nm" -gjU "$lib" | sort -u > "$out/exports.txt"
# Exact sorted export-list digest from the historical owner build of this source.
expected_exports=b333e3bf01a61dcd74e03777c8580e7c67e5baf77a6e2981b7c3f7f2d5bb4a1d
actual_exports=$(sha256sum "$out/exports.txt" | awk '{print $1}')
[[ "$actual_exports" == "$expected_exports" ]] || fail 'Owner provider export set differs from historical build.'
"$nm" -uj "$work/OwnerSymbolsContract.o" | sort -u > "$out/client-object.imports"
"$nm" -um "$client" > "$out/client.bindings"
awk '/\(undefined\) external .* \(from libOmniKitOwnerSymbols26(\.dylib)?\)$/ {print $(NF-2)}' \
    "$out/client.bindings" | sort -u > "$out/owner-bindings.txt"
grep -E '^_\$s7Symbols' "$out/client-object.imports" > "$out/symbols-object-imports.txt"
grep -Fq 'VariableColorSymbolEffect' "$out/owner-bindings.txt" || fail 'No variable-color provider binding.'
# Exactly the 18 strong owner imports observed in the historical client.
expected_bindings=7ccc7764a092a23b01f642242ef1a2bf3656e3ee384febf927491fc47d195ad4
actual_bindings=$(sha256sum "$out/owner-bindings.txt" | awk '{print $1}')
[[ "$actual_bindings" == "$expected_bindings" ]] || fail 'Owner client binding set differs from historical build.'
comm -23 "$out/symbols-object-imports.txt" "$out/owner-bindings.txt" > "$out/unbound.txt"
comm -23 "$out/owner-bindings.txt" "$out/exports.txt" > "$out/unexported.txt"
[[ ! -s "$out/unbound.txt" && ! -s "$out/unexported.txt" ]] || fail 'Owner import/export binding mismatch.'

(cd -- "$out"; sha256sum "$(basename -- "$lib")" "$(basename -- "$client")" \
    metadata.json exports.txt client-object.imports client.bindings owner-bindings.txt \
    symbols-object-imports.txt unbound.txt unexported.txt sources.sha256 ./*.version ./*-link.log) > "$out/artifacts.sha256"
printf '%s\n' 'BUILD_ONLY_PASS: two owner artifacts, static linkage checks only; no signing, installation, or runtime.' \
    | tee "$out/result.txt"

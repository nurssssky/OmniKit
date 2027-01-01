#!/usr/bin/env bash
# Compile existing owner fixtures against an explicitly supplied modern SDK.
set -euo pipefail
export LC_ALL=C

usage() {
    echo 'Usage: compile-owner-sdk-imports.sh SDK RESOURCE_DIR SWIFTC NEW_OUTPUT_DIR [LLVM_NM] [LLVM_OBJDUMP]'
    echo 'Requires existing authorized iOS SDK 26.5 and Swift 6.4.4; compile only, no link or device.'
}
fail() { echo "$*" >&2; exit 2; }
if [[ ${1:-} == --help ]]; then usage; exit 0; fi
if (( $# < 4 || $# > 6 )); then usage >&2; exit 2; fi

repo=$(cd -- "$(dirname -- "$0")/../.." && pwd -P)
[[ -f "$1/SDKSettings.json" ]] || fail 'Missing existing authorized iOS SDK (SDKSettings.json).'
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
nm=$(resolve_tool "${5:-llvm-nm}")
objdump=$(resolve_tool "${6:-llvm-objdump}")
command -v python3 >/dev/null || fail 'Missing python3.'
command -v sha256sum >/dev/null || fail 'Missing sha256sum.'
sdk_version=$(python3 - "$sdk/SDKSettings.json" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as settings:
    version = json.load(settings).get("Version")
if version != "26.5":
    sys.exit("Select the existing iOS 26.5 SDK for this reproducible import check.")
print(version)
PY
)
compiler_version=$("$swiftc" --version)
grep -Eq '(^|[[:space:]])Swift version 6\.4\.4([[:space:]]|$)' <<<"$compiler_version" \
    || fail 'Select Swift 6.4.4 for this reproducible import check.'
nm_version=$("$nm" --version)
objdump_version=$("$objdump" --version)

symbol_sources=(
    tools/research/symbols-abi-probe/effects.swift
    tools/research/symbols-abi-probe/transition.swift
)
fixture_sources=(
    tests/swiftui/TextRendererClient.swift
    tests/swiftui/TextBaselinePublicClient.swift
    tests/swiftui/ScrollClient.swift
    tests/swiftui/GestureClient.swift
    tests/swiftui/KeyPressClient.swift
    tests/swiftui/MeshClient.swift
)
clock_source=tests/swiftui/AnimationClock.swift
for src in "${symbol_sources[@]}" "${fixture_sources[@]}" "$clock_source"; do
    [[ -f "$repo/$src" ]] || fail "Missing owned source: $src"
done

out_parent=$(cd -- "$(dirname -- "$4")" && pwd -P)
out="$out_parent/$(basename -- "$4")"
case "$out/" in
    "$repo/"*|"$sdk/"*|"$resources/"*) fail 'Output must be outside the checkout, SDK and resource directory.' ;;
esac
[[ ! -e "$out" && ! -L "$out" ]] || fail 'Output directory must not already exist.'
umask 077
# The SDK/cache must not be copied into the output or checked into the repo.
# Keep compiler-created modules in a unique temporary directory and remove it.
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -- "$work/tmp" "$work/module-cache"
export TMPDIR="$work/tmp"
export CLANG_MODULE_CACHE_PATH="$work/module-cache"
mkdir -m 700 -- "$out"

printf '%s\n' "$compiler_version" > "$out/compiler.version"
printf '%s\n' "$sdk_version" > "$out/sdk.version"
printf '%s\n' "$nm_version" > "$out/nm.version"
printf '%s\n' "$objdump_version" > "$out/objdump.version"
(
    cd -- "$repo"
    sha256sum "${symbol_sources[@]}" "${fixture_sources[@]}" "$clock_source"
) > "$out/sources.sha256"
namespace="$out/OwnerClientNamespace.swift"
cat > "$namespace" <<'SWIFT'
// Owner compile-only namespace for independent SDK import checks.
struct SwiftUIClient {}
SWIFT

common=(-target arm64-apple-ios18.0 -sdk "$sdk" -resource-dir "$resources"
        -module-cache-path "$work/module-cache" -swift-version 5)
check_object() {
    local name=$1 object="$out/$1.o"
    # Check the object is ARM64 Mach-O, rather than a host object or executable.
    python3 - "$object" <<'PY'
import struct
import sys
with open(sys.argv[1], "rb") as obj:
    header = obj.read(16)
if len(header) != 16:
    sys.exit("Truncated object header")
magic, cpu, subtype, kind = struct.unpack("<4I", header)
if (magic, cpu, kind) != (0xfeedfacf, 0x0100000c, 1):
    sys.exit("Expected an ARM64 Mach-O relocatable object")
PY
    "$objdump" --macho --private-headers "$object" | grep -A5 LC_BUILD_VERSION > "$out/$name.platform"
    awk -v sdk="$sdk_version" '
        $1=="cmd" && $2=="LC_BUILD_VERSION" {build++}
        $1=="platform" && $2=="ios" {platform++}
        $1=="minos" && $2=="18.0" {minimum++}
        $1=="sdk" && $2==sdk {version++}
        END {exit !(build==1 && platform==1 && minimum==1 && version==1)}
    ' "$out/$name.platform" || fail "Unexpected build version for $name"
    "$nm" -uj "$object" | sort -u > "$out/$name.imports"
    [[ -s "$out/$name.imports" ]] || fail "No undefined imports reported for $name"
    echo "COMPILED $name (ARM64 iOS 18.0 / SDK $sdk_version)"
}
compile_symbol() {
    local name=$1 source=$2
    "$swiftc" "${common[@]}" -O -module-name "$name" -emit-object "$repo/$source" -o "$out/$name.o"
    check_object "$name"
}
compile_fixture() {
    local name=$1 source=$2
    shift 2
    "$swiftc" "${common[@]}" -parse-as-library -Onone -whole-module-optimization \
        -module-name "$name" -emit-object "$namespace" "$repo/$source" "$@" -o "$out/$name.o"
    check_object "$name"
}

compile_symbol OwnerSymbolsEffects "${symbol_sources[0]}"
compile_symbol OwnerSymbolsTransition "${symbol_sources[1]}"
compile_fixture OwnerTextRenderer "${fixture_sources[0]}"
compile_fixture OwnerTextBaseline "${fixture_sources[1]}"
compile_fixture OwnerScroll "${fixture_sources[2]}"
compile_fixture OwnerGesture "${fixture_sources[3]}"
compile_fixture OwnerKeyPress "${fixture_sources[4]}" "$repo/$clock_source"
compile_fixture OwnerMesh "${fixture_sources[5]}"
(
    cd -- "$out"
    sha256sum OwnerClientNamespace.swift Owner*.o Owner*.platform Owner*.imports
) > "$out/artifacts.sha256"
printf '%s\n' 'COMPILE_ONLY_PASS: 8 owner objects; no link, signature, installation, or runtime check.' \
    | tee "$out/result.txt"

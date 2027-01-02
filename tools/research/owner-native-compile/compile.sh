#!/bin/bash
# Compile owner sources with the official installed Xcode SDK. No linking, execution,
# signing, simulator, device, SDK download, SDK copy or SDK artefact.
set -euo pipefail
export LC_ALL=C
repo=$(cd -- "$(dirname -- "$0")/../../.." && pwd -P)
expected=${1:?Usage: compile.sh SDK_VERSION NEW_REPORT_DIRECTORY}
case "$expected" in 18.5|26.5) ;; *) echo 'Unreviewed SDK version' >&2; exit 2;; esac
out_parent=$(cd -- "$(dirname -- "${2:?Missing report directory}")" && pwd -P)
out="$out_parent/$(basename -- "$2")"
[[ ! -e "$out" && ! -L "$out" ]] || { echo 'Report directory already exists' >&2; exit 2; }
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
sdk_version=$(xcrun --sdk iphoneos --show-sdk-version)
[[ "$sdk_version" == "$expected" ]] || { echo "Expected iOS $expected, found $sdk_version" >&2; exit 2; }
case "$out/" in "$repo/"*|"$sdk/"*) echo 'Report must be outside source checkout and SDK' >&2; exit 2;; esac
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -m 700 -- "$out" "$work/cache" "$work/provider"
printf '%s\n' "$sdk_version" > "$out/sdk.version"
xcrun --sdk iphoneos swiftc --version > "$out/compiler.version"
printf 'name\tminos\tstatus\n' > "$out/summary.tsv"
printf 'struct SwiftUIClient {}\n' > "$work/OwnerClientNamespace.swift"
failures=0
common=(-sdk "$sdk" -swift-version 5 -module-cache-path "$work/cache")
report_rangeset_references() {
    # Darwin nm distinguishes undefined weak external and external symbols.
    # See swiftlang/llvm-project llvm/tools/llvm-nm/llvm-nm.cpp, darwinPrintSymbol().
    # This is an object-level classification, not a linked or runtime guarantee.
    # Cross-check the separate complete plain-name inventory before saying absent.
    # Only the two allowlisted symbol names and their status leave this function.
    python3 - "$1" "$out/OwnerRangeSetProvider.imports" > "$out/OwnerRangeSetProvider.references.tsv" <<'PY'
import re
import subprocess
import sys
from pathlib import Path

symbols = (
    "_swift_coroFrameAlloc",
    "_swift_getTypeByMangledNameInContextInMetadataState",
)
line_pattern = re.compile(
    r"\s*\(undefined(?: \[lazy bound\])?\) "
    r"(?:\[referenced dynamically\] )?"
    r"(weak external|external) "
    r"(?:\[no dead strip\] )?"
    r"(\S+)\s*"
)
try:
    imports = set(Path(sys.argv[2]).read_text(encoding="utf-8").splitlines())
    details = subprocess.run(
        ["xcrun", "nm", "-m", "-u", sys.argv[1]],
        capture_output=True, check=True, encoding="utf-8",
    )
    if details.stderr.strip():
        raise ValueError("unexpected nm diagnostic")
    seen = set()
    states = {}
    for line in details.stdout.splitlines():
        if not line.strip():
            continue
        match = line_pattern.fullmatch(line)
        if not match:
            raise ValueError("unrecognized undefined symbol record")
        binding, symbol = match.groups()
        seen.add(symbol)
        if symbol in symbols:
            if symbol in states:
                raise ValueError("duplicate requested symbol record")
            states[symbol] = "weak" if binding == "weak external" else "strong"
    if seen != imports:
        raise ValueError("inconsistent name inventory")
    states = {symbol: states.get(symbol, "absent") for symbol in symbols}
except (OSError, ValueError, subprocess.CalledProcessError):
    states = dict.fromkeys(symbols, "unknown")

print("symbol\tbinding")
for symbol in symbols:
    print(f"{symbol}\t{states[symbol]}")
if "unknown" in states.values():
    raise SystemExit("RangeSet undefined reference classification unavailable")
PY
}
compile_object() {
    local name=$1 minimum=$2
    shift 2
    local object="$work/$name.o"
    if xcrun --sdk iphoneos swiftc "${common[@]}" -target "arm64-apple-ios$minimum" "$@" -emit-object -o "$object"; then
        if python3 - "$object" <<'PY'
import struct,sys
with open(sys.argv[1], 'rb') as f:
    header=f.read(16)
if len(header) != 16 or struct.unpack('<4I',header)[0:2] != (0xfeedfacf,0x0100000c) or struct.unpack('<4I',header)[3] != 1:
    raise SystemExit('Expected ARM64 Mach-O relocatable object')
PY
        then
            if xcrun vtool -show-build "$object" > "$out/$name.platform" &&
                awk -v minimum="$minimum" -v sdk="$sdk_version" '
                    $1=="platform" && $2=="IOS" {platform=1}
                    $1=="minos" && $2==minimum {target=1}
                    $1=="sdk" && $2==sdk {version=1}
                    END {exit !(platform && target && version)}' "$out/$name.platform" &&
                xcrun nm -uj "$object" | sort -u > "$out/$name.imports" &&
                xcrun nm -gjU "$object" | sort -u > "$out/$name.defined" &&
                { [[ "$name" != OwnerRangeSetProvider ]] || report_rangeset_references "$object"; }; then
                printf '%s\t%s\tPASS\n' "$name" "$minimum" | tee -a "$out/summary.tsv"
                return 0
            fi
        fi
    fi
    printf '%s\t%s\tFAIL\n' "$name" "$minimum" | tee -a "$out/summary.tsv"
    failures=$((failures+1))
    return 0
}
cd -- "$repo"
compile_object OwnerSymbolsEffects 18.0 -O -module-name OwnerSymbolsEffects tools/research/symbols-abi-probe/effects.swift
compile_object OwnerSymbolsTransition 18.0 -O -module-name OwnerSymbolsTransition tools/research/symbols-abi-probe/transition.swift
fixture() {
    local name=$1 source=$2
    shift 2
    compile_object "$name" 18.0 -parse-as-library -Onone -whole-module-optimization -module-name "$name" \
        "$work/OwnerClientNamespace.swift" "$source" "$@"
}
fixture OwnerTextRenderer tests/swiftui/TextRendererClient.swift
fixture OwnerTextBaseline tests/swiftui/TextBaselinePublicClient.swift
fixture OwnerScroll tests/swiftui/ScrollClient.swift
fixture OwnerGesture tests/swiftui/GestureClient.swift
fixture OwnerKeyPress tests/swiftui/KeyPressClient.swift tests/swiftui/AnimationClock.swift
fixture OwnerMesh tests/swiftui/MeshClient.swift
src=Tweaks/Compatibility/Symbols/Symbols.swift
provider=(-parse-as-library -enable-library-evolution -module-name Symbols)
compile_object OwnerSymbolsProvider 16.0 "${provider[@]}" "$src"
# A distinct local module type-checks the owner's contract against our declarations,
# without creating a dylib or executable. Never export the module or cache.
if xcrun --sdk iphoneos swiftc "${common[@]}" -target arm64-apple-ios16.0 "${provider[@]}" \
    -emit-module -emit-module-path "$work/provider/Symbols.swiftmodule" "$src"; then
    compile_object OwnerSymbolsContract 16.0 -I "$work/provider" -O -module-name OwnerSymbolsContract \
        tools/research/symbols-abi-probe/variable-color-contract.swift
else
    printf 'OwnerSymbolsContract\t16.0\tFAIL (own module)\n' | tee -a "$out/summary.tsv"
    failures=$((failures+1))
fi
# Compile actual pure provider sources under unique module names. These are
# source/type-check gates against the installed SDK, not a legacy package
# build or a claim that the system's ABI names/witnesses match.
compile_object OwnerRangeSetProvider 16.0 -parse-as-library -O -enable-library-evolution \
    -module-name OmniKitOwnerRangeSetProvider Tweaks/Compatibility/SwiftCore/RangeSet.swift
compile_object OwnerJSONConfigurationProvider 16.0 -parse-as-library -O -enable-library-evolution \
    -module-name OmniKitOwnerJSONConfigurationProvider Tweaks/Compatibility/Foundation/JSONDecoderConfiguration.swift
compile_object OwnerUnitCurveProvider 16.0 -parse-as-library -O -enable-library-evolution \
    -module-name OwnerUnitCurveProvider Tweaks/Compatibility/SwiftUI/UnitCurve.swift
compile_object OwnerSpringProvider 16.0 -parse-as-library -O -enable-library-evolution \
    -module-name OwnerSpringProvider Tweaks/Compatibility/SwiftUI/Spring.swift
compile_object OwnerKeyframeMathProvider 16.0 -parse-as-library -O -enable-library-evolution \
    -whole-module-optimization -module-name OwnerKeyframeMathProvider \
    Tweaks/Compatibility/SwiftUI/UnitCurve.swift Tweaks/Compatibility/SwiftUI/Spring.swift \
    Tweaks/Compatibility/SwiftUI/KeyframeTimeline.swift Tweaks/Compatibility/SwiftUI/Keyframes.swift \
    Tweaks/Compatibility/SwiftUI/KeyframeBuilders.swift

if (( failures != 0 )); then
    echo "COMPILE_ONLY_FAIL failures=$failures (no runtime test)"
    exit 1
fi
echo 'COMPILE_ONLY_PASS: 15 owner objects; no link, signature, device or runtime test.'

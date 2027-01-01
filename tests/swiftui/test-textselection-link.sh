#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility"
libraries=${1:?Supply the existing staged Core and TextSelection libraries directory}
if (( $# > 2 )); then
    echo 'Usage: test-textselection-link.sh <staged-libraries> [new-output-directory]' >&2
    exit 2
fi
libraries=$(cd -- "$libraries" && pwd -P)
retained=
# Optional retention never reuses or overwrites a previous artifact, even an
# empty directory, regular file, symlink or hardlink. Check before compiling.
if (( $# == 2 )); then
    [[ -n "$2" ]] || { echo 'Output directory must not be empty' >&2; exit 2; }
    repo=$(cd "$here/../.." && pwd -P)
    parent=$(realpath -e -- "$(dirname -- "$2")")
    [[ -d "$parent" ]] || { echo 'Output parent must be an existing directory' >&2; exit 2; }
    retained="$parent/$(basename -- "$2")"
    if [[ -e "$retained" || -L "$retained" ]]; then
        echo 'Output directory must not exist; choose a fresh path' >&2
        exit 2
    fi
    case "$retained/" in
        "$repo/"*|"$libraries/"*) echo 'Output must be outside checkout and staged libraries' >&2; exit 2 ;;
    esac
fi
: "${THEOS:?Set THEOS to the Linux Theos installation}"
sdk="${SDK:-$THEOS/sdks/iPhoneOS16.5.sdk}"
toolchain="$THEOS/toolchain/linux/iphone"
compiler="$toolchain/bin/swiftc"
darwin_bundle="${OMNIKIT_DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
ld="${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}"
core="$libraries/libOmniKitSwiftCore.dylib"
companion="$libraries/libOmniKitSwiftUITextSelection.dylib"
[[ -f "$core" && -f "$companion" ]] || {
    echo 'Staged explicitly gated Core and TextSelection libraries are both required' >&2
    exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [[ -n "$retained" ]]; then
    # Link against exact staged bytes kept in this private work directory.
    # This guarantees the retained dylibs are precisely the link inputs.
    (cd "$libraries"; sha256sum libOmniKitSwiftCore.dylib libOmniKitSwiftUITextSelection.dylib) > "$work/provider-sha256.txt"
    cp -- "$core" "$companion" "$work/"
    (cd "$work"; sha256sum -c provider-sha256.txt)
    core="$work/libOmniKitSwiftCore.dylib"
    companion="$work/libOmniKitSwiftUITextSelection.dylib"
    for lib in "$core" "$companion"; do
        # The isolated runtime may use only the two own ordinary install
        # identities. Never retain a system identity override.
        llvm-objdump --macho --dylib-id "$lib" > "$work/dylib-id"
        name=$(basename -- "$lib")
        grep -Fxq "@rpath/$name" "$work/dylib-id"
        llvm-objdump --macho --private-header "$lib" > "$work/dylib-header"
        grep -q 'ARM64.*DYLIB.*NOUNDEFS.*TWOLEVEL.*NO_REEXPORTED_DYLIBS' "$work/dylib-header"
        llvm-objdump --macho --private-headers "$lib" > "$work/dylib-load-commands"
        if grep -Eq 'cmd LC_(RPATH|REEXPORT_DYLIB|LOAD_UPWARD_DYLIB|LAZY_LOAD_DYLIB|LOAD_WEAK_DYLIB)' "$work/dylib-load-commands"; then
            echo 'Unexpected nonordinary retained provider load command' >&2
            exit 1
        fi
        llvm-objdump --macho --dylibs-used "$lib" | awk '/compatibility version/ {print $1}' | sort > "$work/dylib-loads"
        { printf '%s\n' "@rpath/$name" /usr/lib/swift/libswiftCore.dylib /usr/lib/swift/libswiftDarwin.dylib /usr/lib/libSystem.B.dylib
          if [[ "$lib" == "$companion" ]]; then printf '%s\n' '@rpath/libOmniKitSwiftCore.dylib'; fi
        } | sort > "$work/dylib-expected-loads"
        diff -u "$work/dylib-expected-loads" "$work/dylib-loads"
    done
fi
common=(-target arm64-apple-ios16.0 -sdk "$sdk" -resource-dir "$toolchain/lib/swift"
        -module-cache-path "$work/cache" -parse-as-library -swift-version 5)

# Only compile declaration modules and a fresh client object. Link against
# the already-built independent libraries, not extra adapter objects.
"$compiler" "${common[@]}" -enable-library-evolution -module-name OmniKitRangeSetTypes \
    -Xfrontend -module-abi-name -Xfrontend Swift -emit-module \
    -emit-module-path "$work/OmniKitRangeSetTypes.swiftmodule" "$source_dir/SwiftCore/RangeSet.swift"
"$compiler" "${common[@]}" -enable-library-evolution -I "$work" -module-name OmniKitTextSelectionTypes \
    -Xfrontend -module-abi-name -Xfrontend SwiftUI -emit-module \
    -emit-module-path "$work/OmniKitTextSelectionTypes.swiftmodule" \
    "$source_dir/SwiftUI/TextSelection/TextSelection.swift"
"$compiler" "${common[@]}" -I "$work" -Onone -whole-module-optimization -module-name TextSelectionValueClient \
    -c "$here/TextSelectionValueClient.swift" -o "$work/Client.o"
"$ld" -arch arm64 -platform_version ios 16.0 16.5 -syslibroot "$sdk" -L"$sdk/usr/lib/swift" \
    -ignore_auto_link "$work/Client.o" "$companion" "$core" \
    -lswiftCore -lswiftDarwin -lSystem -rpath @executable_path -o "$work/Client"

llvm-nm -uj "$work/Client.o" | sort -u > "$work/imports"
grep -E '^_\$s7SwiftUI(13TextSelectionV|21TextSelectionAffinityO)' "$work/imports" > "$work/selection-imports"
grep '^_\$ss8RangeSet' "$work/imports" > "$work/core-imports"
diff -u "$source_dir/SwiftUI/TextSelection/exports.txt" "$work/selection-imports"
llvm-nm -gjU "$companion" | sort > "$work/exports"
diff -u "$source_dir/SwiftUI/TextSelection/exports.txt" "$work/exports"

llvm-nm -um "$work/Client" | awk '/\(from libOmniKitSwiftUITextSelection\)/ {print $(NF-2)}' \
    | sort -u > "$work/selection-bound"
diff -u "$work/selection-imports" "$work/selection-bound"
llvm-nm -um "$work/Client" | awk '/\(from libOmniKitSwiftCore\)/ {print $(NF-2)}' \
    | sort -u > "$work/core-bound"
diff -u "$work/core-imports" "$work/core-bound"
if [[ -n "$retained" ]]; then
    llvm-objdump --macho --private-header "$work/Client" > "$work/client-header"
    grep -q 'ARM64.*EXECUTE.*NOUNDEFS.*TWOLEVEL.*PIE' "$work/client-header"
    llvm-objdump --macho --private-headers "$work/Client" > "$work/client-load-commands"
    [[ "$(grep -c 'cmd LC_RPATH' "$work/client-load-commands")" -eq 1 ]]
    grep -A2 'cmd LC_RPATH' "$work/client-load-commands" | grep -q 'path @executable_path (offset '
    (cd "$libraries"; sha256sum -c "$work/provider-sha256.txt")
    (cd "$work"; sha256sum -c provider-sha256.txt)
    # Reserve the unused destination only after all compile/link checks pass.
    # Exclusive directory + file creation also rejects late collisions.
    python3 - "$work" "$retained" <<'PYTHON'
import hashlib
import os
import sys
from pathlib import Path

work, output = map(Path, sys.argv[1:])
output.mkdir(mode=0o700)  # Deliberately no parents=True or exist_ok=True.
files = (
    ("Client", "TextSelectionValueClient.arm64.unsigned", 0o700),
    ("libOmniKitSwiftCore.dylib", "libOmniKitSwiftCore.dylib", 0o600),
    ("libOmniKitSwiftUITextSelection.dylib", "libOmniKitSwiftUITextSelection.dylib", 0o600),
)
directory = os.open(output, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
try:
    # Each file is newly created; never follow or replace an existing link.
    def create(name, mode):
        return os.fdopen(os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode,
                                 dir_fd=directory), "wb")

    manifest = []
    for source, name, mode in files:
        with (work / source).open("rb") as src, create(name, mode) as dst:
            data = src.read()
            dst.write(data)
            manifest.append(f"{hashlib.sha256(data).hexdigest()}  {name}\n")
    with create("sha256.txt", 0o600) as dst:
        dst.write("".join(manifest).encode("ascii"))
finally:
    os.close(directory)
PYTHON
    (cd "$retained"; sha256sum -c sha256.txt)
    echo 'TEXT_SELECTION_OWNER_ARTIFACT_RETAINED native-runtime=not-run'
fi
echo "TEXT_SELECTION_OWNER_LINK_PASS selection=$(wc -l < "$work/selection-bound") core=$(wc -l < "$work/core-bound")"

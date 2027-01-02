#!/usr/bin/env bash
# Compile only production Shader/ShaderFunction/ShaderLibrary value types.
# No Metal source, binary library loading, shader compilation, or rendering.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
source_dir="$here/../../Tweaks/Compatibility/SwiftUI"
fallback=${1:-"$source_dir/ShaderFallback.swift"}
previous_file=${2:-}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
manifest="$source_dir/exports.txt"
# These are the existing provider factories used by the source conveniences.
for symbol in \
    '_$s7SwiftUI6ShaderV8ArgumentV6_floatyAESfFZ' \
    '_$s7SwiftUI6ShaderV8ArgumentV7_float2yAESf_SftFZ' \
    '_$s7SwiftUI6ShaderV8ArgumentV7_float3yAESf_S2ftFZ' \
    '_$s7SwiftUI6ShaderV8ArgumentV7_float4yAESf_S3ftFZ'; do
    grep -Fxq "$symbol" "$manifest"
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Only placeholders for the two opaque platform value types. Neither is
# rendered, and their native comparison semantics are not tested here.
cat > "$work/ValueStandins.swift" <<'SWIFT'
public struct Image: Equatable, Sendable {}
public struct Color: Equatable, Sendable {}
SWIFT
python3 - "$source_dir/ShaderLibrary.swift" "$work" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import Dispatch\nimport Foundation\nimport Metal\nimport SwiftUI\n"
assert source.startswith(header)
values, marker, _ = source[len(header):].partition("\n    fileprivate func load(on device: MTLDevice)")
assert marker
Path(sys.argv[2], "ShaderLibrary.swift").write_text("import Foundation\n" + values + "\n}\n")
PY
provider() {
    local source=$1 destination=$2
    mkdir "$destination"
    python3 - "$source" "$destination/ShaderFallback.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import Foundation\nimport SwiftUI\n"
assert source.startswith(header)
values, marker, _ = source[len(header):].partition("\n// SwiftUI 16 cannot attach a stitchable function")
assert marker
Path(sys.argv[2]).write_text("import Foundation\n" + values)
PY
    build -parse-as-library -enable-library-evolution -module-name ShaderValueProvider -emit-library -emit-module \
        -emit-module-path "$destination/ShaderValueProvider.swiftmodule" "$destination/ShaderFallback.swift" \
        "$work/ShaderLibrary.swift" "$work/ValueStandins.swift" -o "$destination/libShaderValueProvider.so"
    nm -D --defined-only "$destination/libShaderValueProvider.so" | awk '{print $NF}' | sort -u > "$destination/exports"
}
provider "$fallback" "$work/current"
link_dir="$work/current"
if [[ -n "$previous_file" ]]; then
    provider "$previous_file" "$work/previous"
    diff -u "$work/previous/exports" "$work/current/exports"
    echo "SHADER_ARGUMENT_HOST_NAMES_UNCHANGED count=$(wc -l < "$work/current/exports")"
    link_dir="$work/previous"
fi
build -parse-as-library -I "$work/current" -L "$link_dir" -lShaderValueProvider \
    -Xlinker -rpath -Xlinker "$link_dir" "$here/ShaderArgumentHostClient.swift" -o "$work/client"
"$work/client"

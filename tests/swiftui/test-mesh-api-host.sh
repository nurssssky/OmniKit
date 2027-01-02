#!/usr/bin/env bash
# Compile the production value declarations as a separate module. The host
# substitutes only the existing Color/Gradient inputs and omits UI witnesses.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/MeshGradient.swift"}
compiler=${OMNIKIT_HOST_SWIFTC:-swiftc}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
python3 - "$source_file" "$work" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
work = Path(sys.argv[2])
values, boundary, _ = source.partition("    func resolved(in environment:")
header = "public struct MeshGradient: ShapeStyle, Equatable, View {"
assert boundary and values.count(header) == 1, "MeshGradient value declaration changed"
(work / "MeshGradient.swift").write_text(values.replace(header, "public struct MeshGradient: Equatable {") + "}\n")
PY
cat > "$work/SwiftUI.swift" <<'SWIFT'
// Host value-only inputs; no renderer or platform color implementation.
public struct Color: Equatable {
    public struct Resolved: Equatable {
        public let red: Float
        public init(red: Float) { self.red = red }
    }

    public let name: String
    public init(name: String) { self.name = name }
    public static let clear = Self(name: "clear")
    public static let red = Self(name: "red")
    public static let green = Self(name: "green")
    public static let blue = Self(name: "blue")
    public static let white = Self(name: "white")
}

public enum Gradient {
    public enum ColorSpace: Equatable { case device, perceptual }
}
SWIFT
build -parse-as-library -enable-library-evolution -module-name SwiftUI -emit-library -emit-module \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$work/SwiftUI.swift" -o "$work/libSwiftUI.so"
build -parse-as-library -enable-library-evolution -module-name MeshAPIProvider -emit-library -emit-module \
    -emit-module-path "$work/MeshAPIProvider.swiftmodule" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" "$work/MeshGradient.swift" -o "$work/libMeshAPIProvider.so"
build -parse-as-library -strict-concurrency=complete -warnings-as-errors \
    -I "$work" -L "$work" -lMeshAPIProvider -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" "$here/MeshAPIHostClient.swift" -o "$work/client"
"$work/client"

#!/usr/bin/env bash
# The source convenience wraps a View and its renderer in the existing frozen
# modifier. Compile only that value/protocol surface, no graph or drawing.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextRenderer.swift"}
previous_file=${2:-}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
manifest="$here/../../Tweaks/Compatibility/SwiftUI/exports.txt"
grep -Fxq '_$s7SwiftUI25_TextRendererViewModifierVMa' "$manifest"
grep -Fxq '_$s7SwiftUI25_TextRendererViewModifierVyxGAA0eF0AAMc' "$manifest"
if grep -F '12textRenderery' "$manifest"; then
    echo "The client-emitted method unexpectedly appears in the package manifest" >&2
    exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Distinct host fixture: preserve only the publicly returned value pair.
# The sizing and graph inputs are inert type shapes and never used.
cat > "$work/ValueStandins.swift" <<'SWIFT'
import Foundation
public protocol Animatable {}
public struct GraphicsContext {}
public struct Text { public struct Layout {} }
public struct ProposedViewSize {}
public struct EdgeInsets {
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {}
}
public struct LayoutSubview {
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { preconditionFailure("no layout") }
}
public protocol View {}
public protocol ViewModifier { associatedtype Body }
public struct ModifiedContent<Content: View, Modifier: ViewModifier>: View {
    public let content: Content
    public let modifier: Modifier
}
public extension View {
    func modifier<M: ViewModifier>(_ modifier: M) -> ModifiedContent<Self, M> {
        .init(content: self, modifier: modifier)
    }
}
public extension _TextRendererViewModifier {
    var hostStoredRenderer: Renderer { renderer }
}
SWIFT
provider() {
    local source=$1 destination=$2
    mkdir "$destination"
    python3 - "$source" "$destination/TextRenderer.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import Combine\nimport Foundation\nimport UIKit\n#if !OMNIKIT_SWIFTUI_PROVIDER\nimport SwiftUI\n#endif\n"
boundary = "// Keep the native view mounted once for measurement and accessibility."
modifier = "@frozen\npublic struct _TextRendererViewModifier<Renderer: TextRenderer>: ViewModifier {"
bridge = "\n    private var bridge: RenderText<Renderer>"
assert source.startswith(header) and source.count(boundary) == 1
public = source[len(header):].split(boundary)[0]
assert source.count(modifier) == 1 and source.count(bridge) == 1
fields = source[source.index(modifier):source.index(bridge)]
# Only the owned public source extension follows the graph bridge;
# use its original code unchanged.
extension = "\npublic extension View {"
convenience = source[source.index(extension):] if extension in source else ""
Path(sys.argv[2]).write_text("import Foundation\n" + public + fields + "\n}\n" + convenience)
PY
    local args=(-parse-as-library -enable-library-evolution -module-name TextModifierProvider)
    build "${args[@]}" -emit-library -emit-module \
        -emit-module-path "$destination/TextModifierProvider.swiftmodule" "$destination/TextRenderer.swift" \
        "$work/ValueStandins.swift" -o "$destination/libTextModifierProvider.so"
    nm -D --defined-only "$destination/libTextModifierProvider.so" | awk '{print $NF}' | sort -u > "$destination/exports"
    # The source-emitted method can introduce an opaque result descriptor
    # in the host provider. It is not in the strict iOS export manifest.
    # Exclude it and the method body (if accidentally emitted) to model
    # that existing provider contract; every other host export is kept.
    awk '!/textRenderer.*(FQOMQ|lF)$/' "$destination/exports" > "$destination/allowed"
    {
        printf '{ global:\n'
        sed 's/$/;/' "$destination/allowed"
        printf 'local: *; };\n'
    } > "$destination/strict.map"
    mkdir "$destination/strict"
    build "${args[@]}" -emit-library "$destination/TextRenderer.swift" "$work/ValueStandins.swift" \
        -Xlinker --version-script -Xlinker "$destination/strict.map" -o "$destination/strict/libTextModifierProvider.so"
    nm -D --defined-only "$destination/strict/libTextModifierProvider.so" | awk '{print $NF}' | sort -u > "$destination/strict.actual"
    diff -u "$destination/allowed" "$destination/strict.actual"
}
provider "$source_file" "$work/current"
link_dir="$work/current/strict"
if [[ -n "$previous_file" ]]; then
    provider "$previous_file" "$work/previous"
    diff -u "$work/previous/allowed" "$work/current/allowed"
    test -z "$(comm -23 "$work/previous/exports" "$work/current/exports")"
    added=$(comm -13 "$work/previous/exports" "$work/current/exports")
    [[ -z "$added" || ( $(printf '%s\n' "$added" | wc -l) == 1 && "$added" =~ textRenderer.*QOMQ$ ) ]]
    echo "TEXT_RENDERER_MODIFIER_STRICT_HOST_NAMES count=$(wc -l < "$work/current/allowed")"
    link_dir="$work/previous/strict"
fi
for optimization in -Onone -O; do
    build -parse-as-library "$optimization" -I "$work/current" -L "$link_dir" -lTextModifierProvider \
        -Xlinker -rpath -Xlinker "$link_dir" "$here/TextRendererModifierHostClient.swift" -o "$work/client"
    if nm -D --undefined-only "$work/client" | grep -Eq 'textRenderer.*(FQOMQ|lF)$'; then
        echo "Unexpected import of client-emitted method or descriptor" >&2
        exit 1
    fi
    "$work/client"
done

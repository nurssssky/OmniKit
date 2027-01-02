#!/usr/bin/env bash
# Compile the production protocol and proxy declarations as a provider module,
# then compile a separate client using the defaults. Native SwiftUI view graph,
# drawing and sizing are outside this Linux test.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextRenderer.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/TextRenderer.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import Combine\nimport Foundation\nimport UIKit\n#if !OMNIKIT_SWIFTUI_PROVIDER\nimport SwiftUI\n#endif\n"
boundary = "// Keep the native view mounted once for measurement and accessibility."
assert source.startswith(header) and source.count(boundary) == 1
public = source[len(header):].split(boundary)[0]
assert "public protocol TextRenderer:" in public and "public struct TextProxy {" in public
Path(sys.argv[2]).write_text("import Foundation\n" + public + """
// Host-only external type stand-ins and test constructor. The production
// TextProxy itself owns measurement lifetime and dispatch behavior.
public protocol Animatable {}
public struct GraphicsContext {}
public struct Text {
    public struct Layout {}
}
public struct ProposedViewSize: Equatable {
    public let width: CGFloat?
    public let height: CGFloat?
    public init(width: CGFloat?, height: CGFloat?) {
        self.width = width
        self.height = height
    }
}
public struct EdgeInsets: Equatable {
    public let top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat
    public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
}
public struct LayoutSubview {
    let measure: (ProposedViewSize) -> CGSize
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { measure(proposal) }
}
public extension TextProxy {
    static func hostProxy(fallback: CGSize, measure: @escaping (ProposedViewSize) -> CGSize) -> Self {
        Self(measurement: Measurement(LayoutSubview(measure: measure), fallback: fallback))
    }
    func hostExpire() { measurement.subview = nil }
}
""")
PY
compiler="${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}"
"$compiler" -swift-version 5 -O -enable-library-evolution -module-cache-path "$work/cache" -module-name TextRendererHost \
    -emit-module -emit-library -emit-module-path "$work/TextRendererHost.swiftmodule" \
    "$work/TextRenderer.swift" -o "$work/libTextRendererHost.so"
# Client-local bodies must not require callable exports in the owner provider.
# A compiler-generated property descriptor is not a callable implementation.
default_bodies='PAAE12sizeThatFits.*F$|PAAE14displayPadding.*vg$'
nm -D --defined-only "$work/libTextRendererHost.so" > "$work/provider.symbols"
if grep -Eq "$default_bodies" "$work/provider.symbols"; then
    echo "Unexpected exported default implementation" >&2
    exit 1
fi
"$compiler" -swift-version 5 -Onone -module-cache-path "$work/cache" -parse-as-library \
    -I "$work" -L "$work" -lTextRendererHost -Xlinker -rpath -Xlinker "$work" \
    "$here/TextRendererDefaultsHostTests.swift" -o "$work/text-renderer-defaults"
"$work/text-renderer-defaults"
nm -D --undefined-only "$work/text-renderer-defaults" > "$work/client.imports"
if grep -Eq "$default_bodies" "$work/client.imports"; then
    echo "Client unexpectedly imports a default implementation" >&2
    exit 1
fi
echo "TEXT_RENDERER_DEFAULTS_LINK_PASS bodies=client-local"

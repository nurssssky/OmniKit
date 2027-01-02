#!/usr/bin/env bash
# Compile real TextLayout.swift with the existing fixed-geometry stand-ins.
# Then compile a separate client using the source projection API. No shaping,
# native Core Text rendering, or private framework layout is simulated.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextLayout.swift"}
previous_file=${2:-}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
# Reuse the same host input types from the line equality fixture rather than
# defining a second independent set of Core Text stand-ins.
python3 - "$here/TextLineEqualityHostTests.swift" "$work" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
standins, marker, _ = source.partition("@main\nstruct TextLineEqualityHostTests")
assert marker, "Unexpected line equality fixture entry point"
Path(sys.argv[2], "TextLayoutValueFixture.swift").write_text(standins + """
public enum TextLayoutValueFixture {
    public struct Tag: TextAttribute { public let value: Int }
    public struct Absent: TextAttribute {}
    public static func run(tag: Int?) -> Text.Layout.Run {
        let glyphs = (0..<3).map {
            TestGlyph(position: CGPoint(x: $0 * 8, y: 0), advance: 8, stringIndex: $0)
        }
        let attributes: NSDictionary
        if let tag = tag {
            let info = TextRunAttributes([ObjectIdentifier(Tag.self): AnyHashable(Tag(value: tag))])
            attributes = [TextRunAttributes.key.rawValue: info]
        } else {
            attributes = [:]
        }
        return .init(glyphs: CTRun(glyphs, attributes: attributes),
                     text: NSAttributedString(string: "abc"), characterIndexOffset: 0,
                     origin: CGPoint(x: -4, y: 20))
    }
}
""")
PY
provider() {
    local source=$1 destination=$2
    mkdir "$destination"
    python3 - "$source" "$destination/TextLayout.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
header = "import CoreText\nimport Foundation\nimport UIKit\n#if !OMNIKIT_SWIFTUI_PROVIDER\nimport SwiftUI\n#endif\n"
assert source.startswith(header), "Unexpected TextLayout platform import header"
Path(sys.argv[2]).write_text("@preconcurrency import Foundation\nimport CoreFoundation\n" + source[len(header):])
PY
    build -parse-as-library -enable-library-evolution -module-name TextLayoutProvider -emit-library -emit-module \
        -emit-module-path "$destination/TextLayoutProvider.swiftmodule" "$destination/TextLayout.swift" \
        "$work/TextLayoutValueFixture.swift" -o "$destination/libTextLayoutProvider.so"
}
provider "$source_file" "$work/current"
link_dir="$work/current"
if [[ -n "$previous_file" ]]; then
    provider "$previous_file" "$work/previous"
    for dir in current previous; do
        nm -D --defined-only "$work/$dir/libTextLayoutProvider.so" | awk '{print $NF}' | sort -u > "$work/$dir.exports"
    done
    # Swift may emit a property descriptor for the public rect getter
    # even with a client-emitted implementation. It is not a callable
    # package export. Require the previous symbols and no other additions.
    comm -23 "$work/previous.exports" "$work/current.exports" > "$work/removed"
    comm -13 "$work/previous.exports" "$work/current.exports" > "$work/added"
    test ! -s "$work/removed"
    if grep -Ev 'TypographicBoundsV4rect.*VvpMV$' "$work/added" | grep .; then
        echo "Unexpected new provider export" >&2
        exit 1
    fi
    echo "TEXT_LAYOUT_EXPORT_CHECK old=$(wc -l < "$work/previous.exports") new=$(wc -l < "$work/current.exports") metadata_only=$(wc -l < "$work/added")"
    link_dir="$work/previous"
fi
build -parse-as-library -I "$work/current" -L "$link_dir" -lTextLayoutProvider \
    -Xlinker -rpath -Xlinker "$link_dir" "$here/TextLayoutValueHostClient.swift" -o "$work/client"
"$work/client"

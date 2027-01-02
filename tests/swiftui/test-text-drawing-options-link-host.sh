#!/usr/bin/env bash
# DrawingOptions is a frozen OptionSet independent of Core Text or rendering.
# Compile its full production declaration in a minimal namespace. The
# provider's direct raw-value constructor is not a packaged export.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/TextRendering/TextLayout.swift"}
previous_file=${2:-}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
manifest="$here/../../Tweaks/Compatibility/SwiftUI/exports.txt"
grep -Fxq '_$s7SwiftUI4TextV6LayoutV14DrawingOptionsVs9OptionSetAAMc' "$manifest"
if grep -E '^_\$s7SwiftUI4TextV6LayoutV14DrawingOptionsV8rawValue.*tcfC$' "$manifest"; then
    echo "Raw constructor unexpectedly present in the strict manifest" >&2
    exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
provider() {
    local source=$1 destination=$2
    mkdir "$destination"
    python3 - "$source" "$destination/DrawingOptions.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
start = "        @frozen\n        public struct DrawingOptions: OptionSet {"
end = "\n\n        public struct Line: RandomAccessCollection"
assert source.count(start) == 1 and source.count(end) == 1
options, marker, _ = source[source.index(start):].partition(end)
assert marker and options.rstrip().endswith("}")
Path(sys.argv[2]).write_text("public struct Text { public struct Layout {} }\n"
    "public extension Text.Layout {\n" + options + "\n}\n")
PY
    build -parse-as-library -enable-library-evolution -module-name CompatibilityFixture \
        -emit-library -emit-module -emit-module-path "$destination/CompatibilityFixture.swiftmodule" \
        "$destination/DrawingOptions.swift" -o "$destination/libCompatibilityFixture.so"
    nm -D --defined-only "$destination/libCompatibilityFixture.so" | awk '{print $NF}' | sort -u > "$destination/exports"
    # All normal host exports are kept except the nonpackaged direct
    # rawValue initializer. This is a conservative host-only link model,
    # not an assertion that ELF names are Darwin ABI symbols.
    awk '/DrawingOptionsV8rawValue.*tcfC$/ { next } { print }' "$destination/exports" > "$destination/allowed"
    {
        printf '{ global:\n'
        sed 's/$/;/' "$destination/allowed"
        printf 'local: *; };\n'
    } > "$destination/strict.map"
    mkdir "$destination/strict"
    build -parse-as-library -enable-library-evolution -module-name CompatibilityFixture -emit-library \
        "$destination/DrawingOptions.swift" -Xlinker --version-script -Xlinker "$destination/strict.map" \
        -o "$destination/strict/libCompatibilityFixture.so"
    nm -D --defined-only "$destination/strict/libCompatibilityFixture.so" | awk '{print $NF}' | sort -u > "$destination/strict.actual"
    diff -u "$destination/allowed" "$destination/strict.actual"
}
provider "$source_file" "$work/current"
link_dir="$work/current/strict"
if [[ -n "$previous_file" ]]; then
    provider "$previous_file" "$work/previous"
    # The only host export deliberately removed is absent from the actual
    # package manifest. The modelled strict exports must remain identical.
    diff -u "$work/previous/allowed" "$work/current/allowed"
    removed=$(comm -23 "$work/previous/exports" "$work/current/exports")
    [[ $(printf '%s\n' "$removed" | wc -l) == 1 && "$removed" =~ DrawingOptionsV8rawValue.*tcfC$ ]]
    test -z "$(comm -13 "$work/previous/exports" "$work/current/exports")"
    echo "TEXT_DRAWING_OPTIONS_STRICT_HOST_NAMES_UNCHANGED count=$(wc -l < "$work/current/allowed")"
    link_dir="$work/previous/strict"
fi
build -parse-as-library -I "$work/current" -L "$link_dir" -lCompatibilityFixture \
    -Xlinker -rpath -Xlinker "$link_dir" "$here/TextDrawingOptionsHostClient.swift" -o "$work/client"
"$work/client"

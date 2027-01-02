#!/usr/bin/env bash
# Compile the production sizing strategies; substitute only the unavailable
# SwiftUI value types and measurement callback, not the sizing policy.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/PresentationSizing.swift"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$source_file" "$work/PresentationSizing.swift" <<'PY'
from pathlib import Path
import sys
source = Path(sys.argv[1]).read_text()
if not source.startswith("import SwiftUI\n"):
    raise ValueError("Unexpected PresentationSizing platform import")
Path(sys.argv[2]).write_text("import Foundation\n" + source[len("import SwiftUI\n"):])
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    "$work/PresentationSizing.swift" "$here/PresentationProposalHostTests.swift" -o "$work/proposal"
"$work/proposal"

# Also build the actual public declarations as a separate module. Reuse
# the host value shapes above and expose only a test factory for the internal
# root/context construction. The separate client uses ordinary public import.
python3 - "$here/PresentationProposalHostTests.swift" "$work/HostValues.swift" <<'PY'
from pathlib import Path
import sys
fixture = Path(sys.argv[1]).read_text()
marker = "private struct FixedProposal:"
assert fixture.count(marker) == 1
Path(sys.argv[2]).write_text(fixture.split(marker)[0] + """
public enum HostPresentationFixture {
    public static func root(_ measure: @escaping (ProposedViewSize) -> CGSize) -> PresentationSizingRoot {
        PresentationSizingRoot(measurement: PresentationMeasurement(LayoutSubview(measure: measure)))
    }
    public static func context(available: ProposedViewSize, previous: CGSize?) -> PresentationSizingContext {
        PresentationSizingContext(available: available, previous: previous)
    }
    public static func invalidate(_ root: PresentationSizingRoot) {
        root.measurement.subview = nil
    }
}
""")
PY
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    -module-name SwiftUI -enable-library-evolution -emit-library -emit-module -emit-module-path "$work/SwiftUI.swiftmodule" \
    "$work/PresentationSizing.swift" "$work/HostValues.swift" -o "$work/libSwiftUI.so"
"${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}" -swift-version 5 -parse-as-library -O -module-cache-path "$work/cache" \
    -I "$work" -L "$work" -lSwiftUI -Xlinker -rpath -Xlinker "$work" \
    "$here/PresentationPublicAPIHostTests.swift" -o "$work/public-client"
"$work/public-client"

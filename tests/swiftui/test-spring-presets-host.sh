#!/usr/bin/env bash
# Use a separate resilient module and an independent source client. The
# stand-ins provide only vector arithmetic used in the existing Spring solver.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_file=${1:-"$here/../../Tweaks/Compatibility/SwiftUI/Spring.swift"}
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
build() { "$compiler" -use-ld=bfd -module-cache-path "$work/cache" "$@"; }
build -module-name SwiftUI -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/SwiftUI.swiftmodule" "$here/AnimationMathHostStandins.swift" \
    -o "$work/libSwiftUI.so"
build -module-name SpringPresetProvider -parse-as-library -enable-library-evolution -emit-module -emit-library \
    -emit-module-path "$work/SpringPresetProvider.swiftmodule" -I "$work" -L "$work" -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" "$source_file" -o "$work/libSpringPresetProvider.so"
build -parse-as-library -I "$work" -L "$work" -lSpringPresetProvider -lSwiftUI \
    -Xlinker -rpath -Xlinker "$work" "$here/SpringPresetHostClient.swift" -o "$work/client"
# A prebuilt provider only supplies the existing Spring APIs. Named presets
# must stay client-emitted, never imports requiring new package exports.
if nm -D --undefined-only "$work/client" | grep -E 'SpringPresetProvider.*(6smooth|6snappy|6bouncy)' >/dev/null; then
    echo "source client unexpectedly imports a spring preset" >&2
    exit 1
fi
"$work/client"

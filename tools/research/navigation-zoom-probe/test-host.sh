#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"${OMNIKIT_HOST_SWIFTC:-swiftc}" -swift-version 5 -module-cache-path "$work/cache" \
    "$here/ZoomGeometry.swift" "$here/GeometryTests.swift" -o "$work/geometry-tests"
"$work/geometry-tests"

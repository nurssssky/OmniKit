#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
"${SWIFTC:-swiftc}" -O -module-cache-path "$BUILD/cache" \
  "$ROOT/Tweaks/Compatibility/SwiftUI/KeyPressSequence.swift" \
  "$ROOT/tests/swiftui/KeyPressSequenceTest.swift" \
  -o "$BUILD/key-press-sequence"
"$BUILD/key-press-sequence"

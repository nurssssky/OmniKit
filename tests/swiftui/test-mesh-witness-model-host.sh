#!/usr/bin/env bash
# Calibrate Swift 5.8's public resilient witness-emission mechanism using
# only our own minimal protocol and nominal type. No Apple SDK or libraries.
set -euo pipefail
compiler=${OMNIKIT_HOST_SWIFTC:-${SWIFTC:-swiftc}}
# The Linux suite driver wrapper prepends linker flags; use its underlying
# verified compiler directly for frontend mode, where -frontend must be first.
frontend=${OMNIKIT_SUITE_COMPILER:-$compiler}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/Protocol.swift" <<'SWIFT'
public protocol FixtureStyle {
    func value() -> Int
}
SWIFT
cat > "$work/Foreign.swift" <<'SWIFT'
import OwnerWitnessFramework
public struct FixtureMesh: FixtureStyle {
    public init() {}
    public func value() -> Int { 42 }
}
SWIFT
cat > "$work/Primary.swift" <<'SWIFT'
public struct FixtureMesh: FixtureStyle {
    public init() {}
    public func value() -> Int { 42 }
}
SWIFT

"$compiler" -module-cache-path "$work/cache" -module-name OwnerWitnessFramework \
    -parse-as-library -enable-library-evolution -emit-module \
    -emit-module-path "$work/OwnerWitnessFramework.swiftmodule" "$work/Protocol.swift"

# Same ABI name as the framework does not make the protocol resilient
# conformance belong to the same module at compile time.
"$compiler" -module-cache-path "$work/cache" -module-name OwnerWitnessProvider \
    -Xfrontend -module-abi-name -Xfrontend OwnerWitnessFramework -I "$work" \
    -parse-as-library -enable-library-evolution -O -emit-object \
    "$work/Foreign.swift" -o "$work/foreign.o"

# Mirror the repository's existing primary-file witness compilation. The
# stand-in module is entirely our own code, not an SDK interface or binary.
"$frontend" -frontend -module-name OwnerWitnessFramework -parse-as-library \
    -enable-library-evolution -swift-version 5 -O -module-cache-path "$work/cache" \
    -primary-file "$work/Primary.swift" "$work/OwnerWitnessFramework.swiftmodule" \
    -c -o "$work/primary.o"

for name in foreign primary; do
    nm -g --defined-only "$work/$name.o" | awk '{print $NF}' > "$work/$name.names"
done
test "$(grep -c 'FixtureMesh.*AAMc$' "$work/foreign.names")" = 1
test "$(grep -c 'FixtureMesh.*AAMc$' "$work/primary.names")" = 1
! grep -q 'FixtureMesh.*AAWP$' "$work/foreign.names"
test "$(grep -c 'FixtureMesh.*AAWP$' "$work/primary.names")" = 1
# Do not inadvertently emit the framework's existing protocol declaration.
! grep -q 'FixtureStyleMp$' "$work/primary.names"
echo 'MESH_WITNESS_MODEL_PASS foreign=Mc-only primary=Mc+WP protocol=not-reemitted darwin=not-tested'

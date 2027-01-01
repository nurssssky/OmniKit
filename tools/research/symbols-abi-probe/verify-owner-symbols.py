#!/usr/bin/env python3
"""Read only the two explicitly linked owner fixture binaries; never load them."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

# Share the existing strict Mach-O path parser and dylib metadata parser.
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tests/package"))
from verify_providers import LEGACY_PLATFORM_KINDS, LOAD_KINDS, load_string, parse_macho, require, version

LIBRARY = "libOmniKitOwnerSymbols26.dylib"
CLIENT = "OwnerSymbolsContract.arm64.unsigned"
IDENTITY = "@rpath/" + LIBRARY
NATIVE = {"/usr/lib/swift/libswiftCore.dylib", "/usr/lib/libSystem.B.dylib"}
MARKER = b"PASS: variable color value semantics"


def commands(data, filetype):
    require(len(data) >= 32, "truncated Mach-O header")
    magic, cpu, subtype, kind, count, size, flags, _ = struct.unpack_from("<8I", data)
    require((magic, cpu, subtype & 0xFFFFFF, kind) == (0xFEEDFACF, 0x0100000C, 0, filetype),
            "expected thin ARM64 owner artifact")
    require(flags & 0x84 == 0x84, "expected two-level dynamically linked owner artifact")
    require(0 < count <= size // 8 and size <= len(data) - 32, "invalid load command table")
    offset, limit = 32, 32 + size
    for _ in range(count):
        require(offset + 8 <= limit, "truncated command")
        cmd, length = struct.unpack_from("<II", data, offset)
        require(length >= 8 and length % 8 == 0 and length <= limit - offset,
                "invalid command size")
        require(cmd != 0x1D, "unexpected LC_CODE_SIGNATURE in build-only artifact")
        yield cmd, data[offset:offset + length]
        offset += length
    require(offset == limit, "incomplete command table")


def verify_metadata(library_data, client_data):
    # Provider metadata uses the existing package verifier's binary parser,
    # but not its package identities. These are deliberately owner-only IDs.
    list(commands(library_data, 6))  # Also require no signature.
    provider = parse_macho(library_data)
    require(provider["install_id"] == {"path": IDENTITY, "current_version": "1.0",
                                        "compatibility_version": "1.0"},
            "unexpected provider install identity/version")
    require(provider["minimum_os"] == "16.0" and provider["sdk"] == "26.5"
            and provider["platform"] == "ios" and not provider["rpaths"],
            "unexpected provider platform or runpath")
    # The shared parser also serves re-export-only profiles with empty
    # tables. This particular owner provider is expected to export values.
    # A nonempty range alone does not validate the names or their behavior.
    require(provider["export_trie_size"] > 0, "empty owner provider export trie")
    require(len(provider["dependencies"]) == len(NATIVE)
            and all(dep["kind"] == "LC_LOAD_DYLIB" for dep in provider["dependencies"])
            and {dep["path"] for dep in provider["dependencies"]} == NATIVE,
            "unexpected provider dependency set")

    # Exact executable profile; paths use the shared canonical string reader.
    build, deps, paths = [], [], []
    for kind, cmd in commands(client_data, 2):
        require(kind != 0xD and kind not in LEGACY_PLATFORM_KINDS,
                "unexpected executable ID or legacy platform command")
        if kind == 0x32:
            require(len(cmd) >= 24, "truncated build version")
            platform, minimum, sdk, ntools = struct.unpack_from("<4I", cmd, 8)
            require(len(cmd) == 24 + ntools * 8, "invalid build tools table")
            build.append((platform, minimum, sdk))
        elif kind in LOAD_KINDS:
            require(kind == 0xC, "non-ordinary client dependency")
            path = load_string(cmd, 24)
            deps.append(path)
            if path == IDENTITY:
                # This is an exact build-recipe check, not a general
                # loader compatibility rule for arbitrary libraries.
                current, compatible = struct.unpack_from("<2I", cmd, 16)
                require(version(current) == provider["install_id"]["current_version"]
                        and version(compatible) == provider["install_id"]["compatibility_version"],
                        "unexpected owner dependency version")
        elif kind == 0x8000001C:
            paths.append(load_string(cmd, 12))
    require(build == [(2, 0x00100000, 0x001A0500)], "expected iOS 16.0 / SDK 26.5")
    require(len(deps) == 3 and set(deps) == NATIVE | {IDENTITY},
            "unexpected client dependency set")
    require(paths == ["@executable_path"], "unexpected client runpath")
    require(MARKER in client_data, "expected contract output literal missing")
    return {
        "scope": "Owner build-only metadata and literal presence, not a runtime test.",
        "provider_sha256": hashlib.sha256(library_data).hexdigest(),
        "client_sha256": hashlib.sha256(client_data).hexdigest(),
        "provider": provider,
        "client": {
            "architecture": "arm64", "platform": "ios", "minimum_os": "16.0",
            "sdk": "26.5", "dependencies": deps, "rpaths": paths,
        },
        "no_lc_code_signature": True,
        "expected_runtime_marker_literal_present": MARKER.decode(),
        "runtime_tested": False,
    }


def read_owned(path, name):
    require(path.name == name and path.is_file() and not path.is_symlink(),
            f"expected regular owner artifact named {name}")
    require(0 < path.stat().st_size <= 16 * 1024 * 1024, "unexpected artifact size")
    return path.read_bytes()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("provider", type=Path)
    parser.add_argument("client", type=Path)
    args = parser.parse_args()
    try:
        result = verify_metadata(read_owned(args.provider, LIBRARY), read_owned(args.client, CLIENT))
    except (OSError, ValueError, UnicodeError, struct.error) as error:
        parser.exit(1, f"Owner fixture metadata check failed: {error}\n")
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()

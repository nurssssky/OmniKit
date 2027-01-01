"""Synthetic owner artifact metadata and build orchestration tests."""

import importlib.util
import json
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest


HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("verify_owner_symbols", HERE / "verify-owner-symbols.py")
VERIFIER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VERIFIER)
SCRIPT = HERE / "build-owner-symbols26.sh"


def path_command(kind, name, dylib=True, versions=(0x10000, 0x10000)):
    size = 24 if dylib else 12
    string = name.encode() + b"\0"
    length = (size + len(string) + 7) & ~7
    command = struct.pack("<3I", kind, length, size)
    if dylib:
        command += struct.pack("<3I", 0, *versions)
    return (command + string).ljust(length, b"\0")


def synthetic_macho(provider, *, minimum=0x100000, identity=VERIFIER.IDENTITY, signed=False, extra=None,
                    trie_size=1, owner_versions=(0x10000, 0x10000)):
    """Minimal synthetic headers to exercise only the verifier."""
    build = struct.pack("<6I", 0x32, 24, 2, minimum, 0x1A0500, 0)
    native = [path_command(0xC, name) for name in sorted(VERIFIER.NATIVE)]
    if provider:
        commands = [path_command(0xD, identity), build, *native]
        # The existing provider parser requires an in-range export trie.
        end = 32 + sum(map(len, commands)) + 16
        commands.append(struct.pack("<4I", 0x80000033, 16, end, trie_size))
        trailing = b"\0"
    else:
        commands = [build, path_command(0xC, identity, versions=owner_versions), *native,
                    path_command(0x8000001C, "@executable_path", dylib=False)]
        trailing = VERIFIER.MARKER
    if extra:
        commands.append(extra)
    if signed:
        commands.append(struct.pack("<4I", 0x1D, 16, 0, 0))
    header = struct.pack("<8I", 0xFEEDFACF, 0x100000C, 0, 6 if provider else 2,
                         len(commands), sum(map(len, commands)), 0x84, 0)
    return header + b"".join(commands) + trailing


class MetadataTests(unittest.TestCase):
    def test_synthetic_exact_graph(self):
        result = VERIFIER.verify_metadata(synthetic_macho(True), synthetic_macho(False))
        self.assertFalse(result["runtime_tested"])
        self.assertEqual(result["client"]["rpaths"], ["@executable_path"])

    def test_rejects_nonowner_id(self):
        with self.assertRaisesRegex(ValueError, "install identity"):
            VERIFIER.verify_metadata(synthetic_macho(True, identity="@rpath/Other.dylib"),
                                     synthetic_macho(False))

    def test_rejects_empty_owner_export_table(self):
        with self.assertRaisesRegex(ValueError, "empty owner provider export trie"):
            VERIFIER.verify_metadata(synthetic_macho(True, trie_size=0), synthetic_macho(False))

    def test_rejects_wrong_owner_dependency_version_fields(self):
        for versions in ((0x20000, 0x10000), (0x10000, 0), (0x20000, 0x20000)):
            with self.subTest(versions=versions), self.assertRaisesRegex(ValueError, "owner dependency version"):
                VERIFIER.verify_metadata(synthetic_macho(True), synthetic_macho(False, owner_versions=versions))

    def test_rejects_wrong_deployment(self):
        with self.assertRaisesRegex(ValueError, "iOS 16.0"):
            VERIFIER.verify_metadata(synthetic_macho(True), synthetic_macho(False, minimum=0x110000))

    def test_rejects_extra_dependency(self):
        with self.assertRaisesRegex(ValueError, "dependency set"):
            VERIFIER.verify_metadata(synthetic_macho(True),
                                     synthetic_macho(False, extra=path_command(0xC, "@rpath/Other.dylib")))

    def test_rejects_signature(self):
        with self.assertRaisesRegex(ValueError, "LC_CODE_SIGNATURE"):
            VERIFIER.verify_metadata(synthetic_macho(True), synthetic_macho(False, signed=True))

    def test_rejects_wrong_marker(self):
        with self.assertRaisesRegex(ValueError, "literal missing"):
            VERIFIER.verify_metadata(synthetic_macho(True), synthetic_macho(False)[:-len(VERIFIER.MARKER)])


MOCK = '''#!/usr/bin/env python3
import json
from pathlib import Path
import sys
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if args == ["--version"]:
    print("Swift version 6.4.4 (synthetic)" if tool == "swiftc" else "LLVM (synthetic)")
    sys.exit(0)
root = Path(__file__).parent
with (root / "log.jsonl").open("a") as out:
    out.write(json.dumps([tool, *args]) + "\\n")
if tool == "swiftc":
    key = "-o" if "-o" in args else "-emit-module-path"
    Path(args[args.index(key) + 1]).write_bytes(b"synthetic object/module")
elif tool == "ld64.lld":
    name = "provider" if "-dylib" in args else "client"
    Path(args[args.index("-o") + 1]).write_bytes((root / name).read_bytes())
elif tool == "llvm-nm":
    print("_intentional_wrong_export")
else:
    raise SystemExit("Unexpected synthetic tool invocation")
'''


class WrapperTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="owner-symbols26-test-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.sdk = self.root / "synthetic sdk"
        (self.sdk / "usr/lib/swift").mkdir(parents=True)
        (self.sdk / "SDKSettings.json").write_text(json.dumps({"Version": "26.5"}))
        self.res = self.root / "synthetic resources"
        self.res.mkdir()
        self.output = self.root / "output"
        self.tools = self.root / "mock tools"
        self.tools.mkdir()
        for name in ("swiftc", "ld64.lld", "llvm-nm"):
            path = self.tools / name
            path.write_text(MOCK)
            path.chmod(0o700)
        (self.tools / "provider").write_bytes(synthetic_macho(True))
        (self.tools / "client").write_bytes(synthetic_macho(False))

    def invoke(self, sdk=None):
        return subprocess.run(
            ["bash", str(SCRIPT), str(sdk or self.sdk), str(self.res),
             str(self.tools / "swiftc"), str(self.tools / "ld64.lld"), str(self.output),
             str(self.tools / "llvm-nm")],
            capture_output=True, text=True, check=False,
        )

    def test_missing_sdk_before_output(self):
        result = self.invoke(sdk=self.root / "absent")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Missing existing authorized", result.stderr)
        self.assertFalse(self.output.exists())

    def test_wrong_version_before_output(self):
        (self.sdk / "SDKSettings.json").write_text(json.dumps({"Version": "18.5"}))
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Select the existing iOS 26.5 SDK", result.stderr)
        self.assertFalse(self.output.exists())

    def test_synthetic_invocation_and_export_mismatch_fail_closed(self):
        # We intentionally do NOT fabricate the historical export set.
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("export set differs", result.stderr)
        self.assertFalse((self.output / "result.txt").exists())
        invocations = [
            json.loads(line)
            for line in (self.tools / "log.jsonl").read_text().splitlines()
        ]
        self.assertEqual([i[0] for i in invocations],
                         ["swiftc", "ld64.lld", "swiftc", "swiftc", "ld64.lld", "llvm-nm"])
        obj, provider, module, client_obj, client, _ = invocations
        self.assertIn("-enable-library-evolution", obj)
        self.assertIn("-parse-as-library", obj)
        self.assertNotIn("-O", obj)
        self.assertTrue(any(x.endswith("/Tweaks/Compatibility/Symbols/Symbols.swift") for x in obj))
        self.assertIn("-emit-module-path", module)
        self.assertNotIn("-emit-object", module)
        self.assertIn("-O", client_obj)
        self.assertTrue(any(x.endswith("/variable-color-contract.swift") for x in client_obj))
        self.assertEqual(provider[provider.index("-install_name") + 1], VERIFIER.IDENTITY)
        self.assertEqual(client[client.index("-rpath") + 1], "@executable_path")
        for args in (obj, module, client_obj):
            self.assertEqual(args[args.index("-target") + 1], "arm64-apple-ios16.0")
            self.assertEqual(args[args.index("-swift-version") + 1], "5")
            self.assertFalse(Path(args[args.index("-module-cache-path") + 1]).exists())
        for args in (provider, client):
            platform = args.index("-platform_version")
            self.assertEqual(args[platform + 1:platform + 4], ["ios", "16.0", "26.5"])
        self.assertFalse(any("--sign" in args or "-adhoc_codesign" in args
                             for args in (provider, client)))


if __name__ == "__main__":
    unittest.main()

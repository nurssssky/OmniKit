"""Synthetic CLI/plumbing checks; no SDK or Swift compiler is used."""

import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("compile-owner-sdk-imports.sh")
NAMES = (
    "OwnerSymbolsEffects", "OwnerSymbolsTransition", "OwnerTextRenderer",
    "OwnerTextBaseline", "OwnerScroll", "OwnerGesture", "OwnerKeyPress",
    "OwnerMesh",
)
MOCK_TOOL = '''#!/usr/bin/env python3
import json
from pathlib import Path
import struct
import sys
tool = Path(sys.argv[0]).name
args = sys.argv[1:]
if args == ["--version"]:
    print("Swift version 6.4.4 (synthetic)" if tool == "swiftc" else "LLVM (synthetic)")
elif tool == "swiftc":
    output = Path(args[args.index("-o") + 1])
    log = output.parent / "mock-invocations.jsonl"
    with log.open("a") as stream:
        stream.write(json.dumps(args) + "\\n")
    output.write_bytes(struct.pack("<8I", 0xfeedfacf, 0x0100000c, 0, 1, 0, 0, 0, 0))
elif tool == "llvm-nm":
    assert args[0] == "-uj"
    print("_syntheticB\\n_syntheticA\\n_syntheticB")
elif tool == "llvm-objdump":
    assert args[:2] == ["--macho", "--private-headers"]
    # Synthetic output merely exercises the shell's metadata check.
    minimum = "17.0" if (Path(__file__).parent / "wrong-minimum").exists() else "18.0"
    print(f"       cmd LC_BUILD_VERSION\\n   cmdsize 24\\n  platform ios\\n       sdk 26.5\\n     minos {minimum}\\n    ntools 0")
else:
    raise SystemExit("Unexpected synthetic tool invocation")
'''


class OwnerSDKImportsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="owner-sdk-wrapper-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        # This is explicitly synthetic metadata, not an actual or usable SDK.
        self.sdk = self.root / "synthetic settings"
        self.sdk.mkdir()
        (self.sdk / "SDKSettings.json").write_text(json.dumps({"Version": "26.5"}))
        self.resources = self.root / "synthetic resources"
        self.resources.mkdir()
        self.output = self.root / "new output"
        self.tools = self.root / "mock tools"
        self.tools.mkdir()
        for name in ("swiftc", "llvm-nm", "llvm-objdump"):
            path = self.tools / name
            path.write_text(MOCK_TOOL)
            path.chmod(0o700)

    def invoke(self, *, sdk=None, resources=None, swiftc=None):
        return subprocess.run(
            ["bash", str(SCRIPT), str(sdk or self.sdk),
             str(resources or self.resources), str(swiftc or self.tools / "swiftc"),
             str(self.output), str(self.tools / "llvm-nm"), str(self.tools / "llvm-objdump")],
            capture_output=True, text=True, check=False,
        )

    def assert_preflight_failure(self, result, detail):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(detail, result.stderr)
        self.assertFalse(self.output.exists())

    def test_missing_sdk_before_output(self):
        self.assert_preflight_failure(self.invoke(sdk=self.root / "absent"), "Missing existing authorized")

    def test_wrong_sdk_version_before_output(self):
        (self.sdk / "SDKSettings.json").write_text(json.dumps({"Version": "18.5"}))
        self.assert_preflight_failure(self.invoke(), "Select the existing iOS 26.5 SDK")

    def test_missing_resources_before_output(self):
        self.assert_preflight_failure(self.invoke(resources=self.root / "absent"), "Missing existing Swift resource")

    def test_missing_compiler_before_output(self):
        self.assert_preflight_failure(self.invoke(swiftc=self.root / "absent"), "Missing executable")

    def test_does_not_overwrite_existing_output(self):
        self.output.mkdir()
        marker = self.output / "keep"
        marker.write_text("unchanged")
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(list(self.output.iterdir()), [marker])
        self.assertEqual(marker.read_text(), "unchanged")

    def test_rejects_output_inside_sdk_or_resources(self):
        for parent in (self.sdk, self.resources):
            with self.subTest(parent=parent):
                self.output = parent / "new object output"
                self.assert_preflight_failure(self.invoke(), "Output must be outside")

    def test_wrong_object_sdk_platform_metadata_fails(self):
        (self.tools / "wrong-minimum").touch()
        result = self.invoke()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unexpected build version", result.stderr)
        self.assertFalse((self.output / "result.txt").exists())

    def test_synthetic_compile_orchestration_and_hashes(self):
        result = self.invoke()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("COMPILE_ONLY_PASS: 8 owner objects", (self.output / "result.txt").read_text())
        invocations = [
            json.loads(line)
            for line in (self.output / "mock-invocations.jsonl").read_text().splitlines()
        ]
        self.assertEqual(len(invocations), 8)
        for args, name in zip(invocations, NAMES):
            self.assertEqual(args[args.index("-module-name") + 1], name)
            self.assertEqual(args[args.index("-target") + 1], "arm64-apple-ios18.0")
            self.assertEqual(args[args.index("-swift-version") + 1], "5")
            self.assertEqual(args[args.index("-sdk") + 1], str(self.sdk))
            self.assertEqual(args[args.index("-resource-dir") + 1], str(self.resources))
            self.assertIn("-emit-object", args)
            self.assertFalse(Path(args[args.index("-module-cache-path") + 1]).exists())
            self.assertNotIn("-emit-executable", args)
            if name.startswith("OwnerSymbols"):
                self.assertIn("-O", args)
                self.assertNotIn("-parse-as-library", args)
            else:
                self.assertIn("-parse-as-library", args)
                self.assertIn("-Onone", args)
                self.assertIn("-whole-module-optimization", args)
                self.assertIn(str(self.output / "OwnerClientNamespace.swift"), args)
            has_real_clock = any(arg.endswith("/tests/swiftui/AnimationClock.swift") for arg in args)
            self.assertEqual(has_real_clock, name == "OwnerKeyPress")
            self.assertEqual((self.output / f"{name}.imports").read_text(), "_syntheticA\n_syntheticB\n")
        namespace = self.output / "OwnerClientNamespace.swift"
        self.assertEqual(namespace.read_text().splitlines()[-1], "struct SwiftUIClient {}")
        hashes = (self.output / "artifacts.sha256").read_text().splitlines()
        self.assertEqual(len(hashes), 25)
        for line in hashes:
            expected, name = line.split("  ", 1)
            self.assertEqual(hashlib.sha256((self.output / name).read_bytes()).hexdigest(), expected)
        self.assertEqual(len((self.output / "sources.sha256").read_text().splitlines()), 9)


if __name__ == "__main__":
    unittest.main()

"""Synthetic orchestration checks only: no Apple SDK or compiler."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("compile.sh")
FAKE_XCRUN = r'''#!/usr/bin/env python3
import json, os, struct, sys
from pathlib import Path
args = sys.argv[1:]
with open(os.environ["MOCK_LOG"], "a") as log:
    log.write(json.dumps(args)+"\n")
sdk = os.environ["MOCK_SDK_VERSION"]
if args == ["--sdk", "iphoneos", "--show-sdk-path"]:
    print(os.environ["MOCK_SDK"])
elif args == ["--sdk", "iphoneos", "--show-sdk-version"]:
    print(sdk)
elif args == ["--sdk", "iphoneos", "swiftc", "--version"]:
    print("synthetic compiler (never Xcode)")
elif args[:3] == ["--sdk", "iphoneos", "swiftc"]:
    assert "-emit-executable" not in args and "-emit-library" not in args
    if "-emit-module" in args:
        assert "-emit-object" not in args
        Path(args[args.index("-emit-module-path")+1]).write_text("synthetic module")
    else:
        assert "-emit-object" in args
        dst = Path(args[args.index("-o")+1])
        if dst.stem == os.environ.get("MOCK_FAIL"):
            raise SystemExit(1)
        dst.write_bytes(struct.pack("<4I",0xfeedfacf,0x0100000c,0,1))
        dst.with_suffix(".minimum").write_text(args[args.index("-target")+1].split("ios")[1])
elif args[:2] == ["vtool","-show-build"]:
    minimum = Path(args[2]).with_suffix(".minimum").read_text()
    print("platform IOS\nminos "+minimum+"\nsdk "+sdk)
elif args[:2] in (["nm","-uj"],["nm","-gjU"]):
    print("_synthetic")
else:
    raise SystemExit("unreviewed invocation: "+repr(args))
'''

class CompileOnlyTest(unittest.TestCase):
    def run_mock(self, expected, actual, fail=None):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            tool = root / "xcrun"
            tool.write_text(FAKE_XCRUN)
            tool.chmod(0o700)
            log = root / "log.jsonl"
            out = root / "reports"
            sdk = root / "synthetic-sdk"
            sdk.mkdir()
            env = dict(os.environ, PATH=str(root)+os.pathsep+os.environ["PATH"],
                       MOCK_LOG=str(log), MOCK_SDK=str(sdk), MOCK_SDK_VERSION=actual)
            if fail:
                env["MOCK_FAIL"] = fail
            result = subprocess.run(["bash",str(SCRIPT),expected,str(out)], env=env,
                                    text=True,capture_output=True)
            calls = [json.loads(x) for x in log.read_text().splitlines()] if log.exists() else []
            files = {f.name:f.read_text() for f in out.iterdir()} if out.is_dir() else {}
            return result,calls,files

    def test_both_reviewed_versions_compile_only(self):
        for sdk in ("18.5","26.5"):
            with self.subTest(sdk=sdk):
                result,calls,files = self.run_mock(sdk,sdk)
                self.assertEqual(result.returncode,0,result.stderr)
                objects = [c for c in calls if "-emit-object" in c]
                modules = [c for c in calls if "-emit-module" in c]
                self.assertEqual(len(objects),15)
                self.assertEqual(len(modules),1)
                self.assertEqual(sum("arm64-apple-ios16.0" in c for c in objects),7)
                self.assertEqual(sum("arm64-apple-ios18.0" in c for c in objects),8)
                modules_by_name = {c[c.index("-module-name")+1]: c for c in objects}
                for module, source in (
                    ("OmniKitOwnerRangeSetProvider", "Tweaks/Compatibility/SwiftCore/RangeSet.swift"),
                    ("OmniKitOwnerJSONConfigurationProvider", "Tweaks/Compatibility/Foundation/JSONDecoderConfiguration.swift"),
                    ("OwnerUnitCurveProvider", "Tweaks/Compatibility/SwiftUI/UnitCurve.swift"),
                    ("OwnerSpringProvider", "Tweaks/Compatibility/SwiftUI/Spring.swift"),
                    ("OwnerKeyframeMathProvider", "Tweaks/Compatibility/SwiftUI/KeyframeTimeline.swift"),
                ):
                    args = modules_by_name[module]
                    self.assertIn(source, args)
                    self.assertIn("arm64-apple-ios16.0", args)
                    self.assertNotIn("-module-abi-name", args)
                    self.assertNotIn("-parse-stdlib", args)
                self.assertEqual(sum("PASS" in row for row in files["summary.tsv"].splitlines()),15)
                self.assertTrue(all(f.endswith((".imports",".defined",".platform",".version",".tsv"))
                                    for f in files))
                self.assertTrue(all(not Path(c[c.index("-o")+1]).exists() for c in objects))

    def test_independent_failure_still_compiles_others(self):
        result,calls,files = self.run_mock("18.5","18.5","OwnerTextRenderer")
        self.assertEqual(result.returncode,1)
        self.assertEqual(sum("-emit-object" in c for c in calls),15)
        self.assertIn("OwnerTextRenderer\t18.0\tFAIL",files["summary.tsv"])
        self.assertIn("OwnerSymbolsContract\t16.0\tPASS",files["summary.tsv"])

    def test_wrong_version_fails_before_output(self):
        result,calls,files = self.run_mock("18.5","26.5")
        self.assertEqual(result.returncode,2)
        self.assertEqual(files,{})
        self.assertFalse(any("-emit-object" in c for c in calls))

if __name__ == "__main__":
    unittest.main()

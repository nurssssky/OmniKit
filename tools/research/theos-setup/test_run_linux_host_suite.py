"""Offline launcher checks; the optional integration guard requires real host Swift."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


RUNNER = Path(__file__).with_name("run_linux_host_suite.py")


class LinuxHostSuiteTests(unittest.TestCase):
    def invoke(self, *args, runner=RUNNER):
        return subprocess.run([sys.executable, runner, *args], capture_output=True, text=True)

    def test_explicit_allowlist(self):
        result = self.invoke("--list")
        self.assertEqual(result.returncode, 0)
        names = result.stdout.splitlines()
        self.assertEqual(len(names), len(set(names)))
        self.assertIn("swiftui/textselection", names)
        self.assertIn("foundation/url-ports", names)
        self.assertIn("swiftcore/string-validation", names)
        extra_reviewed = {"uikit/trait-cancellation-linux", "concurrency/discarding-lifecycle"}
        self.assertTrue(extra_reviewed.issubset(names))
        self.assertTrue(all(name.startswith(("swiftui/", "foundation/", "swiftcore/"))
                            or name in extra_reviewed for name in names))
        root = RUNNER.resolve().parents[3]
        for name in names:
            area, test = name.split("/")
            self.assertTrue((root / "tests" / area / f"test-{test}-host.sh").is_file(), name)
        self.assertNotEqual(self.invoke("--only", "uikit/trait-registration").returncode, 0)

    def test_missing_compiler_is_not_a_pass(self):
        result = self.invoke("--only", "swiftui/textselection")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("HOST_SUITE_PASS", result.stdout)

    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux host required")
    def test_wrong_target_rejected_before_tests(self):
        with tempfile.TemporaryDirectory() as work:
            compiler = Path(work) / "wrong-target"
            compiler.write_text('#!/bin/sh\necho \'{"target":{"triple":"arm64-apple-ios16.0"}}\'\n')
            compiler.chmod(0o700)
            result = self.invoke("--swiftc", compiler)
            self.assertEqual(result.returncode, 2)
            self.assertIn("expected a Linux host compiler", result.stderr)
            self.assertNotIn("HOST_PREFLIGHT_PASS", result.stdout)

    @unittest.skipUnless(os.environ.get("OMNIKIT_TEST_LINUX_SWIFTC"), "explicit Linux Swift required")
    def test_child_failure_stops_remaining_suites(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            runner = root / "tools/research/theos-setup" / RUNNER.name
            runner.parent.mkdir(parents=True)
            shutil.copyfile(RUNNER, runner)
            tests = root / "tests/foundation"
            tests.mkdir(parents=True)
            (tests / "test-json-configuration-host.sh").write_text("exit 7\n")
            (tests / "test-url-ports-host.sh").write_text("echo SECOND_SUITE_RAN\n")
            result = self.invoke("--swiftc", os.environ["OMNIKIT_TEST_LINUX_SWIFTC"],
                                 "--only", "foundation/json-configuration",
                                 "--only", "foundation/url-ports", runner=runner)
            self.assertEqual(result.returncode, 1)
            self.assertIn("status=7 passed=0 not_run=1", result.stderr)
            self.assertNotIn("SECOND_SUITE_RAN", result.stdout)
            self.assertNotIn("HOST_SUITE_PASS", result.stdout)


if __name__ == "__main__":
    unittest.main()

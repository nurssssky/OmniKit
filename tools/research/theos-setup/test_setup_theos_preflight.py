"""Synthetic read-only checks for the pinned legacy toolchain preflight."""

import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("setup-theos.sh")
BASH = shutil.which("bash")
SWIFT_INTERFACE = "usr/lib/swift/Swift.swiftmodule/arm64-apple-ios.swiftinterface"
SWIFTUI_INTERFACE = (
    "System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/"
    "arm64-apple-ios.swiftinterface"
)
RELEASE = "Swift version 5.8 (swift-5.8-RELEASE)"


class TheosPreflightTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="legacy-preflight-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.theos = self.root / "synthetic Theos"
        self.home = self.root / "synthetic home"
        self.home.mkdir()
        self.path = self.root / "mock host tools"
        self.path.mkdir()
        # --check may look these up but must never execute a provisioning tool.
        for name in ("git", "curl", "tar", "xz", "sha256sum", "make", "fakeroot",
                     "dpkg-deb", "perl", "python3"):
            self.executable(self.path / name, "exit 97\n")
        # The previous preflight piped version output through head. Keep this
        # local filter available so regressions fail for the right reason.
        (self.path / "head").symlink_to(shutil.which("head"))
        self.write(self.theos / "makefiles/common.mk", "# synthetic fixture\n")
        self.sdk = self.theos / "sdks/iPhoneOS16.5.sdk"
        self.write(self.sdk / "SDKSettings.plist", "synthetic settings\n")
        for relative in (SWIFT_INTERFACE, SWIFTUI_INTERFACE):
            self.write(self.sdk / relative, "// synthetic interface; never compiled\n")
        self.driver = self.theos / "toolchain/swift/bin/swiftc"
        self.frontend = self.theos / "toolchain/linux/iphone/bin/swift-frontend"
        self.version_command(self.driver, "--version", RELEASE + "\nTarget: x86_64-unknown-linux-gnu")
        self.version_command(self.frontend, "-version", RELEASE + "\nTarget: arm64-apple-ios")

    def write(self, file, content):
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content, encoding="utf-8")

    def executable(self, file, body):
        self.write(file, "#!/bin/sh\n" + body)
        file.chmod(0o700)

    def version_command(self, file, option, output, status=0):
        self.executable(file, f'[ "$#" -eq 1 ] && [ "$1" = {shlex.quote(option)} ] || exit 98\n'
                        f"printf '%s\\n' {shlex.quote(output)}\nexit {status}\n")

    def check(self):
        self.assertIsNotNone(BASH)
        return subprocess.run(
            [BASH, str(SCRIPT.resolve()), "--check", "--dir", str(self.theos)],
            env={**os.environ, "PATH": str(self.path), "HOME": str(self.home), "LC_ALL": "C"},
            text=True, capture_output=True, check=False,
        )

    def assert_preflight_failure(self, detail):
        result = self.check()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(detail, result.stdout + result.stderr)

    def test_pinned_shape_passes_read_only(self):
        before = {p: p.stat().st_mtime_ns for p in self.root.rglob("*") if p.is_file()}
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("[ok] Swift 5.8 driver", result.stdout)
        self.assertIn("[ok] Swift 5.8 release frontend", result.stdout)
        self.assertIn("[ok] iPhoneOS16.5.sdk", result.stdout)
        self.assertEqual(before, {p: p.stat().st_mtime_ns
                                 for p in self.root.rglob("*") if p.is_file()})

    def test_empty_legacy_directory_fails(self):
        for relative in (SWIFT_INTERFACE, SWIFTUI_INTERFACE, "SDKSettings.plist"):
            (self.sdk / relative).unlink()
        self.assert_preflight_failure("SDKSettings.plist or SDKSettings.json")

    def test_each_missing_or_empty_required_interface_fails(self):
        for relative in (SWIFT_INTERFACE, SWIFTUI_INTERFACE):
            path = self.sdk / relative
            original = path.read_text()
            with self.subTest(relative=relative, state="missing"):
                path.unlink()
                self.assert_preflight_failure(relative)
            with self.subTest(relative=relative, state="empty"):
                path.touch()
                self.assert_preflight_failure(relative)
            path.write_text(original)

    def test_json_sdk_settings_and_compatible_driver_patch_version(self):
        (self.sdk / "SDKSettings.plist").unlink()
        self.write(self.sdk / "SDKSettings.json", "{}\n")
        self.version_command(self.driver, "--version", "Swift version 5.8.1 (swift-5.8.1-RELEASE)")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_rejects_successful_wrong_driver(self):
        for wrong in ("Swift version 6.4.4 (swift-6.4.4-RELEASE)", "Swift version 5.80",
                      "unrelated tool"):
            with self.subTest(wrong=wrong):
                self.version_command(self.driver, "--version", wrong)
                self.assert_preflight_failure("expected Swift 5.8")

    def test_rejects_successful_wrong_release_frontend(self):
        for wrong in ("Swift version 5.10", "Swift version 5.8.1 (swift-5.8.1-RELEASE)",
                      "Swift version 5.8 (swift-5.8-DEVELOPMENT-SNAPSHOT)"):
            with self.subTest(wrong=wrong):
                self.version_command(self.frontend, "-version", wrong)
                self.assert_preflight_failure("expected Swift 5.8 release frontend")

    def test_failing_driver_or_frontend_does_not_pass_on_version_text(self):
        for file, option, tool in ((self.driver, "--version", "driver"),
                                   (self.frontend, "-version", "frontend")):
            with self.subTest(tool=tool):
                self.version_command(file, option, RELEASE, status=1)
                self.assert_preflight_failure(f"Swift {tool} exists but failed to run")
                self.version_command(file, option, RELEASE)


if __name__ == "__main__":
    unittest.main()

"""Synthetic guards for host-only setup; no external fetch or native runtime."""
from contextlib import redirect_stderr
import hashlib
import io
from pathlib import Path
import tarfile
import tempfile
import unittest
from unittest.mock import patch

import setup_host_toolchain as setup


class HostSetupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.cache = self.root / ".omnikit-toolchain-cache"
        self.repo = self.root / "checkout"
        self.repo.mkdir()

    def test_explicit_mode_and_full_recipe_unchanged(self):
        self.assertFalse(setup.parse_args(["--dir", str(self.cache)]).download)
        self.assertTrue(setup.parse_args(["--dir", str(self.cache), "--check"]).check)
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            setup.parse_args(["--dir", str(self.cache), "--check", "--download"])
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            setup.parse_args(["--dir", str(self.cache), "--sdk-from", "anything"])
        original = (Path(__file__).parent / "setup-theos.sh").read_text()
        self.assertIn(f'SWIFT_URL="{setup.SWIFT_URL}"', original)
        self.assertIn(f'SWIFT_SHA256="{setup.SWIFT_SHA}"', original)

    def test_cache_path_and_protected_layout_guards(self):
        self.assertEqual(setup.validate_cache(self.cache, self.repo), self.cache)
        for path in (Path("relative/.omnikit-toolchain-cache"), self.root / "other", self.repo / self.cache.name):
            with self.subTest(path=path), self.assertRaises(ValueError):
                setup.validate_cache(path, self.repo)
        self.cache.symlink_to(self.repo, target_is_directory=True)
        with self.assertRaises(ValueError):
            setup.validate_cache(self.cache, self.repo)
        self.cache.unlink()
        for suffix in ("theos/.git", "theos/sdks", "theos/vendor", "theos/toolchain/linux/iphone"):
            path = self.cache / suffix
            path.mkdir(parents=True)
            with self.subTest(suffix=suffix), self.assertRaises(ValueError):
                setup.validate_cache(self.cache, self.repo)
            path.rmdir()

    def test_offline_archive_skip_and_bad_pin_fail_closed(self):
        local, external = self.root / "local", self.root / "external"
        data = b"synthetic pinned bytes"
        digest = hashlib.sha256(data).hexdigest()
        with patch.object(setup, "download") as fetch:
            with self.assertRaises(ValueError):
                setup.locate_archive(local, external, digest, len(data), setup.SWIFT_URL)
            external.write_bytes(data)
            self.assertEqual(setup.locate_archive(local, external, digest, len(data), setup.SWIFT_URL, True), external)
            local.write_bytes(b"corrupt")
            with self.assertRaises(ValueError):
                setup.locate_archive(local, external, digest, len(data), setup.SWIFT_URL, True)
            fetch.assert_not_called()
        with self.assertRaises(ValueError):
            setup.download("https://example.invalid/unpinned", local, digest)

    def tar_archive(self, extra=None):
        path = self.root / "fixture.tar.xz"
        with tarfile.open(path, "w:xz") as tar:
            for name in ("linux/host/bin/swift-driver", "linux/iphone/bin/swiftc"):
                value = b"test-only compiler data"
                item = tarfile.TarInfo(name)
                item.mode = 0o755
                item.size = len(value)
                tar.addfile(item, io.BytesIO(value))
            link = tarfile.TarInfo("linux/host/bin/swiftc")
            link.type = tarfile.SYMTYPE
            link.linkname = "swift-driver"
            tar.addfile(link)
            if extra is not None:
                tar.addfile(extra)
        return path

    def test_host_filter_existing_skip_and_tamper(self):
        archive = self.tar_archive()
        destination = self.root / "stage"
        destination.mkdir()
        self.assertEqual(setup.audit_host(archive, destination, True, None), (3, 2))
        host = destination / "linux/host/bin/swift-driver"
        self.assertTrue(host.is_file())
        self.assertFalse((destination / "linux/iphone").exists())
        timestamp = host.stat().st_mtime_ns
        self.assertEqual(setup.audit_host(archive, destination, False, None), (3, 2))
        self.assertEqual(host.stat().st_mtime_ns, timestamp)
        host.write_bytes(b"modified")
        with self.assertRaises(ValueError):
            setup.audit_host(archive, destination, False, None)

    def test_archive_rejects_sdk_traversal_and_cross_host_link(self):
        for name in ("linux/host/../escape", "linux/host/SDKSettings.json", "/absolute"):
            destination = self.root / "stage"
            destination.mkdir(exist_ok=True)
            with self.subTest(name=name), self.assertRaises((ValueError, tarfile.TarError)):
                setup.audit_host(self.tar_archive(tarfile.TarInfo(name)), destination, True, None)
        link = tarfile.TarInfo("linux/host/bin/bad")
        link.type = tarfile.SYMTYPE
        link.linkname = "../../iphone/bin/swiftc"
        with self.assertRaises((ValueError, tarfile.TarError)):
            setup.audit_host(self.tar_archive(link), self.root / "stage", True, None)
        self.assertFalse((self.root / "stage/linux/iphone").exists())

    def test_cached_deb_skip_and_check_only(self):
        (self.cache / "debian-packages").mkdir(parents=True)
        archives = self.root / "archives"
        archives.mkdir()
        data = b"synthetic package"
        digest = hashlib.sha256(data).hexdigest()
        (archives / "sample.deb").write_bytes(data)
        with patch.object(setup, "download") as fetch:
            with self.assertRaises(ValueError):
                setup.debian_archive("sample.deb", digest, "unused", self.cache, archives, check=True)
            target = setup.debian_archive("sample.deb", digest, "unused", self.cache, archives)
            timestamp = target.stat().st_mtime_ns
            self.assertEqual(setup.debian_archive("sample.deb", digest, "unused", self.cache, archives, check=True), target)
            self.assertEqual(timestamp, target.stat().st_mtime_ns)
            fetch.assert_not_called()

    def test_existing_cache_file_no_overwrite(self):
        target = self.root / "wrapper"
        with self.assertRaises(ValueError):
            setup.install_file(target, "expected\n", 0o700, True)
        self.assertFalse(target.exists())
        setup.install_file(target, "expected\n", 0o700, False)
        timestamp = target.stat().st_mtime_ns
        setup.install_file(target, "expected\n", 0o700, False)
        self.assertEqual(target.stat().st_mtime_ns, timestamp)
        with self.assertRaises(ValueError):
            setup.install_file(target, "different\n", 0o700, False)
        self.assertEqual(target.read_text(), "expected\n")


if __name__ == "__main__":
    unittest.main()

"""Output-path safety tests for the owned compile-only TextSelection link runner."""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

RUNNER = Path(__file__).with_name("test-textselection-link.sh")


class TextSelectionLinkOutputTests(unittest.TestCase):
    def invoke(self, scenario):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            repo = root / "repo"
            script = repo / "tests/swiftui/test-textselection-link.sh"
            script.parent.mkdir(parents=True)
            shutil.copyfile(RUNNER, script)
            libraries = root / "staged"
            libraries.mkdir()
            for name in ("libOmniKitSwiftCore.dylib", "libOmniKitSwiftUITextSelection.dylib"):
                (libraries / name).write_bytes(b"disposable staged bytes")
            destination = root / "retained"
            sentinel = root / "sentinel"
            sentinel.write_bytes(b"must remain untouched")
            if scenario == "existing-file":
                destination.write_bytes(b"must remain untouched")
            elif scenario == "hardlink":
                os.link(sentinel, destination)
            elif scenario in ("empty-dir", "nonempty-dir"):
                destination.mkdir()
                if scenario == "nonempty-dir":
                    (destination / "keep").write_bytes(b"must remain untouched")
            elif scenario == "symlink":
                destination.symlink_to(sentinel)
            elif scenario == "dangling-symlink":
                destination.symlink_to(root / "absent")
            elif scenario == "checkout":
                destination = repo / "retained"
            elif scenario == "staged":
                destination = libraries / "retained"
            elif scenario == "checkout-alias":
                alias = root / "checkout-symlink"
                alias.symlink_to(repo, target_is_directory=True)
                destination = alias / "retained"
            elif scenario == "missing-parent":
                destination = root / "absent" / "retained"
            elif scenario == "file-parent":
                destination = sentinel / "retained"
            toolchain = root / "toolchain"
            compiler = toolchain / "toolchain/linux/iphone/bin/swiftc"
            compiler.parent.mkdir(parents=True)
            compiler.write_text('#!/bin/sh\n: > "$COMPILER_CALLED"\nexit 77\n')
            compiler.chmod(0o755)
            objdump = root / "llvm-objdump"
            # Synthetic headers are an inert preflight stub; actual linking
            # never happens and the compiler deliberately exits 77.
            objdump.write_text(
                "#!/bin/sh\n"
                "name=\"${3##*/}\"\n"
                "case \"$2\" in\n"
                "  --dylib-id) printf '@rpath/%s\\n' \"$name\" ;;\n"
                "  --private-header) echo 'ARM64 DYLIB NOUNDEFS TWOLEVEL NO_REEXPORTED_DYLIBS' ;;\n"
                "  --private-headers) : ;;\n"
                "  --dylibs-used)\n"
                "    printf '%s (compatibility version 0)\\n' \"@rpath/$name\" /usr/lib/swift/libswiftCore.dylib /usr/lib/swift/libswiftDarwin.dylib /usr/lib/libSystem.B.dylib\n"
                "    if [ \"$name\" = libOmniKitSwiftUITextSelection.dylib ]; then printf '%s (compatibility version 0)\\n' @rpath/libOmniKitSwiftCore.dylib; fi ;;\n"
                "  *) exit 99 ;;\n"
                "esac\n"
            )
            objdump.chmod(0o755)
            called = root / "compiler-called"
            env = {**os.environ, "THEOS": str(toolchain), "LD64_LLD": "/unused",
                   "COMPILER_CALLED": str(called), "PATH": f"{root}:{os.environ['PATH']}",
                   "TMPDIR": temp}
            cmd = ["bash", str(script), str(libraries)]
            if scenario != "temporary-only":
                cmd.append(str(destination) if scenario != "empty-argument" else "")
            result = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=10)
            self.assertEqual(sentinel.read_bytes(), b"must remain untouched")
            if scenario in ("existing-file", "hardlink"):
                self.assertEqual(destination.read_bytes(), b"must remain untouched")
            if scenario == "nonempty-dir":
                self.assertEqual((destination / "keep").read_bytes(), b"must remain untouched")
            if scenario == "symlink":
                self.assertTrue(destination.is_symlink())
                self.assertEqual(destination.resolve(), sentinel)
            if scenario == "dangling-symlink":
                self.assertTrue(destination.is_symlink())
                self.assertFalse((root / "absent").exists())
            for name in ("libOmniKitSwiftCore.dylib", "libOmniKitSwiftUITextSelection.dylib"):
                self.assertEqual((libraries / name).read_bytes(), b"disposable staged bytes")
            self.assertNotIn("TEXT_SELECTION_OWNER_LINK_PASS", result.stdout)
            self.assertNotIn("TEXT_SELECTION_OWNER_ARTIFACT_RETAINED", result.stdout)
            return result, called.exists(), destination.exists()

    def test_existing_destination_rejected_unchanged(self):
        for scenario in ("existing-file", "hardlink", "empty-dir", "nonempty-dir",
                         "symlink", "dangling-symlink"):
            with self.subTest(scenario=scenario):
                result, called, _ = self.invoke(scenario)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertFalse(called)

    def test_destination_outside_inputs_and_existing_parent_required(self):
        for scenario in ("checkout", "staged", "checkout-alias", "missing-parent", "file-parent", "empty-argument"):
            with self.subTest(scenario=scenario):
                result, called, retained = self.invoke(scenario)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(called)
                self.assertFalse(retained)

    def test_new_and_legacy_temporary_path_reach_compiler(self):
        for scenario in ("new", "temporary-only"):
            with self.subTest(scenario=scenario):
                result, called, retained = self.invoke(scenario)
                self.assertEqual(result.returncode, 77, result.stderr)
                self.assertTrue(called)
                # No retained output on compilation failure.
                self.assertFalse(retained)


if __name__ == "__main__":
    unittest.main()

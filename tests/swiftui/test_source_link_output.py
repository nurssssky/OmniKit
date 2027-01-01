"""Synthetic host source-link output preflight, without a real SDK or compiler."""
import os
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPTS = tuple(Path(__file__).with_name(name) for name in (
    'build-gesture-attachment-source.sh', 'build-scroll-observation-source.sh'))


class SourceLinkOutputTests(unittest.TestCase):
    def run_builder(self, script, scenario):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            repo = root / 'synthetic-repo'
            source_dir = repo / 'Tweaks/Compatibility/SwiftUI'
            source_dir.mkdir(parents=True)
            for name in ('GestureAttachment.swift', 'CoordinateSpaceProtocol.swift', 'GestureCoordinateSpace.swift',
                         'UIGestureRecognizerRepresentable.swift', 'ScrollAttachment.swift', 'ScrollGeometry.swift',
                         'ScrollPhase.swift', 'ScrollPhaseIdleConfirmation.swift'):
                (source_dir / name).write_text('inert synthetic source\n')
            fixture = root / 'fixture.swift'
            fixture.write_text('inert synthetic fixture\n')

            toolchain = root / 'toolchain'
            bin_dir = toolchain / 'toolchain/linux/iphone/bin'
            bin_dir.mkdir(parents=True)
            (toolchain / 'sdks/iPhoneOS16.5.sdk').mkdir(parents=True)
            (bin_dir.parent / 'lib/swift').mkdir(parents=True)
            runtime = bin_dir.parent / 'lib/clang/13.0.0/lib/darwin/libclang_rt.ios.a'
            runtime.parent.mkdir(parents=True)
            runtime.write_bytes(b'fake runtime, never linked')
            for name in ('swiftc', 'ld', 'ld64.lld'):
                stub = bin_dir / name
                stub.write_text('#!/bin/sh\n: > "$SYNTHETIC_COMPILER_CALLED"\nexit 77\n')
                stub.chmod(0o755)

            destination = root / 'output'
            target = destination
            sentinel = b'untouched disposable sentinel\n'
            if scenario not in ('new', 'nested-new'):
                destination.mkdir()
            if scenario == 'nested-new':
                destination = root / 'not-yet-created' / 'output'
                target = destination
            if scenario == 'nonempty':
                (destination / 'source-sha256.txt').write_bytes(sentinel)
            if scenario in ('symlink', 'symlink-empty', 'dangling-symlink'):
                target = root / 'output-data'
                destination.rmdir()
                if scenario != 'dangling-symlink':
                    target.mkdir()
                if scenario == 'symlink':
                    (target / 'source-sha256.txt').write_bytes(sentinel)
                destination.symlink_to(target, target_is_directory=True)
            if scenario == 'inside-checkout':
                destination = repo / 'out'
                target = destination
            called = root / 'compiler-called'
            env = {**os.environ, 'THEOS': str(toolchain), 'LD64_LLD': str(bin_dir / 'ld64.lld'),
                   'SYNTHETIC_COMPILER_CALLED': str(called), 'TMPDIR': scratch}
            env.pop('OMNIKIT_SCROLL_MODULE_CACHE', None)
            result = subprocess.run(['bash', str(script), str(repo), str(fixture), str(destination)],
                                    env=env, text=True, capture_output=True, timeout=10)
            fingerprint = target / 'source-sha256.txt'
            return result, called.exists(), fingerprint.read_bytes() if fingerprint.exists() else None, sentinel, target.exists()

    def test_existing_artifacts_and_destination_symlink_never_overwritten(self):
        for script in SCRIPTS:
            for scenario in ('nonempty', 'symlink'):
                with self.subTest(script=script.name, scenario=scenario):
                    result, called, content, sentinel, _ = self.run_builder(script, scenario)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertEqual(content, sentinel)
                    self.assertFalse(called)
                    self.assertNotIn('_HOST_LINK_PASS', result.stdout)

    def test_empty_and_dangling_destination_symlinks_are_rejected(self):
        for script in SCRIPTS:
            for scenario in ('symlink-empty', 'dangling-symlink'):
                with self.subTest(script=script.name, scenario=scenario):
                    result, called, content, _, target_exists = self.run_builder(script, scenario)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertFalse(called)
                    self.assertIsNone(content)
                    self.assertEqual(target_exists, scenario == 'symlink-empty')

    def test_checkout_output_rejected_before_compilation(self):
        for script in SCRIPTS:
            with self.subTest(script=script.name):
                result, called, content, _, _ = self.run_builder(script, 'inside-checkout')
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(called)
                self.assertIsNone(content)

    def test_new_and_empty_output_reach_compiler(self):
        for script in SCRIPTS:
            for scenario in ('new', 'nested-new', 'empty'):
                with self.subTest(script=script.name, scenario=scenario):
                    result, called, content, _, _ = self.run_builder(script, scenario)
                    self.assertEqual(result.returncode, 77, result.stderr)
                    self.assertTrue(called)
                    self.assertIn(b'fixture.swift', content)
                    self.assertNotIn('_HOST_LINK_PASS', result.stdout)


if __name__ == '__main__':
    unittest.main()

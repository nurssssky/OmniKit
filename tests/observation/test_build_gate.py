"""Exercise the local build gate with inert synthetic tool output only."""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


GATE = Path(__file__).with_name('test-build-gate.sh')


class ObservationBuildGateTests(unittest.TestCase):
    def run_gate(self, scenario):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            scripts = root / 'tests/observation'
            scripts.mkdir(parents=True)
            shutil.copyfile(GATE, scripts / GATE.name)
            (root / 'Tweaks/Compatibility/Observation').mkdir(parents=True)
            # This is a fake fixture, never the repository's survey contents.
            report = root / 'docs/research/claude-observation-coverage-2026-12-08.json'
            report.parent.mkdir(parents=True)
            report.write_text(json.dumps({'missing_weak_only': ['_synthetic_async_export']}))
            commands = root / 'bin'
            commands.mkdir()
            make = commands / 'make'
            make.write_text('#!/bin/sh\nexit 0\n')
            nm = commands / 'nm'
            nm.write_text('''#!/usr/bin/env python3
import os, sys
from pathlib import Path
path = sys.argv[-1]
scenario = os.environ['SYNTHETIC_SCENARIO']
if '/obj-async/' in path:
    print('0000 T _synthetic_async_export')
    sys.exit(0)
assert '/obj/debug/' in path
state = Path(os.environ['SYNTHETIC_STATE'])
count = int(state.read_text()) + 1 if state.exists() else 1
state.write_text(str(count))
if scenario == 'first-fails' and count == 1 or scenario == 'second-fails' and count == 2:
    print('synthetic nm failed', file=sys.stderr)
    sys.exit(1)
if scenario == 'empty':
    sys.exit(0)
if scenario == 'forbidden':
    print('0000 T _$s11Observation12ObservationsSynthetic')
else:
    print('0000 T _synthetic_default_export')
''')
            for path in (make, nm):
                path.chmod(0o755)
            env = {**os.environ, 'PATH': str(commands) + os.pathsep + os.environ['PATH'],
                   'THEOS': str(root / 'unused-toolchain'), 'TMPDIR': scratch,
                   'SYNTHETIC_SCENARIO': scenario, 'SYNTHETIC_STATE': str(root / 'nm-count')}
            return subprocess.run(['sh', str(scripts / GATE.name)], env=env, text=True,
                                  capture_output=True, timeout=10)

    def test_valid_listings_pass(self):
        result = self.run_gate('valid')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('PASS: default excludes async exports', result.stdout)

    def test_failed_default_nm_is_not_absence(self):
        for scenario in ('first-fails', 'second-fails'):
            with self.subTest(scenario=scenario):
                result = self.run_gate(scenario)
                self.assertNotEqual(result.returncode, 0)
                self.assertNotIn('PASS:', result.stdout)

    def test_empty_default_listing_is_not_absence(self):
        result = self.run_gate('empty')
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn('PASS:', result.stdout)

    def test_forbidden_export_still_rejected(self):
        result = self.run_gate('forbidden')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('async Observation present', result.stderr)


if __name__ == '__main__':
    unittest.main()

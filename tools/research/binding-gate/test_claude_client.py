from pathlib import Path
import tempfile
import unittest

from build_claude_client import COUNTS, collect, generate, recorded_imports, verify_embedded


class ClaudeClientTests(unittest.TestCase):
    def setUp(self):
        self.rows = [
            f"  (undefined) external _$s{library}{index} (from {library})"
            for library, count in COUNTS.items()
            for index in range(count)
        ]

    def test_weak_imports_do_not_become_required(self):
        self.rows.append("(undefined) weak external _$sWeak (from libswiftObservation)")
        groups = collect(self.rows)
        with tempfile.TemporaryDirectory() as output:
            generate(groups, Path(output))
            client = (Path(output) / "client.c").read_text()
            self.assertNotIn("_$sWeak", client)
            self.assertEqual(client.count("    &ref"), 39)
            self.assertIn("#ifdef CHECK_STORAGE\n    &storage,", client)
            self.assertIn("compatibility-version: 1.0", (Path(output) / "Symbols.tbd").read_text())
            self.assertIn("compatibility-version: 0.0", (Path(output) / "libswiftObservation.tbd").read_text())

    def test_duplicate_does_not_replace_missing_import(self):
        self.rows[-1] = self.rows[0]
        with self.assertRaises(ValueError):
            collect(self.rows)

    def test_exact_recorded_bindings_and_darwin_providers(self):
        groups = recorded_imports()
        self.assertEqual(len(set().union(*groups.values())), 39)
        self.assertIn('_$s6Darwin5errnos5Int32Vvg', groups['libswift_errno'])
        self.assertIn('_$s6Darwin7SIG_IGNyys5Int32VXCvg', groups['libswift_signal'])
        rows = [f"(undefined) external {symbol} (from {provider})"
                for library, symbols in groups.items()
                for provider in ['libOmniKitSymbols' if library == 'Symbols' else library]
                for symbol in symbols]
        verify_embedded(rows)
        for old, new in (('libOmniKitSymbols', 'Symbols'), ('libswift_signal', 'libswift_errno'),
                         ('SIG_IGN', 'SIG_BAD'), ('libswift_stdio', 'libswiftDarwin')):
            with self.subTest(old=old), self.assertRaises(ValueError):
                verify_embedded([row.replace(old, new) for row in rows])

    def test_embedded_install_names_and_address_owners(self):
        with tempfile.TemporaryDirectory() as output:
            directory = Path(output)
            generate(recorded_imports(), directory, embedded=True)
            client = (directory / 'client.c').read_text()
            self.assertEqual(client.count('    &ref'), 39)
            self.assertFalse((directory / 'core.tbd').exists())
            for name in COUNTS:
                provider = 'libOmniKitSymbols' if name == 'Symbols' else name
                self.assertIn(f"install-name: '@rpath/{provider}.dylib'",
                              (directory / f'{name}.tbd').read_text())
            for owner, count in (('libswiftDarwin', 6), ('libOmniKitSymbols', 16),
                                 ('libswiftObservation', 9), ('libswiftSynchronization', 8),
                                 ('libOmniKitStaticArrays', 1)):
                self.assertEqual(client.count(f'"{owner}.dylib"'), count)

import contextlib
import hashlib
import io
import json
import stat
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from macho_imports import parse_bindings
from static_import_inventory import build_inventory, main, read_export_list


DIGEST = "a" * 64
LIBRARIES = ["SwiftUI", "UIKit"]
# These are synthetic LLVM-formatted bind rows; no application is accessed.
BINDINGS = """__DATA __got 0x10 bind ptr 0 SwiftUI _shared weak_import
__DATA __got 0x18 bind ptr 0 SwiftUI _shared
__DATA __got 0x20 bind ptr 0 SwiftUI __leading
__DATA __got 0x28 bind ptr 0 SwiftUI _optional (weak import)
__DATA __got 0x30 bind ptr 0 UIKit _shared weak_import
__DATA __got 0x38 bind ptr 0 OtherLibrary _ignored
"""


def build(**kwargs):
    return build_inventory(BINDINGS, DIGEST, "arm64", LIBRARIES, **kwargs)


def survey():
    return {
        "input_sha256": DIGEST,
        "libraries": {
            "SwiftUI": {
                "total": 3,
                "unresolved_strong": ["shared"],
                "unresolved_weak_only": ["optional"],
            },
            "UIKit": {
                "total": 1,
                "unresolved_strong": [],
                "unresolved_weak_only": ["shared"],
            },
        },
    }


class StaticInventoryTests(unittest.TestCase):
    def test_strong_wins_per_library_and_no_unresolved_claim(self):
        report = build()
        rows = report["libraries"]
        self.assertEqual(rows["SwiftUI"]["strong"], ["_leading", "shared"])
        self.assertEqual(rows["SwiftUI"]["weak_only"], ["optional"])
        self.assertEqual(rows["SwiftUI"]["total"], 3)
        self.assertEqual(rows["UIKit"]["strong"], [])
        self.assertEqual(rows["UIKit"]["weak_only"], ["shared"])
        self.assertNotIn("OtherLibrary", rows)
        self.assertNotIn("recorded_unresolved", rows["SwiftUI"])
        self.assertNotIn("recorded_survey_sha256", report)

    def test_legacy_lazy_flags_are_cross_checked_by_exact_provider(self):
        # Reproduce LLVM's actual table formatting from an owned synthetic
        # Mach-O: lazy row lacks the explicit weak_import marker.
        legacy = """Bind table:
__DATA_CONST __got 0x10 pointer 0 SwiftUI _optional (weak_import)
__DATA_CONST __got 0x18 pointer 0 SwiftUI _strong
__DATA_CONST __got 0x20 pointer 0 SwiftUI _strong (weak_import)
Lazy bind table:
__DATA __la_symbol_ptr 0x30 SwiftUI _optional
__DATA __la_symbol_ptr 0x38 SwiftUI _required
__DATA __la_symbol_ptr 0x40 SwiftUI _strong
__DATA __la_symbol_ptr 0x48 UIKit _optional
Weak bind table:
"""
        nlist = """       (undefined) weak external _optional (from SwiftUI)
       (undefined) external _required (from SwiftUI)
       (undefined) weak external _strong (from SwiftUI)
       (undefined) external _optional (from UIKit)
"""
        # Existing callers without the optional mode retain historical results.
        self.assertFalse(parse_bindings(legacy, LIBRARIES)["SwiftUI"]["_optional"])
        report = build_inventory(legacy, DIGEST, "arm64", LIBRARIES, undefined_symbols=nlist)
        self.assertEqual(report["strength_evidence"], "legacy_bind_and_provider_qualified_nlist")
        rows = report["libraries"]
        self.assertEqual(rows["SwiftUI"]["strong"], ["required", "strong"])
        self.assertEqual(rows["SwiftUI"]["weak_only"], ["optional"])
        self.assertEqual(rows["UIKit"]["strong"], ["optional"])
        with self.assertRaisesRegex(ValueError, "undefined symbol cross-check"):
            build_inventory(legacy, DIGEST, "arm64", LIBRARIES)
        with self.assertRaisesRegex(ValueError, "unmarked lazy binding"):
            build_inventory(legacy, DIGEST, "arm64", LIBRARIES,
                            undefined_symbols=nlist.replace("(from SwiftUI)", "(from Different)"))

    def test_chained_weak_bits_are_authoritative(self):
        rows = [("SwiftUI", 1, "_shared"), ("SwiftUI", 0, "_shared"),
                ("SwiftUI", 1, "_weak"), ("UIKit", 1, "_shared")]
        chained = "  imports_count = 4\n" + "".join(
            f"dyld chained import[{i}]\n  lib_ordinal = 2 ({provider})\n"
            f"  weak_import = {weak}\n  name_offset = 100 ({symbol})\n"
            for i, (provider, weak, symbol) in enumerate(rows))
        report = build_inventory(chained, DIGEST, "arm64", LIBRARIES,
                                 undefined_symbols="")
        self.assertEqual(report["strength_evidence"], "chained_import_weak_bit")
        self.assertEqual(report["libraries"]["SwiftUI"]["strong"], ["shared"])
        self.assertEqual(report["libraries"]["SwiftUI"]["weak_only"], ["weak"])
        self.assertEqual(report["libraries"]["UIKit"]["weak_only"], ["shared"])

    def test_export_name_comparison_uses_exact_raw_macho_spelling(self):
        report = build(export_lists={"SwiftUI": ("fixture", {"_shared", "__leading", "optional"})})
        coverage = report["libraries"]["SwiftUI"]["export_list_name_coverage"]
        self.assertEqual(coverage["matched_strong"], ["_leading", "shared"])
        self.assertEqual(coverage["matched_weak_only"], [])
        self.assertEqual(coverage["not_listed_weak_only"], ["optional"])
        self.assertEqual(coverage["counts"]["matched_strong"], 2)
        self.assertNotIn("export_list_name_coverage", report["libraries"]["UIKit"])

    def test_matching_recorded_evidence_checks_class_and_name_subset(self):
        report = build(export_lists={"SwiftUI": ("fixture", {"_shared", "__leading"})},
                       recorded_survey=survey(), recorded_survey_sha256="b" * 64)
        self.assertEqual(report["recorded_survey_sha256"], "b" * 64)
        recorded = report["libraries"]["SwiftUI"]["recorded_unresolved"]
        self.assertEqual(recorded["unresolved_strong"], ["shared"])
        self.assertEqual(recorded["unresolved_weak_only"], ["optional"])
        self.assertEqual(recorded["export_list_name_coverage"]["matched_strong"], ["shared"])
        self.assertEqual(recorded["export_list_name_coverage"]["not_listed_weak_only"], ["optional"])

    def test_recorded_survey_requires_exact_digest_and_architecture(self):
        previous = survey()
        previous["input_sha256"] = "b" * 64
        with self.assertRaisesRegex(ValueError, "exact input"):
            build(recorded_survey=previous)
        previous = survey()
        previous["architecture"] = "arm64e"
        with self.assertRaisesRegex(ValueError, "architecture"):
            build(recorded_survey=previous)
        with self.assertRaisesRegex(ValueError, "requires arm64"):
            build_inventory(BINDINGS, DIGEST, "arm64e", LIBRARIES, recorded_survey=survey())

    def test_recorded_bad_count_class_and_incomplete_rows_are_rejected(self):
        for delta, message in [
            ({"total": 4}, "count differs"),
            ({"unresolved_strong": ["optional"]}, "classification differ"),
            ({"unresolved_weak_only": ["not_an_import"]}, "classification differ"),
            ({"unresolved_strong": ["shared", "shared"]}, "invalid"),
            ({"error": "failed lookup"}, "complete"),
        ]:
            with self.subTest(delta=delta):
                previous = survey()
                previous["libraries"]["SwiftUI"].update(delta)
                with self.assertRaisesRegex(ValueError, message):
                    build(recorded_survey=previous)

    def test_failed_or_ambiguous_binding_input_does_not_create_empty_inventory(self):
        with self.assertRaisesRegex(ValueError, "no imports"):
            build_inventory("Bind table:", DIGEST, "arm64", LIBRARIES)
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            build_inventory(BINDINGS + "__DATA __got 0x40 bind ptr 0 SwiftUI shared\n",
                            DIGEST, "arm64", LIBRARIES)
        with self.assertRaisesRegex(ValueError, "Expected 2 chained imports"):
            build_inventory("imports_count = 2\n", DIGEST, "arm64", LIBRARIES)
        with self.assertRaisesRegex(ValueError, "unselected library"):
            build(export_lists={"Other": ("fixture", {"_a"})})

    def test_export_list_and_cli_write_only_new_local_report(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            macho = directory / "owned-fixture"
            macho.write_bytes(b"synthetic file, objdump mocked")
            symbols = directory / "exports.txt"
            symbols.write_text("# Fixture names\n_shared\n_shared\n__leading\n")
            self.assertEqual(read_export_list(symbols),
                             (hashlib.sha256(symbols.read_bytes()).hexdigest(),
                              {"_shared", "__leading"}))
            wildcard = directory / "bad.txt"
            wildcard.write_text("_*\n")
            with self.assertRaisesRegex(ValueError, "exact name"):
                read_export_list(wildcard)
            output = directory / "report.json"
            args = ["static_import_inventory.py", "--macho", str(macho),
                    "--library", "SwiftUI", "--export-list", f"SwiftUI={symbols}",
                    "--output", str(output)]
            with patch.object(sys, "argv", args), \
                    patch("static_import_inventory.binding_text", return_value=BINDINGS) as llvm, \
                    contextlib.redirect_stdout(io.StringIO()):
                main()
            llvm.assert_called_once_with(macho, "arm64")
            report = json.loads(output.read_text())
            self.assertEqual(stat.S_IMODE(output.stat().st_mode) & 0o077, 0)
            self.assertEqual(report["input_sha256"], hashlib.sha256(macho.read_bytes()).hexdigest())
            self.assertEqual(report["libraries"]["SwiftUI"]["total"], 3)
            original = output.read_bytes()
            with patch.object(sys, "argv", args), \
                    patch("static_import_inventory.binding_text") as llvm, \
                    contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit):
                    main()
            llvm.assert_not_called()
            self.assertEqual(output.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()

import json
import subprocess
import sys
from pathlib import Path
import tempfile
import unittest

from report import report, read_expectations


class OwnedImportCoverage(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.imports = self.root / "imports"
        self.imports.mkdir()
        self.manifest = self.root / "manifest.txt"
        self.nm = self.root / "provider.nm"
        self.trie = self.root / "provider.trie"
        self.legacy = self.root / "legacy.txt"
        self.expected = self.root / "expected.json"
        self.write_names(self.manifest, "_OwnFeature", "_OtherFeature")
        self.write_names(self.nm, "_OwnFeature", "_OtherFeature")
        self.write_trie("_OwnFeature", "_OtherFeature")
        self.write_names(self.legacy, "_OwnOld", "_OwnFeature")
        self.write_names(self.imports / "OwnerA.imports",
                         "_OwnFeature", "_OwnOld", "_OwnUnknown", "OwnFeature", "__runtime")
        self.write_names(self.imports / "OwnerB.imports", "__other")

    @staticmethod
    def write_names(path, *names):
        path.write_text("\n".join(names) + "\n")

    def write_trie(self, *names):
        self.trie.write_text("Owner.dylib:\n\nExports trie:\n" +
                             "".join(f"0x00000001  {name}\n" for name in names))

    def expectations(self, **fixtures):
        self.expected.write_text(json.dumps({"schema_version": 1, "required_targets": fixtures}))

    def check(self, expectations=False):
        return report(self.imports, self.manifest, self.nm, self.trie, "Own",
                      self.legacy, self.expected if expectations else None)

    def test_exact_names_and_nontarget_partition(self):
        self.expectations(OwnerA=["_OwnFeature"])
        result = self.check(expectations=True)
        a = result["fixtures"]["OwnerA"]
        self.assertEqual(result["status"], "pass")
        self.assertTrue(result["provider"]["manifest_nm_trie_exact"])
        self.assertEqual(a["available_target_imports"], ["_OwnFeature"])
        self.assertEqual(a["unavailable_target_imports"], [])
        self.assertEqual(a["non_target_legacy_linked_witnessed"], ["_OwnOld"])
        self.assertEqual(a["non_target_related_unknown"], ["OwnFeature", "_OwnUnknown"])
        self.assertEqual(a["other_non_target_unknown"], ["__runtime"])
        self.assertEqual(result["fixtures"]["OwnerB"]["status"], "not-targeted")

    def test_provider_disagreement_reports_actual_target_unavailability(self):
        self.write_trie("_OtherFeature")
        result = self.check()
        self.assertEqual(result["status"], "fail")
        self.assertFalse(result["provider"]["manifest_nm_trie_exact"])
        self.assertEqual(result["fixtures"]["OwnerA"]["unavailable_target_imports"], ["_OwnFeature"])
        self.assertEqual(result["provider"]["manifest_names_absent_from_trie"], ["_OwnFeature"])

    def test_extra_provider_name_fails_even_if_not_a_target(self):
        self.write_names(self.nm, "_OwnFeature", "_OtherFeature", "_Unexpected")
        self.write_trie("_OwnFeature", "_OtherFeature", "_Unexpected")
        result = self.check()
        self.assertEqual(result["status"], "fail")
        self.assertEqual(result["provider"]["extra_nm_names"], ["_Unexpected"])

    def test_expected_fixture_or_required_import_omission_is_not_a_pass(self):
        self.expectations(OwnerA=["_OtherFeature"], OwnerAbsent=["_OwnFeature"])
        result = self.check(expectations=True)
        self.assertEqual(result["status"], "fail")
        self.assertEqual(result["expected_fixtures_absent"], ["OwnerAbsent"])
        self.assertEqual(result["fixtures"]["OwnerA"]["required_targets_missing_from_fixture"],
                         ["_OtherFeature"])

    def test_required_target_cannot_disappear_from_both_manifest_and_provider(self):
        self.expectations(OwnerA=["_OwnFeature"])
        self.write_names(self.manifest, "_OtherFeature")
        self.write_names(self.nm, "_OtherFeature")
        self.write_trie("_OtherFeature")
        result = self.check(expectations=True)
        a = result["fixtures"]["OwnerA"]
        self.assertEqual(result["status"], "fail")
        self.assertTrue(result["provider"]["manifest_nm_trie_exact"])
        self.assertEqual(a["required_targets_not_in_manifest"], ["_OwnFeature"])
        self.assertEqual(a["required_targets_not_in_provider_evidence"], ["_OwnFeature"])

    def test_no_intersection_is_not_a_coverage_pass(self):
        self.write_names(self.imports / "OwnerA.imports", "_OwnUnknown")
        result = self.check()
        self.assertEqual(result["status"], "no-targets")
        self.assertEqual(result["fixtures"]["OwnerA"]["status"], "not-targeted")

    def test_invalid_export_or_import_lists_are_rejected(self):
        self.write_names(self.nm, "_OwnFeature", "_OwnFeature")
        with self.assertRaisesRegex(ValueError, "duplicate"):
            self.check()
        self.write_names(self.nm, "_OwnFeature", "_OtherFeature")
        self.write_names(self.imports / "OwnerA.imports", "0x0 _OwnFeature")
        with self.assertRaisesRegex(ValueError, "format"):
            self.check()

    def test_cli_writes_failed_report_without_overwriting(self):
        self.write_trie("_OtherFeature")
        output = self.root / "report.json"
        args = [sys.executable, str(Path(__file__).with_name("report.py")),
                "--imports-dir", str(self.imports), "--manifest", str(self.manifest),
                "--provider-nm", str(self.nm), "--provider-trie", str(self.trie),
                "--output", str(output)]
        first = subprocess.run(args, capture_output=True, text=True)
        self.assertEqual(first.returncode, 1)
        self.assertIn("OWNER_IMPORT_NAME_COVERAGE_FAIL", first.stdout)
        original = output.read_bytes()
        self.assertEqual(json.loads(original)["status"], "fail")
        second = subprocess.run(args, capture_output=True, text=True)
        self.assertEqual(second.returncode, 2)
        self.assertEqual(output.read_bytes(), original)

    def test_cli_no_targets_exits_nonzero(self):
        self.write_names(self.imports / "OwnerA.imports", "_OwnUnknown")
        output = self.root / "no-targets.json"
        args = [sys.executable, str(Path(__file__).with_name("report.py")),
                "--imports-dir", str(self.imports), "--manifest", str(self.manifest),
                "--provider-nm", str(self.nm), "--provider-trie", str(self.trie),
                "--output", str(output)]
        result = subprocess.run(args, capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("OWNER_IMPORT_NAME_COVERAGE_NO_TARGETS", result.stdout)
        self.assertEqual(json.loads(output.read_text())["status"], "no-targets")

    def test_expectations_reject_duplicate_members_and_names(self):
        self.expected.write_text('{"schema_version":1,"required_targets":{"OwnerA":["x"],"OwnerA":["y"]}}')
        with self.assertRaisesRegex(ValueError, "duplicate"):
            read_expectations(self.expected)
        self.expectations(OwnerA=["x", "x"])
        with self.assertRaisesRegex(ValueError, "malformed"):
            read_expectations(self.expected)


if __name__ == "__main__":
    unittest.main()

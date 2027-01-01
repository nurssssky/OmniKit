import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from verify_runtime_observation import CASE_EXPECTED, IDENTITY, LIB, MARKERS, SYMBOL, classify


class ObservationTests(unittest.TestCase):
    def test_exact_positive(self):
        self.assertEqual(classify("\n".join(MARKERS), "", 0), "positive")
        self.assertEqual(classify("\n".join(reversed(MARKERS)), "", 0), "unclassified")
        self.assertEqual(classify("\n".join(MARKERS), "", 1), "unclassified")
        self.assertEqual(classify("unexpected\n" + "\n".join(MARKERS), "", 0), "unclassified")
        self.assertEqual(classify("\n".join(MARKERS), "invalid signature", 0), "unclassified")

    def test_missing_own_image(self):
        diagnostic = f"dyld[1]: Library not loaded: {IDENTITY}\nReason: tried: own candidate (no such file)"
        self.assertEqual(classify("", diagnostic, 134), "missing-image")
        self.assertEqual(classify("", diagnostic, 0), "unclassified")
        self.assertEqual(classify("", diagnostic.replace(LIB, LIB + ".other"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic.replace("no such file", "signature invalid"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic.replace("Reason:", "Unrelated:"), 134), "unclassified")

    def test_missing_own_export(self):
        diagnostic = f"dyld[1]: Symbol not found: {SYMBOL}\nExpected in: primary/{LIB}"
        self.assertEqual(classify("", diagnostic, 134), "missing-symbol")
        self.assertEqual(classify("", diagnostic.replace(SYMBOL, SYMBOL + "2"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic.replace(LIB, "unrelated.dylib"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic.replace(LIB, LIB + ".other"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic.replace("Expected in:", "Mentioned in:"), 134), "unclassified")
        self.assertEqual(classify("", diagnostic + "\npermission denied", 134), "unclassified")
        self.assertEqual(classify(MARKERS[0], diagnostic, 134), "unclassified")

    def test_cli_unexpected_fallback_requires_separate_control(self):
        with tempfile.TemporaryDirectory() as temporary:
            out = Path(temporary) / "stdout"
            err = Path(temporary) / "stderr"
            out.write_text("\n".join(MARKERS))
            err.write_text("")
            run = subprocess.run([sys.executable, str(Path(__file__).with_name("verify_runtime_observation.py")),
                                  "missing-export", str(out), str(err), "0"],
                                 capture_output=True, text=True, check=False)
            self.assertEqual(run.returncode, 1)
            self.assertIn("optional-control=missing-export-only", run.stdout)
            self.assertNotIn(MARKERS[0], run.stdout)

    def test_ambiguous_or_unexpected_results_are_not_accepted(self):
        diagnostic = (f"Library not loaded: {IDENTITY}\nReason: no such file\n"
                      f"Symbol not found: {SYMBOL}\nExpected in: primary/{LIB}")
        self.assertEqual(classify("", diagnostic, 134), "unclassified")
        self.assertEqual(classify("", "ordinary launch failed", 134), "unclassified")
        self.assertEqual(CASE_EXPECTED["missing-export"], "missing-symbol")
        self.assertEqual(CASE_EXPECTED["missing-export-only"], "missing-symbol")


if __name__ == "__main__":
    unittest.main()

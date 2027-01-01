import unittest
from unittest.mock import patch
from compare_adapter_exports import parse_imports
from macho_imports import binding_text, parse_bindings


class ImportTests(unittest.TestCase):
    def test_strong_import_takes_precedence_over_weak_duplicate(self):
        text = """__DATA __got 0x1 bind ptr 0 libExample _present weak_import
__DATA __got 0x2 bind ptr 0 libExample _present
__DATA __got 0x3 bind ptr 0 libExample _optional weak_import
__DATA __got 0x4 bind ptr 0 other _ignored
"""
        self.assertEqual(parse_imports(text, "libExample"), {"_present": False, "_optional": True})

    def test_chained_imports_keep_provider_and_weak_bit(self):
        records = [
            ("libExample", 1, "_shared"), ("libOther", 1, "_shared"),
            ("libExample", 0, "_shared"), ("libExample", 1, "_optional"),
        ]
        chained = "  imports_count  = 4\n" + "".join(
            f"dyld chained import[{index}]\n"
            f"  lib_ordinal = 2 ({provider})\n  weak_import = {weak}\n"
            f"  name_offset = 1298 ({name})\n"
            for index, (provider, weak, name) in enumerate(records)
        )
        with patch("macho_imports.subprocess.check_output", side_effect=["Bind table:\n", chained]) as llvm:
            result = parse_bindings(binding_text("fixture"), ["libExample", "libOther"])
        self.assertIn("--chained-fixups", llvm.call_args.args[0])
        self.assertEqual(result["libExample"], {"_shared": False, "_optional": True})
        self.assertEqual(result["libOther"], {"_shared": True})
        with self.assertRaises(ValueError):
            parse_imports(chained.replace("weak_import = 0", "weak_import = invalid"), "libExample")
        with self.assertRaises(ValueError):
            parse_imports(chained.replace("imports_count  = 4", "imports_count  = 5"), "libExample")

    def test_legacy_weak_marker_with_space(self):
        self.assertEqual(parse_imports("__DATA __got 0x10 bind 0 SwiftUI _name (weak import)", "SwiftUI"),
                         {"_name": True})


if __name__ == "__main__":
    unittest.main()

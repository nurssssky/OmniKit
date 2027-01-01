import json
import runpy
import unittest
from pathlib import Path

REGISTRY = Path(__file__).resolve().parents[3] / "docs" / "research" / "claude-requirements.json"

LIBRARY_PREFIXES = {
    "SwiftUI": "SwiftUI",
    "UIKit": "UIKit",
    "Foundation": "Foundation",
    "libswiftCore": "SwiftCore",
}


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.document = json.loads(REGISTRY.read_text())

    def test_schema_and_application(self):
        self.assertEqual(self.document["schema_version"], 1)
        self.assertEqual(self.document["application"]["build"], "47469503860")

    def test_every_requirement_has_known_stage(self):
        stages = {"implemented", "binding_target", "unclassified", "missing_image", "missing_strong", "research_candidate"}
        for entry in self.document["requirements"]:
            self.assertIn(entry["stage"], stages, entry)
            self.assertIn(entry["requirement"], {"strong", "weak"}, entry)
            self.assertEqual(entry["stage"] == "implemented", bool(entry["adapters"]), entry)
            if entry["stage"] == "research_candidate":
                self.assertTrue(entry.get("candidate"), entry)

    def test_every_requirement_has_family(self):
        for entry in self.document["requirements"]:
            self.assertIsInstance(entry.get("family"), str, entry)
            self.assertTrue(entry["family"], entry)

    def test_families_are_scoped_by_library(self):
        for entry in self.document["requirements"]:
            prefix = LIBRARY_PREFIXES[entry["library"]]
            family = entry["family"]
            self.assertTrue(
                family in (entry["library"], prefix) or family.startswith(prefix + "."),
                entry,
            )

    def test_family_counts_match_requirements(self):
        family_counts = self.document["family_counts"]
        recomputed = {}
        for entry in self.document["requirements"]:
            recomputed[entry["family"]] = recomputed.get(entry["family"], 0) + 1
        self.assertEqual(family_counts, recomputed)
        self.assertEqual(sum(family_counts.values()), len(self.document["requirements"]))

    def test_family_summary_matches_family_counts(self):
        family_counts = self.document["family_counts"]
        family_summary = self.document["family_summary"]
        self.assertEqual(sorted(family_summary), sorted(family_counts))
        for name, summary in family_summary.items():
            self.assertEqual(summary["total"], family_counts[name], name)
            self.assertEqual(
                sum(summary["stages"].values()), summary["total"], name)
            self.assertEqual(
                summary["strong"] + summary["weak"], summary["total"], name)

    def test_family_covers_the_roadmap_groups(self):
        families = self.document["family_counts"]
        expected = {
            "SwiftUI.Scroll", "SwiftUI.Transition", "SwiftUI.Animation",
            "SwiftUI.Environment", "SwiftUI.Visual", "SwiftUI.TextOrSubviews",
            "SwiftUI.View", "SwiftUI.Presentation", "SwiftUI.Other",
            "UIKit.Traits", "UIKit.ContentConfiguration", "UIKit.Pointer",
            "UIKit.Diffable", "UIKit.ListContent", "UIKit.IndexPath", "UIKit.Menu",
            "UIKit.Other", "Foundation.Format", "Foundation.URL", "Foundation.JSON",
            "Foundation.Text", "SwiftCore.RangeSet", "SwiftCore.Never",
            "SwiftCore.RuntimeFunctions", "SwiftCore.Array", "SwiftCore.String",
            "SwiftCore.Other",
        }
        for name in sorted(expected):
            self.assertIn(name, families)

    def test_swiftui_other_is_minor(self):
        # The rule table breaks the large Other bucket into named families; only
        # a handful of symbols with no owning type left over may stay there.
        families = self.document["family_counts"]
        for name in ("SwiftUI.Toolbar", "SwiftUI.State", "SwiftUI.Gesture",
                     "SwiftUI.Geometry", "SwiftUI.Controls", "SwiftUI.Sensory",
                     "SwiftUI.Keyboard", "SwiftUI.Layout"):
            self.assertIn(name, families)
            self.assertGreater(families[name], 0, name)
        self.assertLessEqual(families["SwiftUI.Other"], 20)

    def test_swiftui_rules_keep_existing_families(self):
        entries = [entry for entry in self.document["requirements"]
                   if entry["library"] == "SwiftUI"]
        for name in ("SwiftUI.Scroll", "SwiftUI.Transition", "SwiftUI.Animation",
                     "SwiftUI.Environment", "SwiftUI.Visual", "SwiftUI.TextOrSubviews",
                     "SwiftUI.View", "SwiftUI.Presentation"):
            self.assertTrue(any(entry["family"] == name for entry in entries), name)

    def test_missing_images_are_recorded_once(self):
        paths = [image["path"] for image in self.document["missing_images"]]
        self.assertEqual(len(paths), len(set(paths)))
        symbols = {image["path"] for image in self.document["missing_images"]}
        self.assertIn("/System/Library/Frameworks/Symbols.framework/Symbols", symbols)

    def test_requirements_match_survey_and_package_names(self):
        for filename in self.document["source_surveys"]:
            self.assertTrue((REGISTRY.parent / filename).is_file(), filename)
        images = self.document["missing_images"]
        weak = {Path(image["path"]).name for image in images if image["requirement"] == "weak"}
        self.assertEqual(weak, {"AlarmKit", "DeclaredAgeRange", "libswift_Builtin_float.dylib"})
        self.assertEqual(self.document["counts"]["missing_images:weak"], 3)
        self.assertEqual(self.document["counts"]["missing_images:strong"], 6)
        for image in images:
            if image["requirement"] == "strong":
                name = Path(image["path"]).name
                self.assertEqual(image["adapters"], ["libOmniKitSymbols.dylib" if name == "Symbols" else name])
                self.assertNotIn("weak-link", image["attributes"])
            else:
                self.assertIn("weak-link", image["attributes"])

    def test_required_dependency_takes_precedence_over_a_weak_reference(self):
        script = Path(__file__).resolve().parents[1] / "claude-requirements/build-registry.py"
        missing_image = runpy.run_path(str(script))["missing_image"]
        weak = {"attributes": ["weak-link"]}
        strong = {"attributes": []}
        for references in ([strong, weak], [weak, strong], [weak, weak]):
            image = missing_image({"path": "/test", "referenced_by": references})
            self.assertEqual(image["requirement"], "strong" if strong in references else "weak")
        with self.assertRaises(ValueError):
            missing_image({"path": "/test", "referenced_by": []})

    def test_adapter_names_match_intersection_with_survey(self):
        # A manifest can include symbols used by other clients. Only the
        # Claude survey determines which of those belong in this registry.
        script = Path(__file__).resolve().parents[1] / "claude-requirements/build-registry.py"
        manifests = runpy.run_path(str(script))["ADAPTERS"]
        self.assertEqual(self.document["adapters"], sorted(manifests))
        entries = self.document["requirements"]
        surveyed = {"_" + e["symbol"] for e in entries}
        for name, relative in manifests.items():
            with self.subTest(adapter=name):
                exports = set((REGISTRY.parents[2] / relative).read_text().splitlines())
                actual = {"_" + e["symbol"] for e in entries if name in e["adapters"]}
                self.assertEqual(actual, exports & surveyed)

    def test_weak_allocator(self):
        entries = self.document["requirements"]
        frame = next(e for e in entries if e["symbol"] == "swift_coroFrameAlloc")
        self.assertEqual(frame["adapters"], ["SwiftCore.Metadata"])
        self.assertEqual(frame["requirement"], "weak")

    def test_owner_preserves_underscores_in_lookup_names(self):
        script = Path(__file__).resolve().parents[1] / "claude-requirements/build-registry.py"
        owner = runpy.run_path(str(script))["owner"]
        exports = {"first": {"_example"}, "second": {"example"}}
        self.assertEqual(owner("_example", exports), ["first"])
        self.assertEqual(owner("example", exports), ["second"])
        self.assertEqual(owner("__example", exports), [])

    def test_counts_match_requirements(self):
        counts = self.document["counts"]
        self.assertEqual(counts["missing_images"], len(self.document["missing_images"]))
        recomputed = {}
        for entry in self.document["requirements"]:
            key = f'{entry["library"]}:{entry["requirement"]}:{entry["stage"]}'
            recomputed[key] = recomputed.get(key, 0) + 1
        for key, count in recomputed.items():
            self.assertEqual(counts[key], count, key)


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Compare compile-only owner fixture import names with own provider export evidence."""
import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

# Reuse the package verifier's exact LLVM output parsers, not its package
# inspection/identity policy. This report never opens a binary or a package.
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tests/package"))
from verify_providers import parse_nm_exports, parse_trie_exports


SCOPE = (
    "Compile-only owner fixture raw symbol names, one explicitly selected own provider. "
    "Supplied export lists are name evidence; no library-qualified imports, binding, "
    "runtime availability, calling convention, witness layout, behavior or app launch "
    "is verified. Non-target names are not missing-provider claims."
)


def read_names(path, parser=parse_nm_exports):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{path.name}: expected a regular local evidence file")
    content = path.read_bytes()
    names = parser(content.decode("utf-8"))
    if not names:
        raise ValueError(f"{path.name}: empty name evidence")
    return names, hashlib.sha256(content).hexdigest()


def read_expectations(path):
    def unique(pairs):
        records = {}
        for key, value in pairs:
            if key in records:
                raise ValueError("duplicate expectation JSON member")
            records[key] = value
        return records

    if path.is_symlink() or not path.is_file():
        raise ValueError("expected a regular expectation file")
    content = path.read_bytes()
    value = json.loads(content.decode("utf-8"), object_pairs_hook=unique)
    if not isinstance(value, dict) or value.get("schema_version") != 1:
        raise ValueError("unsupported expectation schema")
    fixtures = value.get("required_targets")
    if not isinstance(fixtures, dict) or not fixtures:
        raise ValueError("expected nonempty required_targets object")
    result = {}
    for fixture, names in fixtures.items():
        if (not re.fullmatch(r"[A-Za-z0-9_-]+", fixture)
                or not isinstance(names, list) or not names
                or any(not isinstance(n, str) or not re.fullmatch(r"\S+", n) for n in names)
                or len(set(names)) != len(names)):
            raise ValueError("malformed fixture target expectations")
        result[fixture] = set(names)
    return result, hashlib.sha256(content).hexdigest()


def compare_fixture(imports, manifest, evidenced, legacy, family, required):
    target = imports & manifest
    available = target & evidenced
    nontarget = imports - manifest
    legacy_witnessed = nontarget & legacy
    unknown = nontarget - legacy_witnessed
    # This optional spelling filter is deliberately NOT library attribution:
    # a relocatable object's undefined list can mention a module in a type.
    related_unknown = {name for name in unknown if family and family in name}
    groups = {
        "target_imports": target,
        "available_target_imports": available,
        "unavailable_target_imports": target - available,
        "non_target_legacy_linked_witnessed": legacy_witnessed,
        "non_target_related_unknown": related_unknown,
        "other_non_target_unknown": unknown - related_unknown,
        "required_targets_missing_from_fixture": required - imports,
        "required_targets_not_in_manifest": required - manifest,
        "required_targets_not_in_provider_evidence": required - evidenced,
    }
    # The failure categories are explicit even when the expected target is no
    # longer present in the manifest; an empty intersection is not a pass.
    failed = any(groups[k] for k in (
        "unavailable_target_imports", "required_targets_missing_from_fixture",
        "required_targets_not_in_manifest", "required_targets_not_in_provider_evidence",
    ))
    return {
        "counts": {"all_imports": len(imports), **{k: len(v) for k, v in groups.items()}},
        **{k: sorted(v) for k, v in groups.items()},
        "status": "fail" if failed else ("pass" if target else "not-targeted"),
    }


def report(imports_dir, manifest_path, nm_path, trie_path, family=None,
           legacy_path=None, expectations_path=None):
    if not imports_dir.is_dir() or imports_dir.is_symlink():
        raise ValueError("--imports-dir must be a regular directory of owned .imports files")
    manifest, manifest_hash = read_names(manifest_path)
    nm, nm_hash = read_names(nm_path)
    trie, trie_hash = read_names(trie_path, parse_trie_exports)
    # A name only in one table is not confirmed by both. Keep the report
    # useful on mismatch, while rejecting that provider as an exact match.
    evidenced = nm & trie
    mismatch = {
        "manifest_names_absent_from_nm": sorted(manifest - nm),
        "extra_nm_names": sorted(nm - manifest),
        "manifest_names_absent_from_trie": sorted(manifest - trie),
        "extra_trie_names": sorted(trie - manifest),
    }
    exact = manifest == nm == trie
    legacy, legacy_hash = read_names(legacy_path) if legacy_path else (set(), None)
    expected, expected_hash = read_expectations(expectations_path) if expectations_path else ({}, None)

    fixtures = {}
    for path in sorted(imports_dir.glob("*.imports")):
        if not re.fullmatch(r"[A-Za-z0-9_-]+", path.stem):
            raise ValueError("unsupported fixture filename")
        imports, imports_hash = read_names(path)
        fixture = compare_fixture(imports, manifest, evidenced, legacy, family,
                                  expected.get(path.stem, set()))
        fixtures[path.stem] = {"imports_sha256": imports_hash, **fixture}
    if not fixtures:
        raise ValueError("no owned .imports files found")
    absent_fixtures = sorted(expected.keys() - fixtures.keys())
    failed = not exact or bool(absent_fixtures) or any(
        item["status"] == "fail" for item in fixtures.values()
    )
    has_targets = any(item["counts"]["target_imports"] for item in fixtures.values())
    return {
        "schema_version": 1,
        "scope": SCOPE,
        "status": "fail" if failed else ("pass" if has_targets else "no-targets"),
        "provider": {
            "manifest_sha256": manifest_hash,
            "nm_evidence_sha256": nm_hash,
            "trie_evidence_sha256": trie_hash,
            "manifest_count": len(manifest),
            "nm_count": len(nm),
            "trie_count": len(trie),
            "manifest_nm_trie_exact": exact,
            **mismatch,
        },
        "related_name_spelling_filter": family,
        "legacy_linked_reference_list_sha256": legacy_hash,
        "expectations_sha256": expected_hash,
        "expected_fixtures_absent": absent_fixtures,
        "fixtures": fixtures,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--imports-dir", type=Path, required=True,
                        help="explicit local directory of owner compile-only .imports lists")
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--provider-nm", type=Path, required=True,
                        help="actual own provider, llvm-nm -gUj output")
    parser.add_argument("--provider-trie", type=Path, required=True,
                        help="same actual own provider, llvm-objdump --macho --exports-trie output")
    parser.add_argument("--related-name", help="optional raw-name substring filter, not an origin")
    parser.add_argument("--legacy-linked-references", type=Path,
                        help="optional exact names previously linked to legacy system APIs; not runtime availability")
    parser.add_argument("--expectations", type=Path,
                        help="optional reviewed, profile-specific historical required target names")
    parser.add_argument("--output", type=Path, required=True, help="new local report file")
    args = parser.parse_args()
    try:
        if args.related_name is not None and not re.fullmatch(r"[A-Za-z0-9_]+", args.related_name):
            raise ValueError("--related-name must be a nonempty spelling token")
        if args.output.exists() or args.output.is_symlink():
            raise ValueError("report output already exists")
        result = report(args.imports_dir, args.manifest, args.provider_nm,
                        args.provider_trie, args.related_name,
                        args.legacy_linked_references, args.expectations)
        os.umask(0o077)
        with args.output.open("x", encoding="utf-8") as output:
            json.dump(result, output, indent=2, sort_keys=True)
            output.write("\n")
    except (ValueError, OSError, UnicodeError) as error:
        parser.exit(2, f"Owner import coverage could not be evaluated: {error if isinstance(error, ValueError) else type(error).__name__}\n")
    print(f"OWNER_IMPORT_NAME_COVERAGE_{result['status'].replace('-', '_').upper()} "
          f"fixtures={len(result['fixtures'])} "
          f"manifest_nm_trie_exact={str(result['provider']['manifest_nm_trie_exact']).lower()}; "
          "names only, no link or runtime check")
    return 0 if result["status"] == "pass" else 1


if __name__ == "__main__":
    sys.exit(main())

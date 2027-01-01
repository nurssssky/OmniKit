#!/usr/bin/env python3
"""Offline, library-qualified import inventory for an authorized local Mach-O.

No device, process attachment, framework loading, execution, or decryption.
A provided export list is name evidence only. A recorded unresolved survey is
accepted only for the identical input and matching import classification.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path

from macho_imports import binding_text, parse_bindings, undefined_symbol_text


# Match the library labels used by the recorded direct-import surveys, without
# importing inventory.py (which requires Frida).
DEFAULT_LIBRARIES = ("Foundation", "UIKit", "SwiftUI", "libswiftCore")
SCOPE = (
    "Selected-library direct Mach-O import names only. Name matches are not "
    "dyld binding, system availability, ABI compatibility, behavior, or app "
    "launch evidence. Recorded unresolved names are prior survey evidence, "
    "not an offline measurement of the target system."
)


def sha256(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def read_export_list(path):
    """Read an explicit list of exact Mach-O export names, not glob patterns."""
    content = path.read_bytes()
    digest = hashlib.sha256(content).hexdigest()
    names = set()
    for line in content.decode("utf-8").splitlines():
        name = line.strip()
        if not name or name.startswith("#"):
            continue
        if any(c.isspace() or c in "*?[]" for c in name):
            raise ValueError("export list must contain one exact name per line")
        names.add(name)
    if not names:
        raise ValueError("export list is empty")
    return digest, names


def lookup_names(raw):
    """Use the survey's lookup spelling while retaining exact Mach-O names."""
    result = {}
    for symbol, weak in raw.items():
        name = symbol.removeprefix("_")
        if not name or name in result:
            raise ValueError("ambiguous Mach-O to lookup-name normalization")
        result[name] = (symbol, weak)
    return result


def split_imports(names):
    return (
        sorted(name for name, (_, weak) in names.items() if not weak),
        sorted(name for name, (_, weak) in names.items() if weak),
    )


def classified_recorded_names(value, field):
    if (not isinstance(value, list)
            or any(not isinstance(name, str) or not name for name in value)
            or len(value) != len(set(value))):
        raise ValueError(f"recorded survey has invalid {field} names")
    return set(value)


def validate_recorded_library(library, names, details):
    """Cross-check a prior unresolved-name report against the same binary."""
    if details is None and not names:
        return [], []
    if not isinstance(details, dict) or "error" in details:
        raise ValueError(f"recorded survey lacks complete {library} coverage")
    if type(details.get("total")) is not int or details["total"] != len(names):
        raise ValueError(f"recorded {library} distinct import count differs")
    strong, weak = split_imports(names)
    unresolved_strong = classified_recorded_names(
        details.get("unresolved_strong"), "unresolved_strong")
    unresolved_weak = classified_recorded_names(
        details.get("unresolved_weak_only"), "unresolved_weak_only")
    if not unresolved_strong.issubset(strong) or not unresolved_weak.issubset(weak):
        raise ValueError(f"recorded {library} names or strong/weak classification differ")
    return sorted(unresolved_strong), sorted(unresolved_weak)


def name_coverage(names, strong, weak, exports):
    # Match the raw Mach-O names exactly. The report uses dyld lookup names to
    # facilitate comparison with the prior recorded survey.
    def partition(rows):
        matched = [name for name in rows if names[name][0] in exports]
        not_listed = [name for name in rows if names[name][0] not in exports]
        return matched, not_listed

    matched_strong, not_listed_strong = partition(strong)
    matched_weak, not_listed_weak = partition(weak)
    return {
        "matched_strong": matched_strong,
        "matched_weak_only": matched_weak,
        "not_listed_strong": not_listed_strong,
        "not_listed_weak_only": not_listed_weak,
        "counts": {
            "matched_strong": len(matched_strong),
            "matched_weak_only": len(matched_weak),
            "not_listed_strong": len(not_listed_strong),
            "not_listed_weak_only": len(not_listed_weak),
        },
    }


def build_inventory(text, digest, arch, libraries, export_lists=None,
                    recorded_survey=None, recorded_survey_sha256=None,
                    undefined_symbols=None):
    if (not libraries or len(libraries) != len(set(libraries))
            or any(not name or any(c.isspace() for c in name) for name in libraries)):
        raise ValueError("select distinct nonempty LLVM library labels")
    export_lists = export_lists or {}
    if set(export_lists) - set(libraries):
        raise ValueError("export list provided for an unselected library")
    if recorded_survey is not None:
        if (not isinstance(recorded_survey, dict)
                or recorded_survey.get("input_sha256") != digest
                or not isinstance(recorded_survey.get("libraries"), dict)):
            raise ValueError("recorded survey does not identify this exact input")
        if recorded_survey.get("architecture", arch) != arch:
            raise ValueError("recorded survey architecture differs")
        # Existing surveys predate architecture metadata and were collected
        # on arm64. Never silently reuse them for another architecture.
        if "architecture" not in recorded_survey and arch != "arm64":
            raise ValueError("legacy recorded survey requires arm64")

    chained = re.search(r"^\s*imports_count\s*=\s*\d+", text, re.MULTILINE) is not None
    if not chained and "Lazy bind table:" in text and undefined_symbols is None:
        raise ValueError("legacy lazy bind inventory requires an undefined symbol cross-check")
    raw_bindings = parse_bindings(text, libraries, undefined_symbols)
    if not any(raw_bindings.values()):
        raise ValueError("no imports from the selected libraries were found")
    results = {}
    for library in libraries:
        names = lookup_names(raw_bindings[library])
        strong, weak = split_imports(names)
        row = {
            "total": len(names),
            "strong_count": len(strong),
            "weak_only_count": len(weak),
            "strong": strong,
            "weak_only": weak,
        }
        if library in export_lists:
            source_digest, exports = export_lists[library]
            row["export_list_name_coverage"] = {
                "export_list_sha256": source_digest,
                "listed_names": len(exports),
                **name_coverage(names, strong, weak, exports),
            }
        if recorded_survey is not None:
            recorded_strong, recorded_weak = validate_recorded_library(
                library, names, recorded_survey["libraries"].get(library))
            recorded = {
                "unresolved_strong": recorded_strong,
                "unresolved_weak_only": recorded_weak,
            }
            if library in export_lists:
                recorded["export_list_name_coverage"] = name_coverage(
                    names, recorded_strong, recorded_weak, exports)
            row["recorded_unresolved"] = recorded
        results[library] = row
    report = {
        "schema_version": 1,
        "input_sha256": digest,
        "architecture": arch,
        "strength_evidence": (
            "chained_import_weak_bit" if chained else
            "legacy_bind_and_provider_qualified_nlist" if undefined_symbols is not None else
            "legacy_bind_rows_no_lazy_table"
        ),
        "scope": SCOPE,
        "libraries": results,
    }
    if recorded_survey is not None:
        report["recorded_survey_sha256"] = recorded_survey_sha256
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--macho", type=Path, required=True,
                        help="owner-authorized local Mach-O; never executed")
    parser.add_argument("--arch", default="arm64")
    parser.add_argument("--library", action="append",
                        help="LLVM provider label, repeatable; defaults to existing survey libraries")
    parser.add_argument("--export-list", action="append", default=[], metavar="LIBRARY=FILE",
                        help="optional exact export names, e.g. provider exports.txt or llvm-nm -gUj output")
    parser.add_argument("--recorded-survey", type=Path,
                        help="optional prior inventory.py JSON for the identical input SHA-256")
    parser.add_argument("--output", type=Path, required=True,
                        help="new local report file; existing files are not overwritten")
    args = parser.parse_args()
    libraries = args.library or DEFAULT_LIBRARIES
    if not args.macho.is_file():
        parser.error("--macho must name an existing local file")
    if args.output.exists() or args.output.is_symlink():
        parser.error("--output must be a new local file")
    try:
        export_lists = {}
        for spec in args.export_list:
            library, separator, path = spec.partition("=")
            if not separator or not path or library not in libraries:
                raise ValueError("export list must be LIBRARY=FILE for a selected library")
            if library in export_lists:
                raise ValueError(f"duplicate export list for {library}")
            export_lists[library] = read_export_list(Path(path))

        digest = sha256(args.macho)
        survey = survey_digest = None
        if args.recorded_survey is not None:
            survey_content = args.recorded_survey.read_bytes()
            survey_digest = hashlib.sha256(survey_content).hexdigest()
            survey = json.loads(survey_content)
        text = binding_text(args.macho, args.arch)
        # Chained import records carry an explicit weak bit. For legacy lazy
        # binds, recover a weak flag omitted by LLVM's lazy-table formatting
        # from the matching provider-qualified undefined symbol entry.
        undefined_symbols = None
        chained = re.search(r"^\s*imports_count\s*=\s*\d+", text, re.MULTILINE) is not None
        if not chained and "Lazy bind table:" in text:
            undefined_symbols = undefined_symbol_text(args.macho, args.arch)
        report = build_inventory(
            text, digest, args.arch, libraries, export_lists, survey,
            survey_digest, undefined_symbols)
        # Ensure the input still has the identity used to inspect and label it.
        if sha256(args.macho) != digest:
            raise ValueError("input Mach-O changed during inspection")
        fd = os.open(args.output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as output:
            json.dump(report, output, ensure_ascii=False, indent=2)
            output.write("\n")
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))
    for library, row in report["libraries"].items():
        print(f'{library}: {row["total"]} imports; '
              f'{row["strong_count"]} strong, {row["weak_only_count"]} weak-only')


if __name__ == "__main__":
    main()

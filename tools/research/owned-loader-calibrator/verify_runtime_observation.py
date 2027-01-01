#!/usr/bin/env python3
"""Classify an explicitly supplied observation of the owned loader fixture.

This never launches a process, reads another app's logs, or alters a loader.
Only exact ordinary diagnostic controls for the uniquely named fixture count.
"""
import argparse
import re
from pathlib import Path

MARKERS = (
    "OWNED_LOADER_CALIBRATOR_CONSTRUCTOR_PASS value=7321",
    "OWNED_LOADER_CALIBRATOR_MAIN_PASS value=7321",
)
PREFIX = "OWNED_LOADER_CALIBRATOR_"
LIB = "libOmniKitOwnerLoaderCalibrator_7cb3a1de.dylib"
IDENTITY = "@rpath/" + LIB
SYMBOL = "_omni_owner_loader_7cb3a1de_required"
CASE_EXPECTED = {
    "good-primary": "positive",
    "good-fallback": "positive",
    "missing-image": "missing-image",
    "missing-export": "missing-symbol",
    "missing-export-only": "missing-symbol",
}
MAX_OBSERVATION_BYTES = 1024 * 1024
# A signature/permission/architecture/invalid-image failure never calibrates a
# missing image or missing export, even if a diagnostic also names our fixture.
REJECTION = re.compile(
    r"code sign(?:ature|ing)|signature invalid|AMFI|not valid for use|invalid mach-o|"
    r"wrong architecture|incompatible architecture|malformed mach-o|library validation|"
    r"not code signed|permission denied|operation not permitted", re.I
)
DYLD_PREFIX = r"^\s*(?:dyld(?:\[[0-9]+\])?:\s*)?"
MISSING_IMAGE = re.compile(
    DYLD_PREFIX + r"Library not loaded:\s*['\"]?" + re.escape(IDENTITY) + r"['\"]?\s*$", re.M
)
MISSING_REASON = re.compile(r"^\s*Reason:[^\n]*(?:no such file|image not found|file not found)", re.M | re.I)
MISSING_SYMBOL = re.compile(
    DYLD_PREFIX + r"Symbol not found:\s*\(?['\"]?" + re.escape(SYMBOL) + r"(?![A-Za-z0-9_$])", re.M
)
EXPECTED_PROVIDER = re.compile(
    r"^\s*Expected in:[^\n]*?(?<![A-Za-z0-9_.-])" + re.escape(LIB) + r"(?![A-Za-z0-9_.-])", re.M
)


def classify(stdout, stderr, status):
    lines = tuple(line.strip() for line in stdout.splitlines() if line.strip())
    text = stdout + "\n" + stderr
    if status == 0:
        return "positive" if lines == MARKERS and not stderr.strip() else "unclassified"
    if PREFIX in text or REJECTION.search(text):
        return "unclassified"
    image = bool(MISSING_IMAGE.search(text) and MISSING_REASON.search(text))
    symbol = bool(MISSING_SYMBOL.search(text) and EXPECTED_PROVIDER.search(text))
    # Ambiguous, unrelated or mixed diagnostic categories are not a pass.
    if image == symbol:
        return "unclassified"
    return "missing-image" if image else "missing-symbol"


def read_observation(path):
    # Only caller-selected captured own-fixture stdout/stderr. Do not echo
    # input paths or contents, and bound text reads before classification.
    with path.open("rb") as source:
        data = source.read(MAX_OBSERVATION_BYTES + 1)
    if len(data) > MAX_OBSERVATION_BYTES:
        raise ValueError("observation exceeds ceiling")
    return data.decode("utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=CASE_EXPECTED)
    parser.add_argument("stdout", type=Path)
    parser.add_argument("stderr", type=Path)
    parser.add_argument("exit_code", type=int)
    args = parser.parse_args()
    try:
        classification = classify(read_observation(args.stdout), read_observation(args.stderr), args.exit_code)
    except (OSError, UnicodeError, ValueError):
        classification = "unclassified"
    print(f"OWNED_LOADER_CALIBRATOR_OBSERVATION case={args.case} result={classification} exit={args.exit_code}")
    # A future positive result when the primary lacks the required export is
    # an unexpected observation, not an accepted calibration; run the separate
    # optional bad-primary-only case before interpreting that behavior.
    if args.case == "missing-export" and classification == "positive":
        print("OWNED_LOADER_CALIBRATOR_UNEXPECTED_FALLBACK optional-control=missing-export-only")
    return 0 if classification == CASE_EXPECTED[args.case] else 1


if __name__ == "__main__":
    raise SystemExit(main())

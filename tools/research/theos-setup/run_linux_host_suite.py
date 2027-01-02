#!/usr/bin/env python3
"""Run the reviewed Linux Swift behavioral tests, never a package/device suite."""

import argparse
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[3]
# Explicit allowlist, not a filename glob: some other "*host*" scripts cross-link
# iOS code or use an SDK. Audit command, target and inputs before adding a suite.
SUITES = {
    "concurrency": ("discarding-lifecycle",),
    "foundation": (
        "anchored-date", "discrete-neighbor", "json-configuration", "url-empty-scheme", "url-ports", "url-port-semantics",
    ),
    "swiftcore": ("string-validation",),
    "uikit": ("trait-cancellation-linux",),
    "swiftui": (
        "animation-completion-lifetime", "animation-math", "animation-timing", "color-mix", "color-resolve", "container-margins-safearea", "container-relative-frame", "content-unavailable-resource", "default-scroll-anchor-role", "geometry-change", "gesture-converter", "gesture-scroll-space",
        "keyframe-cubic-numerics", "keyframe-linear-numerics", "keypress-characters", "keypress-sequence-batches", "keypress-sequence",
        "mesh-api", "mesh-projection", "mesh-rasterizer", "mesh-witness-model", "navigation-item-binding", "phase-playback",
        "presentation-layout", "presentation-proposal", "presentation-size-ownership", "scroll-geometry-values", "scroll-initial-delivery",
        "scroll-phase-idle", "scroll-phase-values", "scroll-position-edge", "scroll-target-container", "scroll-target-factories", "scroll-target-numerics",
        "scroll-transition-curve", "scroll-visibility", "shader-argument", "shape-operations", "spring-presets", "symbols-replacement", "text-display-padding", "text-drawing-options-link", "text-layout-values",
        "text-line-equality", "text-pixel-metrics", "text-renderer-defaults", "text-renderer-modifier", "text-truncation", "textselection", "value-transaction-reentry", "view-aligned-axis",
    ),
}
TESTS = {f"{area}/{name}": ROOT / "tests" / area / f"test-{name}-host.sh"
         for area, names in SUITES.items() for name in names}


def checked(args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def run(compiler, names, temp):
    if platform.system() != "Linux":
        raise ValueError("this launcher only supports a Linux host")
    # Keep swiftc's invocation name; resolving the symlink can select a
    # different driver mode (swiftc -> swift-frontend on the upstream release).
    compiler = os.path.abspath(compiler)
    info = checked([compiler, "-print-target-info"], capture_output=True, text=True)
    triple = json.loads(info.stdout)["target"]["triple"]
    if "linux" not in triple.split("-")[1:]:
        raise ValueError(f"expected a Linux host compiler, got {triple!r}")

    # Two older host tests find their Linux executable relative to THEOS. No
    # iPhone frontend, SDK or fake target is created. All three interfaces
    # forward to the exact compiler that just reported its real default target.
    host = temp / "host-only-layout"
    wrapper = host / "toolchain/linux/host/bin/swiftc"
    wrapper.parent.mkdir(parents=True)
    (host / "compat").mkdir()
    wrapper.write_text('#!/bin/sh\nexec "$OMNIKIT_SUITE_COMPILER" -use-ld=bfd "$@"\n')
    wrapper.chmod(0o700)
    env = dict(os.environ, THEOS=str(host), TMPDIR=str(temp), SWIFTC=str(wrapper),
               OMNIKIT_HOST_SWIFTC=str(wrapper), OMNIKIT_SUITE_COMPILER=compiler)
    # A reported triple alone does not demonstrate a working native linker
    # and runtime. Exercise exactly the driver the tests will invoke.
    source = temp / "probe.swift"
    binary = temp / "probe"
    source.write_text('#if !os(Linux)\n#error("Linux host required")\n#endif\n'
                      'import Foundation\nprint(Date(timeIntervalSince1970: 0).timeIntervalSince1970)\n')
    checked([wrapper, "-module-cache-path", temp / "cache", source, "-o", binary], env=env)
    if binary.read_bytes()[:4] != b"\x7fELF" or checked(
            [binary], env=env, capture_output=True, text=True).stdout.strip() != "0.0":
        raise ValueError("native Linux Foundation compile/link/run preflight failed")

    print(f"HOST_PREFLIGHT_PASS target={triple} suites={len(names)} sdk=not-used", flush=True)
    for i, name in enumerate(names, 1):
        print(f"[{i}/{len(names)}] RUN {name}", flush=True)
        result = subprocess.run(["bash", TESTS[name]], cwd=ROOT, env=env)
        if result.returncode:
            print(f"HOST_SUITE_FAIL suite={name} status={result.returncode} "
                  f"passed={i - 1} not_run={len(names) - i}", file=sys.stderr, flush=True)
            return 1
        print(f"[{i}/{len(names)}] PASS {name}", flush=True)
    print(f"HOST_SUITE_PASS suites={len(names)} target={triple} ios_build=not-tested", flush=True)
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--swiftc", help="path to a trusted native Linux swiftc (tested: 5.8)")
    parser.add_argument("--list", action="store_true", help="list approved suite names without running")
    parser.add_argument("--only", choices=TESTS, action="append", help="run this named suite (repeatable)")
    args = parser.parse_args()
    if args.list:
        print("\n".join(TESTS))
        return 0
    if not args.swiftc:
        parser.error("--swiftc is required to run the suite")
    try:
        with tempfile.TemporaryDirectory(prefix="omnikit-host-suite-") as directory:
            return run(args.swiftc, list(dict.fromkeys(args.only or TESTS)), Path(directory))
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"HOST_PREFLIGHT_ERROR: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

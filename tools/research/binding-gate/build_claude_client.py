"""Generate an arm64 binding control from llvm-nm -m output, without app code."""

import argparse
import json
from pathlib import Path
import re

# Expected strong imports in Claude 1.261204.19. Weak Observations entries
# must not become required just because the test takes symbol addresses.
COUNTS = {
    "Symbols": 16,
    "libswiftObservation": 9,
    "libswiftSynchronization": 8,
    "libswift_errno": 4,
    "libswift_signal": 1,
    "libswift_stdio": 1,
}
IMPORT = re.compile(r"\(undefined\) external (_\$s[A-Za-z0-9_]+) \(from (\w+)\)")


def collect(lines, *, embedded=False):
    groups = {name: set() for name in COUNTS}
    for line in lines:
        match = IMPORT.fullmatch(line.strip())
        if not match:
            continue
        provider = match[2]
        if embedded:
            if provider == "Symbols":
                raise ValueError("Unexpected system Symbols dependency")
            if provider == "libOmniKitSymbols":
                provider = "Symbols"
        if provider in groups:
            groups[provider].add(match[1])
    return validate(groups)


def validate(groups):
    counts = {name: len(entries) for name, entries in groups.items()}
    if counts != COUNTS:
        raise ValueError(f"Unexpected strong import counts {counts}")
    return groups


def verify_embedded(lines):
    linked = collect(lines, embedded=True)
    if linked != recorded_imports():
        raise ValueError("Linked imports do not match the recorded strong imports")


def recorded_imports():
    """Reproduce the strong imports from the checked-in arm64 fixtures."""
    research = Path(__file__).resolve().parents[1]
    docs = research.parents[1] / "docs" / "research"
    groups = {name: set() for name in COUNTS}
    for library, relative in (
        ("Symbols", "symbols-abi-probe/claude.txt"),
        ("libswiftObservation", "observation-probe/expected-symbols.txt"),
    ):
        groups[library] = {line for line in (research / relative).read_text().splitlines()
                           if line.startswith("_$s")}
    report = json.loads((docs / "claude-synchronization-imports.json").read_text())
    main = next(image for image in report["images"] if image["image"] == "Claude")
    groups["libswiftSynchronization"] = {
        entry["name"] for entry in main["imports"] if not entry["weak_only"]
    }
    for line in (research / "swift-darwin-reexports/imports.def").read_text().splitlines():
        match = re.fullmatch(r'DARWIN_IMPORT\((\w+), "(\$s\w+)"\)', line)
        if not match:
            raise ValueError(f"Invalid Darwin fixture entry {line!r}")
        groups["libswift_" + match[1]].add("_" + match[2])
    return validate(groups)


def stub(path, version, symbols):
    compatibility = "0.0" if version == "0.0" else "1.0"
    names = ", ".join(repr(symbol) for symbol in sorted(symbols))
    return f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '{path}'
current-version: {version}
compatibility-version: {compatibility}
exports:
  - targets: [ arm64-ios ]
    symbols: [ {names} ]
...
"""


def generate(groups, output, embedded=False):
    output.mkdir(parents=True, exist_ok=True)
    symbols = []
    providers = []
    for name, entries in groups.items():
        path = f"/usr/lib/swift/{name}.dylib"
        version = "428.40.1" if name.startswith("libswift_") else "0.0"
        if name == "Symbols":
            path = "/System/Library/Frameworks/Symbols.framework/Symbols"
            version = "207.0"
        provider = "libOmniKitSymbols" if name == "Symbols" else name
        if embedded:
            path = f"@rpath/{provider}.dylib"
            version = "0.0"
        (output / f"{name}.tbd").write_text(stub(path, version, entries))
        symbols.extend(sorted(entries))
        if name.startswith("libswift_"):
            provider = "libswiftDarwin"
        providers.extend([provider + ".dylib"] * len(entries))
    storage = "_$ss20__StaticArrayStorageCN"
    if not embedded:
        (output / "core.tbd").write_text(stub("/usr/lib/swift/libswiftCore.dylib", "5.8", [storage]))
    with (output / "client.c").open("w") as client:
        client.write("#include <stdio.h>\n#include <dlfcn.h>\n#include <string.h>\n")
        for index, name in enumerate(symbols):
            client.write(f'extern const char ref{index} __asm__("{name}");\n')
        client.write(f'extern const char storage __asm__("{storage}");\n')
        client.write("static const void *const imports[] = {\n")
        client.write("#ifdef CHECK_STORAGE\n    &storage,\n#endif\n")
        for index in range(len(symbols)):
            client.write(f"    &ref{index},\n")
        client.write("};\n#ifdef EMBEDDED_CHECK\n")
        client.write("static const char *const providers[] = {\n")
        client.write('#ifdef CHECK_STORAGE\n    "libOmniKitStaticArrays.dylib",\n#endif\n')
        for provider in providers:
            client.write(f'    "{provider}",\n')
        client.write("""};
int omniCheckImports(void) {
    size_t count = sizeof(imports) / sizeof(*imports);
    for (size_t i = 0; i < count; ++i) {
        Dl_info info;
        if (!dladdr(imports[i], &info) || !info.dli_fname) return -1;
        const char *base = strrchr(info.dli_fname, '/');
        if (!base || strcmp(base + 1, providers[i])) return -1;
    }
    return (int)count;
}
#else
int main(void) {
    for (size_t i = 0; i < sizeof(imports) / sizeof(*imports); i++) {
        Dl_info info;
        if (!dladdr(imports[i], &info) || !info.dli_fname) return 1;
        puts(info.dli_fname);
    }
    return 0;
}
#endif
""")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--embedded", action="store_true", help="Use app-local install names and recorded imports")
    parser.add_argument("--verify-embedded", action="store_true", help="Check linked nm output against recorded imports")
    parser.add_argument("imports", nargs="?", type=Path)
    parser.add_argument("output", type=Path, help="Output directory, or nm output with --verify-embedded")
    args = parser.parse_args()
    if args.verify_embedded:
        if args.embedded or args.imports:
            parser.error("--verify-embedded takes only a linked nm listing")
        try:
            verify_embedded(args.output.read_text().splitlines())
        except ValueError as error:
            parser.error(str(error))
        raise SystemExit(0)
    if args.embedded:
        groups = recorded_imports()
        if args.imports and collect(args.imports.read_text().splitlines()) != groups:
            parser.error("Input does not match the recorded strong imports")
    elif args.imports:
        groups = collect(args.imports.read_text().splitlines())
    else:
        parser.error("An llvm-nm listing is required unless --embedded is used")
    generate(groups, args.output, embedded=args.embedded)

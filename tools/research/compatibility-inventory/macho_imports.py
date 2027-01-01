"""Read library-qualified Mach-O imports without starting the application."""

import re
import subprocess
import sys


def llvm_tool(name):
    return ["xcrun", name] if sys.platform == "darwin" else [name]


def binding_text(path, arch="arm64"):
    command = [*llvm_tool("llvm-objdump"), "--macho", "--arch=" + arch]
    legacy = subprocess.check_output(
        [*command, "--bind", "--lazy-bind", "--weak-bind", str(path)], text=True)
    if re.search(r"^\S+\s+\S+\s+0x[0-9a-fA-F]+\s", legacy, re.MULTILINE):
        return legacy
    # Recent LLVM versions print only table headers for chained images.
    # The import records include a weak bit and do not require reading each
    # pointer or interpreting stubs in application code.
    return subprocess.check_output([*command, "--chained-fixups", str(path)], text=True)


def parse_bindings(text, libraries):
    found = {name: {} for name in libraries}

    def record(library, symbol, weak):
        if library in found:
            found[library][symbol] = found[library].get(symbol, True) and weak

    count = re.search(r"^\s*imports_count\s*=\s*(\d+)", text, re.MULTILINE)
    if count:
        rows = re.finditer(
            r"^dyld chained import\[(\d+)\]\s*"
            r"lib_ordinal\s*=\s*-?\d+\s+\(([^\n]+)\)\s*"
            r"weak_import\s*=\s*([01])\s*"
            r"name_offset\s*=\s*\d+\s+\(([^\n]+)\)$", text, re.MULTILINE)
        seen = 0
        for row in rows:
            if int(row[1]) != seen:
                raise ValueError(f"Incomplete chained import table at entry {seen}")
            record(row[2], row[4], row[3] == "1")
            seen += 1
        if seen != int(count[1]):
            raise ValueError(f"Expected {count[1]} chained imports, parsed {seen}")
    else:
        pattern = re.compile(r"\s(" + "|".join(map(re.escape, libraries)) + r")\s+(\S+)(.*)")
        for line in text.splitlines():
            match = pattern.search(line)
            if match:
                record(match[1], match[2], "weak_import" in match[3] or "weak import" in match[3])
    return found

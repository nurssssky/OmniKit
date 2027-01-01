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


def undefined_symbol_text(path, arch="arm64"):
    """Read the nlist undefined-symbol strength information without loading."""
    return subprocess.check_output(
        [*llvm_tool("llvm-nm"), "--arch=" + arch, "-m", str(path)], text=True)


def undefined_symbol_strength(text):
    """Match exact (provider, raw symbol) keys in llvm-nm's Mach-O output."""
    pattern = re.compile(
        r"^\s*\(undefined\)\s+(weak external|external)\s+(\S+)\s+"
        r"\(from ([^)]+)\)\s*$", re.MULTILINE)
    found = {}
    for match in pattern.finditer(text):
        key = (match[3], match[2])
        found[key] = found.get(key, True) and match[1] == "weak external"
    return found


def parse_bindings(text, libraries, undefined_symbols=None):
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
        table = None
        pending_lazy = set()
        for line in text.splitlines():
            if line.strip() in {"Bind table:", "Lazy bind table:", "Weak bind table:"}:
                table = line.strip()
                continue
            match = pattern.search(line)
            if not match:
                continue
            library, symbol, tail = match.groups()
            weak = "weak_import" in tail or "weak import" in tail
            if undefined_symbols is not None and table == "Weak bind table:":
                # The weak bind table does not carry a library ordinal.
                continue
            if undefined_symbols is not None and table == "Lazy bind table:" and not weak:
                # LLVM's legacy lazy table may omit the weak-import flag even
                # for a symbol whose regular bind/nlist declares it weak.
                pending_lazy.add((library, symbol))
            else:
                record(library, symbol, weak)

        if pending_lazy:
            strengths = undefined_symbol_strength(undefined_symbols)
            for library, symbol in sorted(pending_lazy):
                if found[library].get(symbol) is False:
                    continue  # An explicit strong regular bind already wins.
                if (library, symbol) not in strengths:
                    raise ValueError(f"{library}: cannot classify an unmarked lazy binding "
                                     "from the undefined symbol table")
                record(library, symbol, strengths[(library, symbol)])
    return found

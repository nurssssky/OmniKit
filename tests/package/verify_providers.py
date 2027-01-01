#!/usr/bin/env python3
"""Verify only OmniKit-owned package provider dylibs, offline and without loading them."""
import argparse
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[2]
PREFIX = PurePosixPath('var/jb/Library/OmniKit')
MAX_PROVIDER_BYTES = 128 * 1024 * 1024
ROOTLESS_RPATHS = ('/var/jb/Library/Frameworks', '/var/jb/usr/lib',
                   '@loader_path/.jbroot/Library/Frameworks', '@loader_path/.jbroot/usr/lib')
SWIFT_RPATHS = ('/usr/lib/swift', '/usr/lib/libswift/stable') + ROOTLESS_RPATHS
DARWIN = ('libswift_errno.dylib', 'libswift_signal.dylib', 'libswift_stdio.dylib')
BASE = ('libOmniKitResources.dylib', 'libOmniKitSwiftMetadata.dylib',
        'libOmniKitSwiftUI.dylib', 'libOmniKitSymbols.dylib',
        'libswiftObservation.dylib', 'libswiftSynchronization.dylib') + DARWIN
OPTIONAL = {'uikit': 'libOmniKitUIKit.dylib', 'core_extras': 'libOmniKitSwiftCore.dylib',
            'text_selection': 'libOmniKitSwiftUITextSelection.dylib',
            'static_arrays': 'libOmniKitStaticArrays.dylib', 'concurrency': 'libOmniKitConcurrency.dylib',
            'foundation': 'libOmniKitFoundation.dylib'}
KNOWN = set(BASE) | set(OPTIONAL.values())
MANIFESTS = {
    'libOmniKitResources.dylib': 'DeveloperToolsSupport/exports.txt',
    'libOmniKitSwiftMetadata.dylib': 'SwiftCore/Metadata/exports.txt',
    'libOmniKitSwiftUI.dylib': 'SwiftUI/exports.txt',
    'libOmniKitUIKit.dylib': 'UIKit/exports.txt',
    'libOmniKitSwiftCore.dylib': 'SwiftCore/core-exports.txt',
    'libOmniKitSwiftUITextSelection.dylib': 'SwiftUI/TextSelection/exports.txt',
    'libOmniKitStaticArrays.dylib': 'SwiftCore/exports.txt',
    'libOmniKitConcurrency.dylib': 'Concurrency/exports.txt',
    'libOmniKitFoundation.dylib': 'Foundation/exports.txt',
}
# All legacy version-min commands are mutually exclusive with LC_BUILD_VERSION.
LEGACY_PLATFORM_KINDS = {0x24: 1, 0x25: 2, 0x2F: 3, 0x30: 4}
LOAD_KINDS = {0xC: 'LC_LOAD_DYLIB', 0x80000018: 'LC_LOAD_WEAK_DYLIB',
              0x8000001F: 'LC_REEXPORT_DYLIB', 0x20: 'LC_LAZY_LOAD_DYLIB',
              0x80000023: 'LC_LOAD_UPWARD_DYLIB'}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def profile_names(profile, flags):
    flags = set(flags)
    require(flags <= set(OPTIONAL), 'unknown optional provider flag')
    require(profile in ('normal', 'libraries', 'embedded'), 'unsupported package profile')
    require(profile != 'normal' or not flags, 'normal profile cannot include optional providers')
    require('text_selection' not in flags or 'core_extras' in flags,
            'text-selection requires explicit core-extras')
    return set() if profile == 'normal' else set(BASE) | {OPTIONAL[f] for f in flags}


def provider_policy(name, profile):
    embedded = profile == 'embedded'
    absolute_swift = name.startswith('libswift')
    if name == 'libOmniKitSymbols.dylib' and not embedded:
        install_name = '/System/Library/Frameworks/Symbols.framework/Symbols'
    elif absolute_swift and not embedded:
        install_name = '/usr/lib/swift/' + name
    else:
        install_name = '@rpath/' + name
    minimum_os = '15.0' if absolute_swift or name == 'libOmniKitSymbols.dylib' else '16.0'
    if name in DARWIN or name == 'libOmniKitSwiftMetadata.dylib':
        rpaths = ROOTLESS_RPATHS
    elif name in BASE:
        rpaths = SWIFT_RPATHS
    else:
        rpaths = ()  # manually linked providers; owned clients supply runpaths
    return install_name, minimum_os, list(rpaths)


def version(v):
    return f'{v >> 16}.{(v >> 8) & 255}' + (f'.{v & 255}' if v & 255 else '')


def canonical_load_path(value):
    # Install IDs are compared exactly, not after filesystem normalization.
    # Reject aliases (dot segments or repeated/trailing separators) rather
    # than letting a known provider masquerade as an external system path.
    components = value.split('/')
    if value.startswith('/'):
        components = components[1:]
    return (value.startswith(('/', '@')) and all(c not in ('', '.', '..') for c in components)
            and not any(ord(c) < 32 or ord(c) == 127 for c in value))


def load_string(command, lower_bound):
    require(len(command) >= lower_bound, 'short load command string header')
    start = struct.unpack_from('<I', command, 8)[0]
    require(lower_bound <= start < len(command), 'invalid load command string offset')
    end = command.find(b'\0', start)
    require(end > start, 'unterminated or empty load command string')
    value = command[start:end].decode('utf-8', errors='strict')
    require(canonical_load_path(value), 'invalid or noncanonical load command path')
    return value


def export_range(data, offset, size):
    require(offset <= len(data) and size <= len(data) - offset, 'export trie range is outside file')
    return (offset, size)


def parse_macho(data):
    """Strict little-endian thin ARM64 MH_DYLIB load commands; no executable code read."""
    require(len(data) >= 32, 'short Mach-O header')
    magic, cpu, subtype, filetype, ncmds, sizeofcmds, flags, _ = struct.unpack_from('<8I', data)
    require(magic == 0xFEEDFACF and cpu == 0x0100000C and (subtype & 0xFFFFFF) == 0,
            'expected a thin ARM64 (not ARM64e) Mach-O')
    require(filetype == 6 and (flags & 0x84) == 0x84, 'expected a two-level dynamically linked dylib')
    require(0 < ncmds <= sizeofcmds // 8 and sizeofcmds <= len(data) - 32,
            'invalid load command table size')
    limit = 32 + sizeofcmds
    offset = 32
    ident = None
    platform = None
    deps = []
    rpaths = []
    ranges = []
    for _ in range(ncmds):
        require(offset + 8 <= limit, 'truncated load command')
        kind, size = struct.unpack_from('<II', data, offset)
        require(size >= 8 and size % 8 == 0 and size <= limit - offset, 'invalid load command size')
        command = data[offset:offset + size]
        if kind == 0xD or kind in LOAD_KINDS:
            path = load_string(command, 24)
            _, current, compatible = struct.unpack_from('<III', command, 12)
            record = {'path': path, 'current_version': version(current),
                      'compatibility_version': version(compatible)}
            if kind == 0xD:
                require(ident is None, 'duplicate install-name command')
                ident = record
            else:
                require(all(d['path'] != path for d in deps), 'duplicate dylib dependency')
                deps.append({'kind': LOAD_KINDS[kind], **record})
        elif kind == 0x8000001C:
            path = load_string(command, 12)
            require(path not in rpaths, 'duplicate rpath')
            rpaths.append(path)
        elif kind == 0x32 or kind in LEGACY_PLATFORM_KINDS:
            require(platform is None, 'duplicate platform version command')
            if kind == 0x32:
                require(size >= 24, 'short build version command')
                platform_id, minimum, sdk, ntools = struct.unpack_from('<4I', command, 8)
                require(size == 24 + ntools * 8, 'invalid build version tools table')
            else:
                require(size == 16, 'invalid legacy platform version command')
                minimum, sdk = struct.unpack_from('<II', command, 8)
                platform_id = LEGACY_PLATFORM_KINDS[kind]
            require(platform_id == 2, 'expected iOS device platform')
            platform = {'platform': 'ios', 'minimum_os': version(minimum), 'sdk': version(sdk)}
        elif kind in (0x22, 0x80000022):
            require(size == 48, 'invalid dyld info command')
            ranges.append(export_range(data, *struct.unpack_from('<II', command, 40)))
        elif kind == 0x80000033:
            require(size == 16, 'invalid export trie command')
            ranges.append(export_range(data, *struct.unpack_from('<II', command, 8)))
        offset += size
    require(offset == limit and ident is not None and platform is not None,
            'incomplete Mach-O provider load commands')
    require(bool(ranges) and len({r for r in ranges if r[1]}) <= 1,
            'missing or conflicting export trie ranges')
    require(all(not size or start >= limit for start, size in ranges),
            'export trie overlaps Mach-O load command table')
    return {'install_id': ident, **platform, 'architecture': 'arm64', 'header_flags': f'0x{flags:08x}',
            'rpaths': rpaths, 'dependencies': deps, 'export_trie_size': max(r[1] for r in ranges)}


def parse_nm_exports(text):
    rows = [line.strip() for line in text.splitlines() if line.strip()]
    require(all(re.fullmatch(r'\S+', line) for line in rows), 'unexpected LLVM nm export format')
    require(len(rows) == len(set(rows)), 'duplicate LLVM nm export names')
    return set(rows)


def parse_trie_exports(text):
    """LLVM regular local export format; reject unknown records rather than silently omit them."""
    require(text.count('Exports trie:') == 1, 'expected one LLVM export trie')
    result = set()
    for line in text.split('Exports trie:', 1)[1].splitlines():
        if not line.strip():
            continue
        match = re.fullmatch(r'\s*0x[0-9A-Fa-f]+\s+(\S+)\s*', line)
        require(match is not None, 'unsupported LLVM export trie record format')
        name = match[1]
        require(name not in result, 'duplicate LLVM trie export names')
        result.add(name)
    return result


def export_facts(nm_text, trie_text, manifest=None, empty=False):
    names = parse_nm_exports(nm_text)
    require(names == parse_trie_exports(trie_text), 'dyld nm and export trie names differ')
    if manifest is not None:
        desired = parse_nm_exports(manifest)
        require(names == desired, f'manifest mismatch (missing={len(desired - names)} extra={len(names - desired)})')
    if empty:
        require(not names, 're-export-only provider unexpectedly has local exports')
    else:
        require(bool(names), 'provider unexpectedly has no local exports')
    return {'count': len(names), 'sorted_names_sha256': hashlib.sha256(
            ''.join(n + '\n' for n in sorted(names)).encode()).hexdigest(),
            'manifest_exact': manifest is not None, 'nm_trie_exact': True}


def member_path(name):
    path = PurePosixPath(name)
    require(not path.is_absolute() and '..' not in path.parts, 'unsafe package member path')
    return path


def extract_providers(stream, destination, expected):
    """Read package tar stream, extract only exact known regular provider files by basename."""
    seen = set()
    with tarfile.open(fileobj=stream, mode='r|*') as tar:
        for member in tar:
            path = member_path(member.name)
            require('OmniKitEarlyLaunch' not in path.name, 'early-launch payload in explicit-owned profile')
            if path == PREFIX or path in PREFIX.parents:
                require(member.isdir(), 'non-directory provider path ancestor')
            if PREFIX in path.parents:
                require(not member.issym() and not member.islnk(), 'linked provider payload member')
            if path.name in KNOWN or (PREFIX in path.parents and path.suffix == '.dylib'):
                name = path.name
                require(path.parent == PREFIX and name in expected, 'unexpected or misplaced package provider')
                require(name not in seen, 'duplicate package provider')
                require(member.type in (tarfile.REGTYPE, tarfile.AREGTYPE) and not member.issparse()
                        and member.mode == 0o755 and 0 < member.size <= MAX_PROVIDER_BYTES,
                        'provider must be a regular mode-0755 file of bounded size')
                source = tar.extractfile(member)
                require(source is not None, 'missing provider member contents')
                with source, (destination / name).open('xb') as out:
                    remaining = member.size
                    while remaining:
                        chunk = source.read(min(remaining, 1024 * 1024))
                        require(bool(chunk), 'truncated package provider')
                        out.write(chunk)
                        remaining -= len(chunk)
                seen.add(name)
    require(seen == expected, f'package provider set mismatch (missing={len(expected - seen)})')


def verify_graph(providers, profile):
    ids = {p['install_id']['path']: name for name, p in providers.items()}
    require(len(ids) == len(providers), 'duplicate provider install names')
    # A provider's alternate profile ID must not masquerade as an external
    # system dependency, even if the required current-profile edge exists.
    known_ids = {provider_policy(n, p)[0] for n in KNOWN for p in ('libraries', 'embedded')}
    required = {'libOmniKitSwiftUI.dylib': {'libOmniKitResources.dylib', 'libOmniKitSymbols.dylib', 'libswiftObservation.dylib'},
                'libOmniKitUIKit.dylib': {'libOmniKitResources.dylib'},
                'libOmniKitSwiftUITextSelection.dylib': {'libOmniKitSwiftCore.dylib'}}
    for name, provider in providers.items():
        actual = set()
        for dep in provider['dependencies']:
            path = dep['path']
            require(canonical_load_path(path), 'invalid or noncanonical dependency path')
            if path in ids:
                target = ids[path]
                require(dep['kind'] == 'LC_LOAD_DYLIB' and target != name, 'unexpected owned link kind or self dependency')
                actual.add(target)
                dep['owned_provider'] = target
            else:
                require(path not in known_ids and not path.startswith('@'), 'unresolved package-owned or relative dependency')
                require(path.startswith(('/usr/lib/', '/System/Library/Frameworks/')), 'unapproved external dependency path')
                dep['owned_provider'] = None
        require(actual == required.get(name, set()), f'owned dependency graph mismatch in {name}')
        reexports = [d['path'] for d in provider['dependencies'] if d['kind'] == 'LC_REEXPORT_DYLIB']
        require(reexports == (['/usr/lib/swift/libswiftDarwin.dylib'] if name in DARWIN else []),
                f'unexpected re-export dependency in {name}')


def verify_policy(name, facts, profile, sdk):
    install_name, minos, rpaths = provider_policy(name, profile)
    require(facts['install_id']['path'] == install_name, 'unexpected provider install name')
    require(facts['minimum_os'] == minos and facts['sdk'] == sdk, 'unexpected minimum OS/SDK')
    require(facts['rpaths'] == rpaths, 'unexpected provider LC_RPATH list')


def llvm_tool(name):
    return ['xcrun', name] if sys.platform == 'darwin' else [name]


def command(args):
    return subprocess.check_output(args, text=True, stderr=subprocess.PIPE,
                                   env={**os.environ, 'LC_ALL': 'C'}, timeout=90)


def digest_file(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def inspect_package(package, profile, flags, sdk):
    expected = profile_names(profile, flags)
    package_sha = digest_file(package)
    control = (ROOT / 'control').read_text()
    match = re.search(r'(?m)^Package: (\S+)$', control)
    require(match is not None and command(['dpkg-deb', '-f', str(package), 'Package']).strip() == match[1],
            'not an OmniKit-owned package')
    require(command(['dpkg-deb', '-f', str(package), 'Architecture']).strip() == 'iphoneos-arm64',
            'unexpected package architecture')
    package_version = command(['dpkg-deb', '-f', str(package), 'Version']).strip()
    require(bool(re.fullmatch(r'[A-Za-z0-9.+:~_-]+', package_version)), 'invalid package version')
    providers = {}
    with tempfile.TemporaryDirectory(prefix='omnikit-providers-') as scratch:
        destination = Path(scratch)
        # Never install the .deb or unpack unknown files. Stream only the data tar.
        with subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(package)], stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL) as process:
            try:
                extract_providers(process.stdout, destination, expected)
                # tar may stop at its end marker before dpkg finishes padding.
                while process.stdout.read(64 * 1024):
                    pass
                require(process.wait(timeout=90) == 0, 'package data extraction failed')
            except BaseException:
                if process.poll() is None:
                    process.kill()
                raise
        for name in sorted(expected):
            path = destination / name
            data = path.read_bytes()
            try:
                facts = parse_macho(data)
                verify_policy(name, facts, profile, sdk)
                manifest = (ROOT / 'Tweaks/Compatibility' / MANIFESTS[name]).read_text() if name in MANIFESTS else None
                facts['exports'] = export_facts(
                    command([*llvm_tool('llvm-nm'), '--dyldinfo-only', '-gjU', str(path)]),
                    command([*llvm_tool('llvm-objdump'), '--macho', '--exports-trie', str(path)]),
                    manifest, name in DARWIN)
                require(bool(facts['export_trie_size']) or facts['exports']['count'] == 0,
                        'nonempty exports lack a trie payload')
            except (ValueError, UnicodeError) as exc:
                raise ValueError(f'{name}: {exc}') from exc
            facts['sha256'] = hashlib.sha256(data).hexdigest()
            facts['size_bytes'] = len(data)
            providers[name] = facts
    verify_graph(providers, profile)
    require(digest_file(package) == package_sha, 'package bytes changed during verification')
    return {'schema_version': 1, 'package_version': package_version, 'package_sha256': package_sha,
            'profile': profile, 'optional_flags': sorted(flags), 'providers': providers,
            'scope': 'owned package metadata and export names only; no runtime binding, behavior, or rpath resolution claim'}


def read_baseline_report(path):
    # Generated reports are unambiguous JSON objects. Reject duplicate members
    # instead of silently trusting whichever value the parser sees last.
    def unique_members(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'duplicate JSON object member in baseline report')
            result[key] = value
        return result
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique_members)


def compare_common(previous, current):
    require(isinstance(previous, dict) and isinstance(current, dict) and
            previous.get('schema_version') == current.get('schema_version') == 1,
            'unsupported baseline report schema')
    before, after = previous.get('providers'), current.get('providers')
    require(isinstance(before, dict) and isinstance(after, dict) and before.keys() <= after.keys(),
            'baseline provider set not retained')
    fields = ('install_id', 'platform', 'minimum_os', 'sdk', 'architecture', 'header_flags',
              'rpaths', 'dependencies', 'exports')
    for name in before:
        require(isinstance(before[name], dict) and isinstance(after[name], dict), 'malformed baseline provider')
        for field in fields:
            require(field in before[name] and before[name][field] == after[name].get(field),
                    f'common provider metadata changed: {name} {field}')
    return len(before)


def release_identity(report):
    """Validate the relevant identity fields from an owned verifier report."""
    require(isinstance(report, dict) and report.get('schema_version') == 1,
            'unsupported release report schema')
    profile = report.get('profile')
    flags = report.get('optional_flags')
    require(isinstance(flags, list) and all(isinstance(f, str) for f in flags)
            and len(flags) == len(set(flags)), 'invalid release profile flags')
    providers = report.get('providers')
    require(isinstance(providers, dict) and set(providers) == profile_names(profile, flags),
            'release profile does not match provider set')
    version_value = report.get('package_version')
    digest = report.get('package_sha256')
    require(isinstance(version_value, str) and bool(re.fullmatch(r'(?:[0-9]+:)?[0-9][A-Za-z0-9.+:~_-]*', version_value))
            and isinstance(digest, str) and bool(re.fullmatch(r'[a-f0-9]{64}', digest)),
            'invalid release version or package digest')
    validation = subprocess.run(['dpkg', '--validate-version', version_value],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=10)
    require(validation.returncode == 0, 'invalid Debian release version')
    return version_value, digest, (profile, tuple(sorted(flags)))


def debian_compare(left, relation, right):
    result = subprocess.run(['dpkg', '--compare-versions', left, relation, right],
                            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=10)
    require(result.returncode in (0, 1), 'cannot compare Debian release versions')
    return result.returncode == 0


def verify_release_version(previous, current):
    """Check release identity separately from provider metadata comparison.

    Same profile: next release must be strictly newer. A separately built
    optional profile may sort lower or higher, but its version must be
    Debian-distinct because both profiles share the package identifier.
    """
    old_version, old_digest, old_profile = release_identity(previous)
    new_version, new_digest, new_profile = release_identity(current)
    same_version = debian_compare(old_version, 'eq', new_version)
    require(same_version or old_digest != new_digest,
            'inconsistent release reports: one package digest has different versions')
    require(not same_version or old_digest == new_digest,
            'Debian version collision: different package bytes share one version')
    if old_profile == new_profile:
        require(debian_compare(old_version, 'lt', new_version),
                'same-profile release version must be strictly newer')
        return 'same-profile-newer'
    require(not same_version, 'different package profiles must have distinct Debian versions')
    return 'distinct-profile-versions'

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package', type=Path)
    parser.add_argument('--profile', required=True, choices=('normal', 'libraries', 'embedded'))
    for flag in OPTIONAL:
        parser.add_argument('--' + flag.replace('_', '-'), action='store_true')
    parser.add_argument('--sdk', default='16.5', help='expected link SDK (default: 16.5)')
    parser.add_argument('--output', type=Path, help='optional deterministic JSON report (new path only)')
    parser.add_argument('--compare-common', type=Path, help='compare prior same/subset profile JSON (ignore binary hashes/sizes)')
    parser.add_argument('--release-check', action='store_true',
                        help='add strict same-profile version advancement or distinct-profile version check')
    args = parser.parse_args()
    if args.release_check and not args.compare_common:
        parser.error('--release-check requires --compare-common')
    flags = [f for f in OPTIONAL if getattr(args, f)]
    try:
        if args.output is not None:
            # Refuse even a dangling symlink; never overwrite a package,
            # prior baseline/report or another existing artifact.
            require(not os.path.lexists(args.output), 'report output already exists; choose a new path')
        report = inspect_package(args.package, args.profile, flags, args.sdk)
        if args.compare_common:
            previous = read_baseline_report(args.compare_common)
            report['common_providers_unchanged'] = compare_common(previous, report)
            if args.release_check:
                report['release_version_check'] = verify_release_version(previous, report)
        if args.output is not None:
            # Exclusive create also handles a file or link introduced after
            # the preflight check, while the verifier was reading the package.
            try:
                with args.output.open('x', encoding='utf-8') as out:
                    out.write(json.dumps(report, indent=2, sort_keys=True) + '\n')
            except FileExistsError:
                raise ValueError('report output already exists; choose a new path') from None
        print(f"PROVIDER_PACKAGE_PASS profile={args.profile} providers={len(report['providers'])} "
              f"manifest_exact={sum(p['exports']['manifest_exact'] for p in report['providers'].values())}"
              + (f" release={report['release_version_check']}" if args.release_check else ''))
    except (ValueError, OSError, subprocess.SubprocessError, tarfile.TarError, UnicodeError) as exc:
        # Subprocess diagnostics may contain local paths; don't spill them in reports.
        parser.exit(1, f'Provider verification failed: {exc if isinstance(exc, ValueError) else type(exc).__name__}\n')


if __name__ == '__main__':
    main()

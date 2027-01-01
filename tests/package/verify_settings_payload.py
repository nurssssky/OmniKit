#!/usr/bin/env python3
"""Verify only the source-owned Settings bundle and its entry plist, offline."""
import argparse
import hashlib
import json
import plistlib
import re
import subprocess
import tarfile
from pathlib import Path, PurePosixPath
from xml.parsers.expat import ExpatError

from verify_providers import ROOT, command, digest_file, member_path, parse_macho, require

BUNDLE = PurePosixPath('var/jb/Library/PreferenceBundles/OmniKitPrefs.bundle')
EXECUTABLE = BUNDLE / 'OmniKitPrefs'
INFO = BUNDLE / 'Info.plist'
ENTRY = PurePosixPath('var/jb/Library/PreferenceLoader/Preferences/OmniKit.plist')
PAYLOADS = {EXECUTABLE: (0o755, 16 * 1024 * 1024), INFO: (0o644, 64 * 1024),
            ENTRY: (0o644, 64 * 1024)}
ANCESTORS = {parent for path in PAYLOADS for parent in path.parents}
INFO_KEYS = ('CFBundleExecutable', 'CFBundleIdentifier', 'CFBundlePackageType', 'NSPrincipalClass')
ENTRY_KEYS = ('bundle', 'detail', 'cell', 'isController')


def read_settings_tar(stream):
    """Stream only exact regular files into bounded memory, never extract to disk."""
    payloads = {}
    with tarfile.open(fileobj=stream, mode='r|*') as tar:
        for member in tar:
            path = member_path(member.name)
            if path in ANCESTORS:
                require(member.isdir(), 'non-directory Settings path ancestor')
            if path not in PAYLOADS:
                continue
            mode, limit = PAYLOADS[path]
            require(path not in payloads, 'duplicate Settings payload member')
            require(member.type in (tarfile.REGTYPE, tarfile.AREGTYPE) and not member.issparse()
                    and member.mode == mode and 0 < member.size <= limit,
                    'Settings payload must be a regular file of expected mode and bounded size')
            source = tar.extractfile(member)
            require(source is not None, 'missing Settings payload contents')
            with source:
                content = source.read(member.size)
                require(len(content) == member.size, 'truncated Settings payload')
            payloads[path] = content
    require(payloads.keys() == PAYLOADS.keys(), 'missing required Settings payload')
    return payloads


def plist_dict(data):
    try:
        parsed = plistlib.loads(data)
    except (ValueError, TypeError, OverflowError, plistlib.InvalidFileException, ExpatError) as exc:
        raise ValueError('invalid Settings property list') from exc
    require(isinstance(parsed, dict), 'Settings property list must be a dictionary')
    return parsed


def identity_matches(current, source, keys):
    require(isinstance(current, dict) and isinstance(source, dict)
            and all(key in current and key in source and
                    type(current[key]) is type(source[key]) and current[key] == source[key]
                    for key in keys), 'Settings plist identity differs from repository source')


def verify_payload(payloads, source_info, source_entry, sdk='16.5'):
    info = plist_dict(payloads[INFO])
    entry = plist_dict(payloads[ENTRY]).get('entry')
    identity_matches(info, source_info, INFO_KEYS)
    identity_matches(entry, source_entry.get('entry'), ENTRY_KEYS)
    require(info['CFBundleExecutable'] == EXECUTABLE.name and
            info['CFBundlePackageType'] == 'BNDL' and
            entry['bundle'] == BUNDLE.name.removesuffix('.bundle') and
            entry['detail'] == info['NSPrincipalClass'] and entry['isController'] is True,
            'Settings plist executable/bundle/controller identity mismatch')
    facts = parse_macho(payloads[EXECUTABLE])
    require(facts['minimum_os'] == '15.0' and facts['sdk'] == sdk,
            'unexpected Settings minimum OS/SDK')
    require(facts['install_id']['path'] == '/' + str(EXECUTABLE), 'unexpected Settings install name')
    result = {key: facts[key] for key in ('platform', 'architecture', 'minimum_os', 'sdk', 'install_id')}
    result['files'] = {path.name: {'size_bytes': len(payloads[path]),
                                  'sha256': hashlib.sha256(payloads[path]).hexdigest(),
                                  'mode': f'{PAYLOADS[path][0]:04o}'} for path in PAYLOADS}
    result['bundle_identity'] = {key: info[key] for key in INFO_KEYS}
    result['entry_identity'] = {key: entry[key] for key in ENTRY_KEYS}
    return result


def inspect_package(package, sdk):
    original_digest = digest_file(package)
    package_id = re.search(r'(?m)^Package: (\S+)$', (ROOT / 'control').read_text())
    require(package_id is not None and command(['dpkg-deb', '-f', str(package), 'Package']).strip() == package_id[1],
            'not an OmniKit-owned package')
    require(command(['dpkg-deb', '-f', str(package), 'Architecture']).strip() == 'iphoneos-arm64',
            'unexpected package architecture')
    with subprocess.Popen(['dpkg-deb', '--fsys-tarfile', str(package)], stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL) as process:
        try:
            payloads = read_settings_tar(process.stdout)
            while process.stdout.read(64 * 1024):
                pass
            require(process.wait(timeout=90) == 0, 'package data extraction failed')
        except BaseException:
            if process.poll() is None:
                process.kill()
            raise
    source_info = plist_dict((ROOT / 'Tweaks/Settings/Resources/Info.plist').read_bytes())
    source_entry = plist_dict((ROOT / 'layout/Library/PreferenceLoader/Preferences/OmniKit.plist').read_bytes())
    result = verify_payload(payloads, source_info, source_entry, sdk)
    require(digest_file(package) == original_digest, 'package bytes changed during verification')
    return {'package_sha256': original_digest, 'settings': result,
            'scope': 'owned Settings payload metadata and source plist identity only; no runtime claim'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package', type=Path)
    parser.add_argument('--sdk', default='16.5', help='expected link SDK (default: 16.5)')
    parser.add_argument('--json', action='store_true', help='print deterministic static metadata to stdout')
    args = parser.parse_args()
    try:
        report = inspect_package(args.package, args.sdk)
        if args.json:
            print(json.dumps(report, indent=2, sort_keys=True))
        else:
            print('SETTINGS_PAYLOAD_PASS files=3 architecture=arm64 platform=ios')
    except (ValueError, OSError, subprocess.SubprocessError, tarfile.TarError, UnicodeError) as exc:
        parser.exit(1, f'Settings verification failed: {exc if isinstance(exc, ValueError) else type(exc).__name__}\n')


if __name__ == '__main__':
    main()

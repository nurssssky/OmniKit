import contextlib
import copy
import io
import json
import os
import struct
import shutil
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from verify_providers import (PREFIX, ROOTLESS_RPATHS, compare_common, export_facts,
                              extract_providers, main, parse_macho, parse_trie_exports,
                              profile_names, provider_policy, verify_graph, verify_policy, verify_release_version)


def lc_string(kind, path, dylib=True):
    start = 24 if dylib else 12
    string = path.encode() + b'\0'
    size = ((start + len(string) + 7) // 8) * 8
    header = struct.pack('<6I', kind, size, start, 0, 0x10000, 0x10000) if dylib else struct.pack('<3I', kind, size, start)
    return (header + string).ljust(size, b'\0')


def build_version(platform=2, minimum=0x100000):
    return struct.pack('<6I', 0x32, 24, platform, minimum, 0x100500, 0)


def dyld_info(offset=0, size=0):
    return struct.pack('<12I', 0x80000022, 48, 0, 0, 0, 0, 0, 0, 0, 0, offset, size)


def image(commands, *, cpu=0x0100000C, subtype=0, filetype=6, flags=0x85, padding=b''):
    body = b''.join(commands)
    return struct.pack('<8I', 0xFEEDFACF, cpu, subtype, filetype, len(commands), len(body), flags, 0) + body + padding


def basic_commands():
    return [lc_string(0xD, '@rpath/libOmniKitResources.dylib'), build_version(), dyld_info(),
            lc_string(0x80000018, '/usr/lib/swift/libswiftCoreFoundation.dylib'),
            lc_string(0x8000001C, '/usr/lib/swift', False)]


def provider(name, profile='libraries', loads=(), reexports=()):
    ident, minimum, rpaths = provider_policy(name, profile)
    return {'install_id': {'path': ident}, 'minimum_os': minimum, 'rpaths': rpaths,
            'dependencies': [{'kind': 'LC_LOAD_DYLIB', 'path': x} for x in loads] +
            [{'kind': 'LC_REEXPORT_DYLIB', 'path': x} for x in reexports]}


def base_graph(profile='libraries', optional=()):
    providers = {n: provider(n, profile) for n in profile_names(profile, optional)}
    ident = lambda n: providers[n]['install_id']['path']
    names = ('libOmniKitResources.dylib', 'libOmniKitSymbols.dylib', 'libswiftObservation.dylib')
    providers['libOmniKitSwiftUI.dylib'] = provider('libOmniKitSwiftUI.dylib', profile, map(ident, names))
    for name in ('libswift_errno.dylib', 'libswift_signal.dylib', 'libswift_stdio.dylib'):
        providers[name] = provider(name, profile, reexports=('/usr/lib/swift/libswiftDarwin.dylib',))
    if 'uikit' in optional:
        providers['libOmniKitUIKit.dylib'] = provider('libOmniKitUIKit.dylib', profile, (ident(names[0]),))
    if 'text_selection' in optional:
        providers['libOmniKitSwiftUITextSelection.dylib'] = provider('libOmniKitSwiftUITextSelection.dylib', profile, (ident('libOmniKitSwiftCore.dylib'),))
    return providers


def tar_stream(entries):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode='w') as archive:
        for path, kind, mode in entries:
            info = tarfile.TarInfo(path)
            info.type, info.mode = kind, mode
            data = b'fake-owned-provider' if kind == tarfile.REGTYPE else b''
            info.size = len(data)
            if kind in (tarfile.SYMTYPE, tarfile.LNKTYPE):
                info.linkname = 'elsewhere'
            archive.addfile(info, io.BytesIO(data) if data else None)
    stream.seek(0)
    return stream


class MachOTests(unittest.TestCase):
    def test_valid(self):
        facts = parse_macho(image(basic_commands()))
        self.assertEqual(facts['install_id']['path'], '@rpath/libOmniKitResources.dylib')
        self.assertEqual((facts['minimum_os'], facts['sdk']), ('16.0', '16.5'))
        self.assertEqual(facts['rpaths'], ['/usr/lib/swift'])
        self.assertEqual(facts['dependencies'][0]['kind'], 'LC_LOAD_WEAK_DYLIB')

    def test_wrong_arch_file_and_flags(self):
        for changes in ({'cpu': 7}, {'subtype': 2}, {'filetype': 2}, {'flags': 4}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                parse_macho(image(basic_commands(), **changes))

    def test_truncation_and_invalid_cmdsize(self):
        with self.assertRaises(ValueError):
            parse_macho(image(basic_commands())[:-1])
        cmds = basic_commands(); cmds[0] = struct.pack('<II', 0xD, 0)
        with self.assertRaises(ValueError):
            parse_macho(image(cmds))

    def test_duplicate_identity_platform_rpath_and_dep(self):
        for i in (0, 1, 3, 4):
            cmds = basic_commands(); cmds.append(cmds[i])
            with self.subTest(i=i), self.assertRaises(ValueError):
                parse_macho(image(cmds))

    def test_bad_path_offsets_and_range(self):
        cmds = basic_commands(); invalid = bytearray(cmds[0]); struct.pack_into('<I', invalid, 8, 9999); cmds[0] = invalid
        with self.assertRaises(ValueError): parse_macho(image(cmds))
        cmds = basic_commands(); cmds[0] = lc_string(0xD, '@rpath/../escape')
        with self.assertRaises(ValueError): parse_macho(image(cmds))
        cmds = basic_commands(); cmds[2] = dyld_info(99999, 1)
        with self.assertRaises(ValueError): parse_macho(image(cmds))
        cmds = basic_commands(); cmds[2] = dyld_info(1, 1)
        with self.assertRaises(ValueError): parse_macho(image(cmds))

    def test_noncanonical_load_paths(self):
        for path in ('/usr/lib/swift/./libswiftObservation.dylib',
                     '/usr/lib/swift//libswiftObservation.dylib',
                     '/usr/lib/swift/libswiftObservation.dylib/',
                     '//usr/lib/swift/libswiftObservation.dylib',
                     '@loader_path/./libOmniKitResources.dylib'):
            with self.subTest(path=path), self.assertRaises(ValueError):
                parse_macho(image(basic_commands() + [lc_string(0xC, path)]))
        valid = '@loader_path/.jbroot/usr/lib'
        self.assertIn(valid, parse_macho(image(basic_commands() + [lc_string(0x8000001C, valid, False)]))['rpaths'])

    def test_wrong_platform_and_missing_identity(self):
        cmds = basic_commands(); cmds[1] = build_version(platform=7)
        with self.assertRaises(ValueError): parse_macho(image(cmds))
        with self.assertRaises(ValueError): parse_macho(image(basic_commands()[1:]))

    def test_legacy_ios_version_and_foreign_platform_commands(self):
        legacy = lambda kind: struct.pack('<4I', kind, 16, 0x100000, 0x100500)
        commands = basic_commands()
        commands[1] = legacy(0x25)  # LC_VERSION_MIN_IPHONEOS
        self.assertEqual(parse_macho(image(commands)), parse_macho(image(basic_commands())))
        for kind in (0x24, 0x2F, 0x30):  # macOS, tvOS, watchOS
            commands[1] = legacy(kind)
            with self.subTest(kind=kind), self.assertRaises(ValueError):
                parse_macho(image(commands))
        commands[1] = struct.pack('<6I', 0x25, 24, 0x100000, 0x100500, 0, 0)
        with self.assertRaises(ValueError):
            parse_macho(image(commands))

    def test_platform_commands_are_mutually_exclusive(self):
        commands = basic_commands()
        for kind in (0x24, 0x25, 0x2F, 0x30):
            legacy = struct.pack('<4I', kind, 16, 0x100000, 0x100500)
            for mixed in (commands + [legacy], [legacy] + commands):
                with self.subTest(kind=kind, first=mixed[0]), self.assertRaises(ValueError):
                    parse_macho(image(mixed))
        old = struct.pack('<4I', 0x25, 16, 0x100000, 0x100500)
        commands[1] = old
        with self.assertRaises(ValueError):
            parse_macho(image(commands + [old]))


class ExportTests(unittest.TestCase):
    def test_exact_and_manifest(self):
        facts = export_facts('_a\n_b\n', 'path:\n\nExports trie:\n0x0002 _b\n0x0001 _a\n', '_b\n_a\n')
        self.assertEqual(facts['count'], 2)
        self.assertTrue(facts['manifest_exact'])
        self.assertTrue(facts['nm_trie_exact'])

    def test_mismatch_and_duplicates(self):
        with self.assertRaises(ValueError): export_facts('_a\n', 'Exports trie:\n0x1 _b\n')
        with self.assertRaises(ValueError): export_facts('_a\n', 'Exports trie:\n0x1 _a\n', '_b\n')
        with self.assertRaises(ValueError): parse_trie_exports('Exports trie:\n0x1 _a\n0x2 _a\n')
        with self.assertRaises(ValueError): parse_trie_exports('Exports trie:\nunknown record\n')

    def test_reexport_empty(self):
        self.assertEqual(export_facts('', 'Exports trie:\n', empty=True)['count'], 0)
        with self.assertRaises(ValueError): export_facts('', 'Exports trie:\n')
        with self.assertRaises(ValueError): export_facts('_a\n', 'Exports trie:\n0x1 _a\n', empty=True)


class PackagePayloadTests(unittest.TestCase):
    def test_allowed_member_and_normal_absence(self):
        name = 'libOmniKitResources.dylib'
        with tempfile.TemporaryDirectory() as d:
            target = Path(d)
            extract_providers(tar_stream([(str(PREFIX / name), tarfile.REGTYPE, 0o755)]), target, {name})
            self.assertEqual((target / name).read_bytes(), b'fake-owned-provider')
        with tempfile.TemporaryDirectory() as d:
            extract_providers(tar_stream([('var/jb/readme', tarfile.REGTYPE, 0o644)]), Path(d), set())

    def test_leakage_wrong_path_symlink_hardlink_mode_and_duplicates(self):
        name = 'libOmniKitResources.dylib'; good = (str(PREFIX / name), tarfile.REGTYPE, 0o755)
        cases = [([good], set()), ([(f'var/jb/Other/{name}', tarfile.REGTYPE, 0o755)], {name}),
                 ([(str(PREFIX / name), tarfile.SYMTYPE, 0o777)], {name}),
                 ([(str(PREFIX / name), tarfile.LNKTYPE, 0o755)], {name}),
                 ([(str(PREFIX / name), tarfile.REGTYPE, 0o4755)], {name}),
                 ([good, good], {name}), ([(str(PREFIX), tarfile.SYMTYPE, 0o777), good], {name}),
                 ([(str(PREFIX / 'unexpected.dylib'), tarfile.REGTYPE, 0o755)], set()),
                 ([('../evil', tarfile.REGTYPE, 0o644)], set()),
                 ([('var/jb/OmniKitEarlyLaunch.dylib', tarfile.REGTYPE, 0o755)], set())]
        for entries, expected in cases:
            with self.subTest(entries=entries), tempfile.TemporaryDirectory() as d, self.assertRaises(ValueError):
                extract_providers(tar_stream(entries), Path(d), expected)

    def test_profile_flags(self):
        with self.assertRaises(ValueError): profile_names('normal', ['uikit'])
        with self.assertRaises(ValueError): profile_names('libraries', ['text_selection'])
        self.assertNotIn('libOmniKitSwiftUITextSelection.dylib', profile_names('libraries', ['uikit']))
        self.assertIn('libOmniKitSwiftUITextSelection.dylib', profile_names('libraries', ['uikit', 'core_extras', 'text_selection']))


class GraphTests(unittest.TestCase):
    def test_provider_policy_rejects_id_sdk_minos_and_rpath(self):
        name = 'libOmniKitResources.dylib'
        record = provider(name); record['sdk'] = '16.5'
        verify_policy(name, record, 'libraries', '16.5')
        for field, value in (('install_id', {'path': '@rpath/wrong.dylib'}), ('sdk', '17.0'),
                             ('minimum_os', '17.0'), ('rpaths', ['/unapproved/path'])):
            changed = copy.deepcopy(record); changed[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                verify_policy(name, changed, 'libraries', '16.5')

    def test_default_and_optional_embedded(self):
        verify_graph(base_graph('libraries', ['uikit']), 'libraries')
        verify_graph(base_graph('embedded', ['uikit', 'core_extras', 'text_selection']), 'embedded')

    def test_embedded_rejects_extra_default_absolute_symbols_dependency(self):
        graph = base_graph('embedded')
        swiftui = graph['libOmniKitSwiftUI.dylib']['dependencies']
        # An unrelated native system framework remains an ordinary external
        # dependency; only known mixed-profile provider identities are rejected.
        native = {'path': '/System/Library/Frameworks/Foundation.framework/Foundation', 'kind': 'LC_LOAD_DYLIB'}
        swiftui.append(native)
        verify_graph(graph, 'embedded')
        self.assertIsNone(native['owned_provider'])
        self.assertIn('@rpath/libOmniKitSymbols.dylib', {d['path'] for d in swiftui})
        swiftui.append({'path': '/System/Library/Frameworks/Symbols.framework/Symbols', 'kind': 'LC_LOAD_DYLIB'})
        with self.assertRaisesRegex(ValueError, 'unresolved package-owned or relative dependency'):
            verify_graph(graph, 'embedded')

    def test_embedded_rejects_extra_default_absolute_observation_dependency(self):
        graph = base_graph('embedded')
        swiftui = graph['libOmniKitSwiftUI.dylib']['dependencies']
        self.assertIn('@rpath/libswiftObservation.dylib', {d['path'] for d in swiftui})
        swiftui.append({'path': '/usr/lib/swift/libswiftObservation.dylib', 'kind': 'LC_LOAD_DYLIB'})
        with self.assertRaisesRegex(ValueError, 'unresolved package-owned or relative dependency'):
            verify_graph(graph, 'embedded')

    def test_missing_edge_and_unapproved_path(self):
        for path in ('@rpath/libOmniKitSwiftCore.dylib', '/private/build/leak.dylib'):
            graph = base_graph()
            graph['libOmniKitSwiftUI.dylib']['dependencies'].append({'path': path, 'kind': 'LC_LOAD_DYLIB'})
            with self.subTest(path=path), self.assertRaises(ValueError): verify_graph(graph, 'libraries')
        graph = base_graph(); graph['libOmniKitSwiftUI.dylib']['dependencies'].pop()
        with self.assertRaises(ValueError): verify_graph(graph, 'libraries')

    def test_noncanonical_alias_cannot_hide_owned_dependency(self):
        for path in ('/usr/lib/swift/./libswiftObservation.dylib', '/usr/lib/swift//libswiftObservation.dylib'):
            graph = base_graph()
            graph['libOmniKitResources.dylib']['dependencies'].append({'path': path, 'kind': 'LC_LOAD_DYLIB'})
            with self.subTest(path=path), self.assertRaises(ValueError):
                verify_graph(graph, 'libraries')

    def test_duplicate_install_id_and_bad_reexport(self):
        graph = base_graph(); graph['libOmniKitResources.dylib']['install_id'] = graph['libOmniKitSwiftUI.dylib']['install_id']
        with self.assertRaises(ValueError): verify_graph(graph, 'libraries')
        graph = base_graph(); graph['libswift_errno.dylib']['dependencies'].clear()
        with self.assertRaises(ValueError): verify_graph(graph, 'libraries')

    def test_baseline_comparison_ignores_binary_content_only(self):
        fields = dict(install_id={}, platform='ios', minimum_os='16.0', sdk='16.5', architecture='arm64',
                      header_flags='0x00000085', rpaths=list(ROOTLESS_RPATHS), dependencies=[],
                      exports={'count': 1, 'sorted_names_sha256': 'x'}, sha256='old', size_bytes=1)
        before = {'schema_version': 1, 'providers': {'libOmniKitResources.dylib': fields}}
        after = copy.deepcopy(before); after['providers']['libOmniKitResources.dylib']['sha256'] = 'new'
        self.assertEqual(compare_common(before, after), 1)
        for field, value in (('rpaths', []), ('dependencies', ['x']), ('exports', {'count': 0})):
            candidate = copy.deepcopy(after); candidate['providers']['libOmniKitResources.dylib'][field] = value
            with self.subTest(field=field), self.assertRaises(ValueError): compare_common(before, candidate)
        with self.assertRaises(ValueError): compare_common(before, {'schema_version': 1, 'providers': {}})
        with self.assertRaises(ValueError): compare_common([], after)


class OutputPathTests(unittest.TestCase):
    def invoke(self, package, output, inspect, compare=None):
        argv = ['verify_providers.py', str(package), '--profile', 'normal', '--output', str(output)]
        if compare is not None:
            argv += ['--compare-common', str(compare)]
        with mock.patch.object(sys, 'argv', argv), mock.patch('verify_providers.inspect_package', inspect), \
                contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
            main()

    def test_refuses_all_existing_report_paths_without_touching_input(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            package = root / 'synthetic.deb'; package.write_bytes(b'owned-package-bytes')
            report = root / 'prior.json'; report.write_bytes(b'prior-report')
            hardlink = root / 'hardlink'; os.link(package, hardlink)
            symlink = root / 'symlink'; symlink.symlink_to(package)
            dangling = root / 'dangling'; dangling.symlink_to(root / 'missing')
            for path in (package, report, hardlink, symlink, dangling):
                inspect = mock.Mock(return_value={'providers': {}})
                with self.subTest(path=path.name), self.assertRaises(SystemExit) as failure:
                    self.invoke(package, path, inspect, compare=report if path == report else None)
                self.assertEqual(failure.exception.code, 1)
                inspect.assert_not_called()
            self.assertEqual(package.read_bytes(), b'owned-package-bytes')
            self.assertEqual(report.read_bytes(), b'prior-report')
            self.assertTrue(dangling.is_symlink())
            self.assertFalse((root / 'missing').exists())

    def test_exclusive_create_refuses_output_created_after_preflight(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            package = root / 'synthetic.deb'; package.write_bytes(b'owned-package-bytes')
            output = root / 'new.json'
            def inspect(*args):
                os.link(package, output)
                return {'providers': {}}
            with self.assertRaises(SystemExit) as failure:
                self.invoke(package, output, mock.Mock(side_effect=inspect))
            self.assertEqual(failure.exception.code, 1)
            self.assertEqual(package.read_bytes(), b'owned-package-bytes')
            self.assertTrue(package.samefile(output))

    def test_fresh_output_writes_deterministic_json(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            package = root / 'synthetic.deb'; package.write_bytes(b'owned-package-bytes')
            output = root / 'new.json'
            report = {'providers': {}, 'profile': 'normal'}
            self.invoke(package, output, mock.Mock(return_value=report))
            self.assertEqual(output.read_text(), json.dumps(report, indent=2, sort_keys=True) + '\n')
            self.assertEqual(package.read_bytes(), b'owned-package-bytes')


@unittest.skipUnless(shutil.which('dpkg'), 'Debian version comparator not available')
class ReleaseVersionTests(unittest.TestCase):
    @staticmethod
    def report(version_value, flags=('uikit',), digest='a' * 64):
        return {'schema_version': 1, 'profile': 'libraries', 'optional_flags': list(flags),
                'providers': {n: {} for n in profile_names('libraries', flags)},
                'package_version': version_value, 'package_sha256': digest}

    def test_strict_same_profile_version_advancement(self):
        old = self.report('0.0.1-135+debug')
        new = self.report('0.0.1-136+debug', digest='b' * 64)
        self.assertEqual(verify_release_version(old, new), 'same-profile-newer')
        with self.assertRaisesRegex(ValueError, 'strictly newer'):
            verify_release_version(new, old)
        with self.assertRaisesRegex(ValueError, 'strictly newer'):
            verify_release_version(old, old)
        with self.assertRaisesRegex(ValueError, 'inconsistent release reports'):
            verify_release_version(old, self.report('0.0.1-136+debug'))

    def test_distinct_optional_profile_can_sort_lower(self):
        default = self.report('0.0.1-135+debug')
        flags = ('uikit', 'core_extras', 'text_selection')
        optional = self.report('0.0.1-135~textselection+debug', flags, 'b' * 64)
        self.assertEqual(verify_release_version(default, optional), 'distinct-profile-versions')

    def test_debian_equivalent_string_version_collision(self):
        default = self.report('0.0.1-135+debug')
        for flags in (('uikit',), ('uikit', 'core_extras', 'text_selection')):
            colliding = self.report('0:0.0.1-135+debug', flags, 'b' * 64)
            with self.subTest(flags=flags), self.assertRaisesRegex(ValueError, 'version collision'):
                verify_release_version(default, colliding)
        claimed_distinct = self.report('0:0.0.1-135+debug', ('uikit', 'core_extras', 'text_selection'))
        with self.assertRaisesRegex(ValueError, 'distinct Debian versions'):
            verify_release_version(default, claimed_distinct)

    def test_duplicate_json_members_are_rejected_before_output(self):
        previous = self.report('0.0.1-138+debug')
        current = self.report('0.0.1-139+debug', digest='b' * 64)
        facts = dict(install_id={}, platform='ios', minimum_os='16.0', sdk='16.5',
                     architecture='arm64', header_flags='0x00000085', rpaths=[], dependencies=[],
                     exports={'manifest_exact': False})
        for report in (previous, current):
            report['providers'] = {name: copy.deepcopy(facts) for name in report['providers']}
        original = json.dumps(previous)
        bad_reports = (
            original.replace('"package_version": "0.0.1-138+debug"',
                             '"package_version": "0.0.1-139+debug", "package_version": "0.0.1-138+debug"', 1),
            original.replace('"profile": "libraries"', '"profile": "normal", "profile": "libraries"', 1),
            original.replace('"platform": "ios"', '"platform": "macos", "platform": "ios"', 1),
        )
        for index, content in enumerate(bad_reports):
            self.assertNotEqual(content, original)
            for release in (False, True):
                with self.subTest(case=index, release=release), tempfile.TemporaryDirectory() as d:
                    root = Path(d)
                    prior = root / 'prior.json'; prior.write_text(content)
                    output = root / 'output.json'
                    argv = ['verify_providers.py', str(root / 'synthetic.deb'), '--profile', 'libraries',
                            '--uikit', '--compare-common', str(prior), '--output', str(output)]
                    if release:
                        argv.append('--release-check')
                    stderr = io.StringIO()
                    with mock.patch.object(sys, 'argv', argv), \
                            mock.patch('verify_providers.inspect_package', return_value=copy.deepcopy(current)), \
                            contextlib.redirect_stderr(stderr), contextlib.redirect_stdout(io.StringIO()), \
                            self.assertRaises(SystemExit) as failure:
                        main()
                    self.assertEqual(failure.exception.code, 1)
                    self.assertIn('duplicate JSON object member', stderr.getvalue())
                    self.assertFalse(output.exists())

    def test_malformed_report_and_invalid_version(self):
        old = self.report('0.0.1-135+debug')
        bad = self.report('1_bad', digest='b' * 64)
        with self.assertRaisesRegex(ValueError, 'invalid Debian release version'):
            verify_release_version(old, bad)
        with self.assertRaisesRegex(ValueError, 'invalid release version'):
            verify_release_version(old, self.report('--install', digest='b' * 64))
        bad = self.report('0.0.1-136+debug', digest='b' * 64)
        bad['optional_flags'] = ['uikit', 'uikit']
        with self.assertRaisesRegex(ValueError, 'invalid release profile flags'):
            verify_release_version(old, bad)


if __name__ == '__main__':
    unittest.main()

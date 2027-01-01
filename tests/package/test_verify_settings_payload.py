import copy
import io
import plistlib
import tarfile
import unittest
from pathlib import PurePosixPath

from test_verify_providers import basic_commands, build_version, image, lc_string
from verify_settings_payload import (BUNDLE, ENTRY, EXECUTABLE, INFO, PAYLOADS, ROOT,
                                     read_settings_tar, verify_payload)


def executable(*, platform=2, minimum=0x0F0000, install_name='/' + str(EXECUTABLE), **header):
    commands = basic_commands()
    commands[0] = lc_string(0xD, install_name)
    commands[1] = build_version(platform=platform, minimum=minimum)
    return image(commands, **header)


def tar_stream(entries):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode='w') as archive:
        for path, kind, mode, content in entries:
            member = tarfile.TarInfo(str(path))
            member.type, member.mode = kind, mode
            if kind in (tarfile.SYMTYPE, tarfile.LNKTYPE):
                member.linkname = 'elsewhere'
            member.size = len(content)
            archive.addfile(member, io.BytesIO(content) if content else None)
    stream.seek(0)
    return stream


class SettingsTests(unittest.TestCase):
    def setUp(self):
        self.source_info = plistlib.loads((ROOT / 'Tweaks/Settings/Resources/Info.plist').read_bytes())
        self.source_entry = plistlib.loads((ROOT / 'layout/Library/PreferenceLoader/Preferences/OmniKit.plist').read_bytes())
        self.payload = {EXECUTABLE: executable(), INFO: plistlib.dumps(self.source_info),
                        ENTRY: plistlib.dumps(self.source_entry)}
        self.entries = [(path, tarfile.REGTYPE, PAYLOADS[path][0], data) for path, data in self.payload.items()]

    def verify(self, payload=None, sdk='16.5'):
        return verify_payload(self.payload if payload is None else payload, self.source_info, self.source_entry, sdk)

    def test_exact_payload_and_source_identity(self):
        self.assertEqual(read_settings_tar(tar_stream(self.entries)), self.payload)
        result = self.verify()
        self.assertEqual((result['platform'], result['architecture'], result['minimum_os'], result['sdk']),
                         ('ios', 'arm64', '15.0', '16.5'))
        self.assertEqual(result['bundle_identity']['CFBundleExecutable'], EXECUTABLE.name)
        self.assertEqual(result['entry_identity']['detail'], result['bundle_identity']['NSPrincipalClass'])

    def test_missing_duplicate_and_bad_mode(self):
        for index, (_, kind, mode, contents) in enumerate(self.entries):
            path = self.entries[index][0]
            for changed in (self.entries[:index] + self.entries[index + 1:],
                            self.entries + [self.entries[index]],
                            self.entries[:index] + [(path, kind, mode ^ 0o111, contents)] + self.entries[index + 1:]):
                with self.subTest(path=path, entries=len(changed)), self.assertRaises(ValueError):
                    read_settings_tar(tar_stream(changed))

    def test_links_and_unsafe_ancestors(self):
        for path in PAYLOADS:
            others = [entry for entry in self.entries if entry[0] != path]
            for kind in (tarfile.SYMTYPE, tarfile.LNKTYPE, tarfile.FIFOTYPE):
                with self.subTest(path=path, kind=kind), self.assertRaises(ValueError):
                    read_settings_tar(tar_stream(others + [(path, kind, PAYLOADS[path][0], b'')]))
        for path in (BUNDLE, BUNDLE.parent, ENTRY.parent, PurePosixPath('var/jb'), PurePosixPath('../escape')):
            with self.subTest(path=path), self.assertRaises(ValueError):
                read_settings_tar(tar_stream(self.entries + [(path, tarfile.SYMTYPE, 0o777, b'')]))

    def test_wrong_binary_arch_platform_minos_sdk_and_install_id(self):
        for raw in (b'inert text', executable(cpu=7), executable(subtype=2), executable(filetype=8),
                    executable(platform=7), executable(minimum=0x100000), executable(install_name='@rpath/wrong')):
            with self.subTest(raw=raw[:32]), self.assertRaises(ValueError):
                self.verify({**self.payload, EXECUTABLE: raw})
        with self.assertRaises(ValueError):
            self.verify(sdk='17.0')

    def test_invalid_or_mismatched_metadata(self):
        for path in (INFO, ENTRY):
            for content in (b'garbage', b'<?xml version="1.0"?><plist><dict>', plistlib.dumps([])):
                with self.subTest(path=path, content=content), self.assertRaises(ValueError):
                    self.verify({**self.payload, path: content})
        for key in ('CFBundleExecutable', 'CFBundleIdentifier', 'CFBundlePackageType', 'NSPrincipalClass'):
            changed = {**self.source_info, key: 'wrong'}
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify({**self.payload, INFO: plistlib.dumps(changed)})
        for key, value in (('bundle', 'Wrong'), ('detail', 'Wrong'), ('cell', 'Wrong'), ('isController', 1)):
            changed = copy.deepcopy(self.source_entry); changed['entry'][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.verify({**self.payload, ENTRY: plistlib.dumps(changed)})


if __name__ == '__main__':
    unittest.main()

#!/usr/bin/env python3
"""Recover the pinned public Linux host toolchain, never an iOS build SDK."""
from __future__ import annotations

import argparse
import hashlib
import os
import platform
import posixpath
from pathlib import Path, PurePosixPath
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import zipfile

SWIFT_NAME = "swift-5.8-ubuntu20.04.tar.xz"
SWIFT_URL = "https://github.com/kabiroberai/swift-toolchain-linux/releases/download/v2.3.0/" + SWIFT_NAME
SWIFT_SHA = "c6e310dbc9214ec26cef19986a493638d45acd942e15a9e14d19dfe099360b9a"
SWIFT_SIZE = 647836460
SWIFT_MEMBERS = (5281, 1109)  # all members, selected linux/host members
DEBIAN_URL = "https://deb.debian.org/debian/"
# Exact official Debian trixie amd64 archives, previously verified against
# Packages.xz be3d7d96a040eda0505c1808cccc67f183bbc05dff0842c50f88e6c396557412
# and its Debian-signed InRelease. No unpinned apt upgrades or substitutions.
DEBIAN_PINS = (
    ("df17a351eaac7168ac56c197abf0d015ae34fc9dbba0c1d507a76409034311de", "pool/main/f/fakeroot/fakeroot_1.37.1.1-1_amd64.deb"),
    ("9fe004890f90884c23c24c4fb7eaf5afd55b0b79f3bc05c498a9f54191098a81", "pool/main/f/fakeroot/libfakeroot_1.37.1.1-1_amd64.deb"),
    ("eb9408867f4813013dc8ec748d532892f22d2c4b34255d7d13d0bb97d6318793", "pool/main/libp/libplist/libplist-2.0-4_2.6.0-2+b1_amd64.deb"),
    ("9981800ddaeab38b2940b46b317d57776449a159899a15aba3b1610ec4d0018f", "pool/main/libp/libplist/libplist-utils_2.6.0-2+b1_amd64.deb"),
    ("db0d614d61345ca710fb73e75105f1ec6e38898fa7b3aa99fa7eb7d8b0a11d57", "pool/main/l/llvm-toolchain-19/libllvm19_19.1.7-3+b1_amd64.deb"),
    ("0b1b7263f4f45e261099240fdbf00fc14b42b88410fd829e041bf83ea45866cb", "pool/main/l/llvm-toolchain-19/llvm-19_19.1.7-3+b1_amd64.deb"),
    ("73e5c04fac3ec2755793fdcbd405e740887f5acb9d0f7f0362b0dccd3eb22b37", "pool/main/b/binutils-gold/binutils-gold_2.44-2_amd64.deb"),
    ("822bc2d2ef66db1c568bbab64f77966a234f1e17c3caf2065f3ddf75a2926fb0", "pool/main/b/binutils-gold/binutils-gold-x86-64-linux-gnu_2.44-2_amd64.deb"),
    ("07f649b706852af937654295697dcfc7858f3295718ec18681dce1704663e4f2", "pool/main/p/popt/libpopt0_1.19+dfsg-2_amd64.deb"),
    ("ae4136280d73f307f0908d9aa8e0f05d94b9ad8c35124ba9b83cb994c2f337e8", "pool/main/r/rsync/rsync_3.5.0+ds1-0+deb13u2_amd64.deb"),
)
# Optional existing user cache ZIPs. Every .deb member is also verified
# against its independent pin; only those named members are read.
CACHE_ZIPS = (
    ("OmniKit-Debian-tools-cache.zip", "aa22d17495ed8a961dc73c37b6b96ed8cbcbfd643acb754b259d8e9c1ffc347f"),
    ("OmniKit-Debian-gold-cache.zip", "ab9734c72ed118fcc96e5ebbc3c6cb869f47a6bc53248916fe9c074cf799a0ef"),
)
HOST_PREFIX = ("linux", "host")
WRAPPER_PREFIX = '#!/bin/sh\nset -eu\nROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)\n'
LIB_PREFIX = 'LD_LIBRARY_PATH="$ROOT/debian-tools/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec '
WRAPPERS = {
    "fakeroot": WRAPPER_PREFIX + 'exec "$ROOT/debian-tools/usr/bin/fakeroot-sysv" -l "$ROOT/debian-tools/usr/lib/x86_64-linux-gnu/libfakeroot/libfakeroot-sysv.so" -f "$ROOT/debian-tools/usr/bin/faked-sysv" "$@"\n',
    "plistutil": WRAPPER_PREFIX + LIB_PREFIX + '"$ROOT/debian-tools/usr/bin/plistutil" "$@"\n',
    "llvm-nm": WRAPPER_PREFIX + LIB_PREFIX + '"$ROOT/debian-tools/usr/lib/llvm-19/bin/${0##*/}" "$@"\n',
    "llvm-objdump": WRAPPER_PREFIX + LIB_PREFIX + '"$ROOT/debian-tools/usr/lib/llvm-19/bin/${0##*/}" "$@"\n',
    "ld.gold": WRAPPER_PREFIX + 'exec "$ROOT/debian-tools/usr/bin/x86_64-linux-gnu-ld.gold" "$@"\n',
    "rsync": WRAPPER_PREFIX + LIB_PREFIX + '"$ROOT/debian-tools/usr/bin/rsync" "$@"\n',
}
VERSIONS = {"fakeroot": "1.37.1.1", "plistutil": "2.6.0", "llvm-nm": "19.1.7",
            "llvm-objdump": "19.1.7", "ld.gold": "1.16", "rsync": "3.5.0"}
ACTIVATE = '''# Source for Linux host regression tests only (Bash).
_omnikit_host_cache="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export OMNIKIT_TOOLCHAIN_CACHE="$_omnikit_host_cache"
export THEOS="$_omnikit_host_cache/theos"
export TMPDIR="$_omnikit_host_cache/tmp"
export PATH="$_omnikit_host_cache/bin:$THEOS/toolchain/swift/bin:/usr/bin:$PATH"
export SWIFTC="$THEOS/toolchain/swift/bin/swiftc"
export OMNIKIT_HOST_SWIFTC="$SWIFTC"
unset _omnikit_host_cache
'''


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(stream):
    value = hashlib.sha256()
    while chunk := stream.read(1024 * 1024):
        value.update(chunk)
    return value.hexdigest()


def file_digest(path):
    require(path.is_file() and not path.is_symlink(), f"Not a regular file: {path}")
    with path.open("rb") as stream:
        return digest(stream)


def verify(path, expected, size=None):
    require(path.resolve() == path, f"Symlinked archive path: {path}")
    require(size is None or path.stat().st_size == size, f"Pinned size mismatch: {path}")
    require(file_digest(path) == expected, f"Pinned SHA256 mismatch: {path}")
    return path


def directory(path, check=False):
    require(path.resolve() == path and not path.is_symlink(), f"Symlinked directory: {path}")
    if not check:
        path.mkdir(mode=0o700, parents=True, exist_ok=True)
    require(path.is_dir(), f"Missing cache directory: {path}")
    return path


def validate_cache(cache, repo):
    require(cache.is_absolute() and cache.name == ".omnikit-toolchain-cache", "Use an absolute .omnikit-toolchain-cache directory")
    require(cache.resolve() == cache and cache.parent.is_dir(), "Cache parent must exist and path must not use symlinks")
    require(not cache.is_relative_to(repo.resolve()), "Cache must be outside the project checkout")
    for suffix in ("theos/.git", "theos/sdks", "theos/vendor", "theos/toolchain/linux/iphone"):
        require(not os.path.lexists(cache / suffix), f"Refusing a full/iOS toolchain cache: {suffix}")
    return cache


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dir", type=Path, required=True, help="absolute private .omnikit-toolchain-cache outside the checkout")
    parser.add_argument("--archives", type=Path, help="read-only directory with pinned archive and optional Debian ZIPs/raw packages (default: cache/recovery-v3)")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="offline verification only (uses transient smoke-test files)")
    mode.add_argument("--download", action="store_true", help="explicitly allow missing pinned public archives to be downloaded")
    return parser.parse_args(argv)


def download(url, destination, expected, size=None):
    # Curl config disabled, HTTPS only, bounded, and no retry/alternate source.
    # Download only the constant allowlisted public release/archive URLs below.
    require(url == SWIFT_URL or url in {DEBIAN_URL + path for _, path in DEBIAN_PINS}, "Unapproved download URL")
    require(not os.path.lexists(destination), f"Refusing overwrite: {destination}")
    with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
        partial = Path(temp) / "archive.part"
        subprocess.run(["curl", "-q", "--proto", "=https", "--proto-redir", "=https", "--connect-timeout", "15",
                        "--max-time", "420", "--fail", "--location", "--silent", "--show-error", url, "-o", str(partial)], check=True)
        verify(partial, expected, size)
        partial.rename(destination)
    return destination


def locate_archive(local, external, expected, size, url, allow_download=False):
    for path in dict.fromkeys((local, external)):
        if os.path.lexists(path):
            return verify(path, expected, size)
    require(allow_download, f"Missing pinned archive (offline): {local.name}")
    return download(url, local, expected, size)


def debian_archive(name, expected, url, cache, archives, check=False, allow_download=False):
    target = cache / "debian-packages" / name
    if os.path.lexists(target):
        return verify(target, expected)
    require(not check, f"Missing installed package archive: {name}")
    for raw in (archives / name, archives / "debian-packages" / name):
        if os.path.lexists(raw):
            verify(raw, expected)
            with target.open("xb") as output, raw.open("rb") as source:
                shutil.copyfileobj(source, output)
            return verify(target, expected)
    for filename, zip_sha in CACHE_ZIPS:
        archive = archives / filename
        if not os.path.lexists(archive):
            continue
        with zipfile.ZipFile(verify(archive, zip_sha)) as bundle:
            member = "debian-packages/" + name
            if member in bundle.namelist():
                payload = bundle.read(member)
                require(hashlib.sha256(payload).hexdigest() == expected, f"Pinned package mismatch: {name}")
                with target.open("xb") as output:
                    output.write(payload)
                return verify(target, expected)
    require(allow_download, f"Missing pinned Debian package (offline): {name}")
    return download(url, target, expected)


def tree_paths(root):
    for base, directories, files in os.walk(root, followlinks=False):
        for name in directories + files:
            yield Path(base) / name


def tree_entries(root):
    entries = {}
    for path in tree_paths(root):
        key = path.relative_to(root).as_posix()
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            entries[key] = ("link", os.readlink(path))
        elif stat.S_ISDIR(mode):
            entries[key] = ("dir",)
        else:
            require(stat.S_ISREG(mode), f"Unexpected file type: {path}")
            entries[key] = ("file", bool(mode & stat.S_IXUSR), file_digest(path))
    return entries


def audit_host(archive, destination, install, expected_counts=SWIFT_MEMBERS):
    """Stream the pinned archive, allow only host members, verify existing bytes."""
    count = selected = 0
    expected_paths = set()
    with tarfile.open(archive, "r|xz") as source:
        def host_members():
            nonlocal count, selected
            for member in source:
                path = PurePosixPath(member.name)
                require(not path.is_absolute() and ".." not in path.parts, "Unsafe compiler archive path")
                require(member.isfile() or member.isdir() or member.issym() or member.islnk(), "Unexpected compiler archive member type")
                require(not any(p.endswith(".sdk") for p in path.parts) and path.name not in {"SDKSettings.plist", "SDKSettings.json"}, "Compiler archive contains SDK material")
                tarfile.data_filter(member, destination)
                count += 1
                if path.parts[:2] != HOST_PREFIX:
                    continue
                selected += 1
                require(not member.islnk() or PurePosixPath(member.linkname).parts[:2] == HOST_PREFIX, "Compiler host hardlink escapes host subtree")
                if member.issym():
                    link = PurePosixPath(posixpath.normpath(str(path.parent / member.linkname)))
                    require(link.parts[:2] == HOST_PREFIX, "Compiler host symlink escapes host subtree")
                expected_paths.add(path)
                expected_paths.update(parent for parent in path.parents if parent.parts[:2] == HOST_PREFIX)
                yield member, path
        if install:
            source.extractall(destination, members=(member for member, _ in host_members()), filter="data")
        else:
            for member, relative in host_members():
                path = destination / str(relative)
                if member.issym():
                    require(path.is_symlink() and os.readlink(path) == member.linkname, f"Host symlink mismatch: {relative}")
                elif member.isdir():
                    require(path.is_dir() and not path.is_symlink(), f"Missing host directory: {relative}")
                elif member.islnk():
                    require(path.is_file() and not path.is_symlink() and path.samefile(destination / member.linkname), f"Host hardlink mismatch: {relative}")
                else:
                    with source.extractfile(member) as content:
                        require(file_digest(path) == digest(content), f"Host file pin mismatch: {relative}")
                    require(bool(path.stat().st_mode & stat.S_IXUSR) == bool(member.mode & stat.S_IXUSR), f"Host executable mode mismatch: {relative}")
    require(selected and (expected_counts is None or (count, selected) == expected_counts), "Unexpected compiler archive member counts")
    host = destination.joinpath(*HOST_PREFIX)
    actual_paths = {PurePosixPath(*HOST_PREFIX)} | {PurePosixPath(path.relative_to(destination).as_posix()) for path in tree_paths(host)}
    require(actual_paths == expected_paths, "Unexpected or missing installed host members")
    return count, selected


def install_host(archive, cache, check):
    toolchain = cache / "theos/toolchain"
    host = toolchain.joinpath(*HOST_PREFIX)
    if host.exists() or check:
        require(host.is_dir() and not host.is_symlink(), "Missing/invalid existing host compiler")
        counts = audit_host(archive, toolchain, install=False)
        print(f"[skip] Existing host compiler matches pinned archive ({counts[1]} host members)")
        return
    with tempfile.TemporaryDirectory(dir=cache / "tmp") as work:
        stage = Path(work)
        counts = audit_host(archive, stage, install=True)
        directory(host.parent)
        require(not os.path.lexists(host), "Host compiler destination already exists")
        stage.joinpath(*HOST_PREFIX).rename(host)
    print(f"[install] Verified {counts[1]} Linux host members; skipped {counts[0] - counts[1]} other members")


def install_debian(packages, cache, check):
    destination = cache / "debian-tools"
    if check:
        require(destination.is_dir(), "Missing installed Debian tools")
    with tempfile.TemporaryDirectory(dir=cache / "tmp") as work:
        stage = Path(work) / "debian-tools"
        stage.mkdir()
        for package in sorted(packages):
            arch = subprocess.check_output(["dpkg-deb", "-f", str(package), "Architecture"], text=True).strip()
            require(arch == "amd64", f"Unexpected package architecture: {package.name}")
            subprocess.run(["dpkg-deb", "-x", str(package), str(stage)], check=True)
        if destination.exists():
            require(destination.is_dir() and not destination.is_symlink(), "Invalid Debian tool directory")
            require(tree_entries(destination) == tree_entries(stage), "Existing Debian tool bytes differ from pinned packages; use a fresh cache")
            print("[skip] Existing Debian tool bytes match pinned packages")
        else:
            require(not check and not os.path.lexists(destination), "Missing/invalid Debian tool directory")
            stage.rename(destination)
            print("[install] Pinned Debian host tools (no maintainer scripts)")


def install_file(path, content, mode, check):
    expected = content.encode()
    if os.path.lexists(path):
        require(path.is_file() and not path.is_symlink() and path.read_bytes() == expected, f"Existing cache file mismatch: {path}")
        require(bool(path.stat().st_mode & stat.S_IXUSR) == bool(mode & stat.S_IXUSR), f"Existing cache mode mismatch: {path}")
    else:
        require(not check, f"Missing cache file: {path}")
        with path.open("xb") as output:
            output.write(expected)
        path.chmod(mode)


def driver_links(cache, check):
    driver = cache / "theos/toolchain/linux/host/bin/swift-driver"
    require(driver.is_file() and not driver.is_symlink() and os.access(driver, os.X_OK), "Missing pinned host swift-driver")
    folder = directory(cache / "theos/toolchain/swift/bin", check)
    for name in ("swift", "swiftc"):
        link = folder / name
        if os.path.lexists(link):
            require(link.is_symlink() and link.resolve() == driver, f"Existing compiler link mismatch: {link}")
        else:
            require(not check, f"Missing compiler link: {link}")
            link.symlink_to(driver)
    return folder / "swiftc"


def smoke(cache, compiler):
    environment = os.environ.copy()
    for name in ("LD_PRELOAD", "LD_LIBRARY_PATH"):
        environment.pop(name, None)
    environment["PATH"] = f"{cache / 'bin'}:{compiler.parent}:/usr/bin:/bin"
    environment["TMPDIR"] = str(cache / "tmp")
    def output(args):
        return subprocess.check_output([str(arg) for arg in args], env=environment, stderr=subprocess.STDOUT, text=True, timeout=60)
    version = output([compiler, "--version"])
    require("Swift version 5.8 (swift-5.8-RELEASE)" in version and "x86_64-unknown-linux-gnu" in version, "Unexpected host Swift version")
    for tool, pin in VERSIONS.items():
        require(pin in output([cache / "bin" / tool, "--version"]), f"Unexpected host tool version: {tool}")
    with tempfile.TemporaryDirectory(dir=cache / "tmp") as work:
        source = Path(work) / "smoke.swift"
        binary = Path(work) / "smoke"
        marker = "OMNIKIT_PINNED_SWIFT58_HOST_EXECUTION_PASS"
        source.write_text(f'print("{marker}")\n')
        subprocess.run([str(compiler), str(source), "-o", str(binary)], env=environment, check=True, timeout=60)
        require(output([binary]).strip() == marker, "Host compiler smoke did not execute")
        print(marker)
    print(version.strip())


def run(options):
    repo = Path(__file__).resolve().parents[3]
    cache = validate_cache(options.dir, repo)
    require(platform.system() == "Linux" and platform.machine() == "x86_64", "Requires x86_64 Linux")
    release = platform.freedesktop_os_release()
    require(release.get("ID") == "debian" and release.get("VERSION_ID") == "13", "Pinned host tools require Debian 13")
    require(hasattr(tarfile, "data_filter"), "Requires Python 3.12+ safe tar extraction")
    for child in ("", "bin", "tmp", "debian-packages", "recovery-v3", "theos", "theos/toolchain", "theos/toolchain/linux"):
        directory(cache / child, options.check)
    archives = options.archives or cache / "recovery-v3"
    require(archives.is_absolute() and archives.resolve() == archives and archives.is_dir(), "Archives must be an existing absolute, non-symlinked directory")
    archive = locate_archive(cache / "recovery-v3" / SWIFT_NAME, archives / SWIFT_NAME, SWIFT_SHA, SWIFT_SIZE, SWIFT_URL, options.download)
    packages = [debian_archive(Path(path).name, sha, DEBIAN_URL + path, cache, archives, options.check, options.download) for sha, path in DEBIAN_PINS]
    install_host(archive, cache, options.check)
    install_debian(packages, cache, options.check)
    for name, body in WRAPPERS.items():
        install_file(cache / "bin" / name, body, 0o700, options.check)
    compiler = driver_links(cache, options.check)
    smoke(cache, compiler)
    activation = cache / "activate-host-only.sh"
    if not options.check or os.path.lexists(activation):
        install_file(activation, ACTIVATE, 0o600, options.check)
    print("OMNIKIT_HOST_TOOLCHAIN_PASS host_only=true sdk=not-restored")
    if activation.is_file():
        print(f"Source {activation} for host tests.")
    else:
        print(f"Host compiler: {compiler}; run offline setup to create activation script.")


if __name__ == "__main__":
    os.umask(0o077)
    try:
        run(parse_args())
    except (ValueError, OSError, tarfile.TarError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        print(f"Host setup stopped: {error}", file=sys.stderr)
        sys.exit(1)

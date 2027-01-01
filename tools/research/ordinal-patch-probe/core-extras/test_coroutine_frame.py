import ctypes
from pathlib import Path
import subprocess
import tempfile
import unittest


class CoroutineFrameTests(unittest.TestCase):
    def test_frames_are_writable_and_independently_owned(self):
        with tempfile.TemporaryDirectory() as output:
            library = Path(output) / "frame.so"
            source = Path(__file__).resolve().parents[4] / "Tweaks/Compatibility/SwiftCore/Metadata/CoroutineFrame.c"
            subprocess.run(["cc", "-shared", "-fPIC", str(source), "-o", str(library)], check=True)
            allocate = ctypes.CDLL(str(library)).swift_coroFrameAlloc
            allocate.argtypes = [ctypes.c_size_t]
            allocate.restype = ctypes.c_void_p
            release = ctypes.CDLL(None).free
            release.argtypes = [ctypes.c_void_p]
            release.restype = None
            frames = []
            try:
                for size in (0, 1, 40, 4096):
                    ptr = allocate(size)
                    self.assertTrue(ptr)
                    self.assertNotIn(ptr, frames)
                    frames.append(ptr)
                    ctypes.memset(ptr, len(frames), max(1, size))
                for index, (ptr, length) in enumerate(zip(frames, (1, 1, 40, 4096)), 1):
                    self.assertEqual(ctypes.string_at(ptr, length), bytes([index]) * length)
            finally:
                for ptr in frames:
                    release(ptr)

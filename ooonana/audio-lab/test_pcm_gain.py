import os
import pathlib
import shlex
import struct
import subprocess
import tempfile
import unittest


class PcmGainTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.exe = pathlib.Path(tmp.name) / "pcm_gain"
        source = pathlib.Path(__file__).with_name("pcm_gain.c")
        subprocess.run(shlex.split(os.getenv("CC", "cc")) + [
            "-std=c99", "-Wall", "-Wextra", "-Wconversion", "-Werror",
            "-O2", str(source), "-o", str(cls.exe)
        ], check=True)

    def run_filter(self, level, raw):
        return subprocess.run([self.exe, str(level)], capture_output=True, input=raw)

    def test_unity_is_bit_exact_over_many_chunks(self):
        raw = struct.pack("<65536h", *range(-32768, 32768))
        result = self.run_filter(100, raw)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, raw)

    def test_zero_is_silence_and_does_not_change_duration(self):
        raw = struct.pack("<4h", -32768, -1, 1, 32767)
        result = self.run_filter(0, raw)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout, b"\x00" * len(raw))

    def test_half_gain_preserves_sign(self):
        raw = struct.pack("<4h", -32768, -101, 101, 32767)
        result = self.run_filter(50, raw)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(struct.unpack("<4h", result.stdout), (-16384, -50, 50, 16383))

    def test_rejects_out_of_range_or_invalid_volume(self):
        for volume in (-1, 101, "0.5", "nan", "99%", ""):
            with self.subTest(volume=volume):
                result = self.run_filter(volume, b"\x01\x02")
                self.assertEqual(result.returncode, 2)
                self.assertEqual(result.stdout, b"")

    def test_reports_odd_trailing_byte(self):
        result = self.run_filter(100, b"\x01\x02\x03")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, b"\x01\x02")
        self.assertIn(b"truncated", result.stderr)

    def test_empty_input(self):
        result = self.run_filter(20, b"")
        self.assertEqual((result.returncode, result.stdout), (0, b""))


if __name__ == "__main__":
    unittest.main()

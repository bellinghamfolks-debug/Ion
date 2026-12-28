import pathlib
import subprocess
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class GuidesTests(unittest.TestCase):
    def test_guides_are_up_to_date_and_complete(self):
        """Seven languages everywhere, and every dua and ayah is a reference that exists."""
        r = subprocess.run([sys.executable, str(ROOT / "content/data/build_guides.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()

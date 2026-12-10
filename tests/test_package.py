"""Check archive identity and contents from a differently named checkout."""

from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile


class PackageTest(unittest.TestCase):
    def setUp(self):
        self.source = Path(__file__).resolve().parents[1]
        self.metadata = (self.source / "LootRollsPlus.toc").read_text(encoding="utf-8")
        metadata = self.metadata
        version = re.search(r"^## Version: (\S+)$", metadata, re.MULTILINE).group(1)
        self.files = ["LootRollsPlus.toc", "LICENSE", "README.md", "CHANGELOG.md",
                      "media/addon-icon.png", "media/font-star-filled.tga", "media/font-star-outline.tga",
                      *re.findall(r"^\w+\.lua$", metadata, re.MULTILINE)]
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / "review-checkout"
        self.archive = Path(temporary.name) / f"LootRollsPlus-{version}.zip"
        for name in [*self.files, "tests/package.py"]:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(self.source / name, target)

    def test_checkout_name_does_not_change_installed_addon_name(self):
        subprocess.run([sys.executable, self.root / "tests/package.py", self.archive],
                       capture_output=True, check=True)
        with ZipFile(self.archive) as bundle:
            self.assertCountEqual(bundle.namelist(), [f"LootRollsPlus/{name}" for name in self.files])
            for name in self.files:
                self.assertEqual(bundle.read(f"LootRollsPlus/{name}"), (self.root / name).read_bytes())

    def test_conflicting_version_does_not_replace_existing_archive(self):
        self.archive.write_bytes(b"existing artifact")
        toc = self.root / "LootRollsPlus.toc"
        toc.write_text(self.metadata + "\n## Version: 99.99.99\n", encoding="utf-8")
        result = subprocess.run([sys.executable, self.root / "tests/package.py", self.archive], capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"exactly one valid version", result.stderr)
        self.assertEqual(self.archive.read_bytes(), b"existing artifact")

    def test_validates_the_same_toc_bytes_it_packages(self):
        toc = self.root / "LootRollsPlus.toc"
        packager = self.root / "tests/package.py"
        read_bytes = Path.read_bytes

        def read_with_modified_toc(path):
            data = read_bytes(path)
            return data + b"\n## Version: 99.99.99\n" if path == toc else data

        with patch.object(Path, "read_bytes", read_with_modified_toc), patch.object(sys, "argv", [str(packager), str(self.archive)]):
            with redirect_stderr(StringIO()), redirect_stdout(StringIO()), self.assertRaises(SystemExit) as exit_result:
                runpy.run_path(str(packager), run_name="__main__")
        self.assertEqual(exit_result.exception.code, 2)
        self.assertFalse(self.archive.exists())


if __name__ == "__main__":
    unittest.main()

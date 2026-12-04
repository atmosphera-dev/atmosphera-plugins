"""Behavior of the filesystem operations used by the Playground engine."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


FILESYSTEM = Path(os.environ.get("PLAYGROUND_FILESYSTEM", Path(__file__).resolve().parents[1] / "filesystem.py"))


class FilesystemTests(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory()
        self.addCleanup(self.scratch.cleanup)
        self.root = Path(self.scratch.name)

    def fs(self, operation, root, *args, payload=None):
        return subprocess.run(
            [sys.executable, "-B", str(FILESYSTEM), operation, str(root), *args],
            input=json.dumps(payload), capture_output=True, text=True, timeout=10,
        )

    def read(self, path):
        result = self.fs("read-sidecar", path)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_sidecar_replacement_survives_new_process_and_invalid_write(self):
        path = self.root / "drafts" / "widget-123456" / "draft.json"
        self.assertIsNone(self.read(path))
        first = {"base": "abc", "id": 4, "generation": 7, "changes": {"Sun.qml": "é\n"}}
        second = {**first, "generation": 8, "changes": {"Sun.qml": None, "Face.qml": "new"}}
        for draft in (first, second):
            result = self.fs("write-sidecar", path, payload=draft)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.read(path), draft)
            self.assertEqual(list(path.parent.iterdir()), [path])
        result = self.fs("write-sidecar", path, payload=["not a sidecar"])
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.read(path), second)
        self.assertEqual(self.fs("clear-sidecar", path).returncode, 0)
        self.assertIsNone(self.read(path))

    def test_materialize_nested_text_delete_regular_and_leave_original_unread(self):
        (self.root / "Old.qml").write_text("old")
        (self.root / "Main.qml").write_text("applied")
        result = self.fs("overlay", self.root, payload={"Old.qml": None, "parts/Sun.qml": "Item {}\r\n"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.root / "Old.qml").exists())
        self.assertEqual((self.root / "parts" / "Sun.qml").read_bytes(), b"Item {}\r\n")
        self.assertEqual((self.root / "Main.qml").read_text(), "applied")

    def test_overlay_validates_all_paths_before_writing(self):
        outside = self.root / "outside"
        outside.mkdir()
        (self.root / "alias").symlink_to(outside, target_is_directory=True)
        for invalid in ("../X.qml", "/X.qml", ".gIT/config", "alias/X.qml", "outside", "a/../b.qml"):
            with self.subTest(invalid=invalid):
                result = self.fs("overlay", self.root, payload={"Allowed.qml": "ok", invalid: None})
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("symlink" if invalid == "alias/X.qml" else "Expected", result.stderr)
                self.assertFalse((self.root / "Allowed.qml").exists())
        self.assertEqual(list(outside.iterdir()), [])

    def test_conflicting_overlay_shapes_do_not_write_any_file(self):
        result = self.fs("overlay", self.root, payload={"components": "a file", "components/Sun.qml": "Item {}"})
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Expected", result.stderr)
        self.assertFalse((self.root / "components").exists())

    def test_optional_file_distinguishes_absent_from_empty_and_refuses_symlinks(self):
        (self.root / "Blank.qml").touch()
        (self.root / "Link.qml").symlink_to("Blank.qml")
        for rel, expected in (("missing/Sun.qml", None), ("Blank.qml", "")):
            result = self.fs("read-optional", self.root, rel)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(result.stdout), expected)
        self.assertIn("symlink", self.fs("read-optional", self.root, "Link.qml").stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)

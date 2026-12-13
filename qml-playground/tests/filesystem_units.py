"""Behavior of the filesystem operations used by the Playground engine."""

import importlib.util
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


FILESYSTEM = Path(os.environ.get("PLAYGROUND_FILESYSTEM", Path(__file__).resolve().parents[1] / "filesystem.py"))
SPEC = importlib.util.spec_from_file_location("playground_filesystem", FILESYSTEM)
filesystem = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(filesystem)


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

    def test_stage_file_copies_neighbours_and_overlays_entry(self):
        source = self.root / "chosen"
        stage = self.root / "stage"
        for name in ("lib", ".hidden"):
            (source / name).mkdir(parents=True)
        (self.root / "outside.qml").write_text("outside")
        (source / "Gauge.qml").symlink_to(self.root / "outside.qml")
        (source / "Outside.qml").symlink_to(self.root / "outside.qml")
        (source / "lib" / "escape").symlink_to(self.root, target_is_directory=True)
        os.mkfifo(source / "fifo")
        copied = {"Needle.qml", "art.png", "qmldir", "lib/Scale.js", "lib/Math.mjs", "lib/qmldir"}
        for name in copied | {"lib/not-copied.png", ".hidden/Secret.qml"}:
            (source / name).write_bytes(b"sample\0\xff")
        stage.mkdir()
        result = self.fs("stage-user-file", stage, str(source / "Gauge.qml"), payload="draft\r\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual({str(p.relative_to(stage)) for p in stage.rglob("*") if p.is_file()}, copied | {"Gauge.qml"})
        self.assertEqual((stage / "Gauge.qml").read_bytes(), b"draft\r\n")
        for name in copied:
            self.assertEqual((stage / name).read_bytes(), b"sample\0\xff")
        self.assertEqual((self.root / "outside.qml").read_text(), "outside")

    def test_stage_file_skips_unreadable_neighbour(self):
        source = self.root / "chosen"
        stage = self.root / "stage"
        source.mkdir()
        stage.mkdir()
        hidden = source / "Hidden.asset"
        hidden.touch(mode=0)
        (source / "Needle.qml").write_text("needle")
        result = self.fs("stage-user-file", stage, str(source / "Gauge.qml"), payload="draft")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Hidden.asset", result.stderr)
        self.assertFalse((stage / hidden.name).exists())
        self.assertEqual((stage / "Gauge.qml").read_text(), "draft")
        self.assertEqual((stage / "Needle.qml").read_text(), "needle")

    def test_stage_file_skips_non_code_over_50_mb(self):
        source = self.root / "chosen"
        stage = self.root / "stage"
        source.mkdir()
        stage.mkdir()
        with (source / "Large.asset").open("wb") as large:
            large.truncate(50_000_001)
        (source / "icon.png").write_bytes(b"image")
        result = self.fs("stage-user-file", stage, str(source / "Gauge.qml"), payload="draft")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Large.asset", result.stderr)
        self.assertFalse((stage / "Large.asset").exists())
        self.assertEqual((stage / "icon.png").read_bytes(), b"image")
        self.assertEqual((stage / "Gauge.qml").read_text(), "draft")

    def test_copy_neighbour_drops_partial_source_reads_but_propagates_destination_errors(self):
        (self.root / "Needle.qml").write_bytes(b"needle")
        fd = filesystem.open_user_parent(self.root)
        self.addCleanup(os.close, fd)
        target = self.root / "stage" / "Needle.qml"
        with mock.patch.object(os, "read", side_effect=[b"partial", OSError("source read failed")]):
            self.assertEqual(filesystem.copy_neighbour(fd, target.name, target, True), (False, "source read failed"))
        self.assertFalse(target.exists())
        target.mkdir()
        with self.assertRaises(IsADirectoryError):
            filesystem.copy_neighbour(fd, target.name, target, True)

    def test_stage_file_reports_only_copied_code_sources_for_watching(self):
        source = self.root / "desk"
        stage = self.root / "stage"
        (source / "lib").mkdir(parents=True)
        stage.mkdir()
        names = ["Needle.qml", "lib/Math.mjs", "lib/Scale.js", "lib/qmldir"]
        for name in names + ["Gauge.qml", "art.png"]:
            (source / name).touch()
        (source / "link.qml").symlink_to(source / "Needle.qml")
        result = self.fs("stage-user-file", stage, str(source / "Gauge.qml"), payload="draft")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), [str(source / name) for name in names])

    def test_stage_file_keeps_entry_when_source_folder_disappears(self):
        stage = self.root / "stage"
        stage.mkdir()
        result = self.fs("stage-user-file", stage, str(self.root / "missing/Gauge.qml"), payload="accepted")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((stage / "Gauge.qml").read_text(), "accepted")

    def test_read_neighbour_reads_current_bytes_without_following_links(self):
        folder = self.root / "desk"
        (folder / "lib").mkdir(parents=True)
        script = folder / "lib" / "Scale.js"
        for raw in (b"old", b"new\r\n"):
            script.write_bytes(raw)
            result = self.fs("read-neighbour", folder, "lib/Scale.js")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(result.stdout), raw.decode())
        (folder / "link").symlink_to(self.root, target_is_directory=True)
        (folder / "escape.js").symlink_to(script)
        for rel in ("../escape.js", "link/desk/lib/Scale.js", "escape.js", "missing.qml"):
            self.assertNotEqual(self.fs("read-neighbour", folder, rel).returncode, 0)

    def test_forget_file_versions_drops_only_history_and_draft(self):
        file = self.root / "Gauge.qml"
        file.write_bytes(b"current\r\n")
        slot = self.root / "data" / "files" / "file:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
        history = slot / "history"
        history.mkdir(parents=True)
        (history / "HEAD").write_text("ref: refs/heads/versions\n")
        (slot / "draft").write_text('{"changes": {"Gauge.qml": "draft"}}')
        (slot / "sequence").write_text("4")
        for _ in range(2):
            result = self.fs("forget-file-versions", slot)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(list(slot.iterdir()), [slot / "sequence"])
            self.assertEqual(file.read_bytes(), b"current\r\n")

    def test_forget_file_versions_refuses_an_unresolved_intent(self):
        slot = self.root / "file-slot"
        history = slot / "history"
        history.mkdir(parents=True)
        filesystem.write_sidecar(slot / "write-intent", {"before": None, "after": "installed"})
        filesystem.write_sidecar(slot / "draft", {"changes": {"Gauge.qml": "installed"}})
        result = self.fs("forget-file-versions", slot)
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(history.is_dir())
        self.assertEqual(self.read(slot / "write-intent")["after"], "installed")
        self.assertEqual(self.read(slot / "draft")["changes"]["Gauge.qml"], "installed")
        filesystem.clear_sidecar(slot / "write-intent")
        self.assertEqual(self.fs("forget-file-versions", slot).returncode, 0)
        self.assertEqual(list(slot.iterdir()), [])

    def test_write_user_file_replaces_regular_file_with_exact_bytes(self):
        path = self.root / "Gauge.qml"
        path.write_bytes(b"old")
        payload = b"Item { /* \xc3\xa9 */ }\r\n\0\xff"
        filesystem.write_user_file(path, payload)
        self.assertEqual(path.read_bytes(), payload)
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_write_user_file_command_encodes_the_draft_without_newline_conversion(self):
        path = self.root / "Gauge.qml"
        result = self.fs("write-user-file", path, payload="é\r\n")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(path.read_bytes(), b"\xc3\xa9\r\n")

    def test_snapshot_distinguishes_absence_empty_and_read_errors(self):
        path = self.root / "parent" / "Gauge.qml"
        self.assertEqual(filesystem.user_file_snapshot(path), {"hash": None, "content": None})
        path.parent.mkdir()
        path.touch()
        self.assertEqual(filesystem.user_file_snapshot(path), {"hash": filesystem.file_digest(b""), "content": ""})
        path.write_bytes(b"\xff")
        with self.assertRaises(UnicodeDecodeError):
            filesystem.user_file_snapshot(path)
        path.unlink()
        os.mkfifo(path)
        with self.assertRaisesRegex(ValueError, "regular file"):
            filesystem.user_file_snapshot(path)

    def test_nearest_existing_directory_rearms_down_the_recreated_path(self):
        parent = self.root / "a" / "b"
        self.assertEqual(filesystem.nearest_existing_directory(parent), self.root)
        parent.parent.mkdir()
        self.assertEqual(filesystem.nearest_existing_directory(parent), parent.parent)
        parent.mkdir()
        self.assertEqual(filesystem.nearest_existing_directory(parent), parent)

    def test_watch_directories_cover_parent_disappearance_and_recreation(self):
        parent = self.root / "desk"
        parent.mkdir()
        self.assertEqual(filesystem.user_file_watch_directories([parent, parent]), [parent, self.root])
        parent.rmdir()
        self.assertEqual(filesystem.user_file_watch_directories([parent, parent]), [self.root])

    def test_user_file_digest_matches_utf8_snapshot(self):
        path = self.root / "Gauge.qml"
        text = "é\r\nno newline"
        path.write_bytes(text.encode("utf-8"))
        result = self.fs("user-file-digest", self.root, payload=text)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), filesystem.user_file_snapshot(path)["hash"])

    def test_write_checks_bytes_at_replacement_boundary(self):
        path = self.root / "Gauge.qml"
        path.write_bytes(b"original")
        before = filesystem.file_digest(b"original")
        original_fsync = os.fsync

        def change_while_staging(fd):
            if stat.S_ISREG(os.fstat(fd).st_mode):
                path.write_bytes(b"outside")
            return original_fsync(fd)

        with mock.patch.object(os, "fsync", side_effect=change_while_staging):
            with self.assertRaisesRegex(ValueError, "changed on disk"):
                filesystem.write_user_file(path, b"draft", path, before)
        self.assertEqual(path.read_bytes(), b"outside")
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_write_checks_expected_absence(self):
        path = self.root / "Gauge.qml"
        filesystem.write_user_file(path, b"created", path, None)
        with self.assertRaisesRegex(ValueError, "changed on disk"):
            filesystem.write_user_file(path, b"must not overwrite", path, None)
        self.assertEqual(path.read_bytes(), b"created")

    def test_write_user_file_uses_plain_replace_for_existing_and_absent_destinations(self):
        for before in (None, b"old"):
            with self.subTest(before=before):
                path = self.root / "Gauge.qml"
                if before is not None:
                    path.write_bytes(before)
                with mock.patch.object(os, "replace", wraps=os.replace) as replace:
                    filesystem.write_user_file(path, b"new", path, filesystem.file_digest(before))
                replace.assert_called_once()
                self.assertEqual(path.read_bytes(), b"new")
                self.assertEqual(list(self.root.iterdir()), [path])
                path.unlink()

    def test_write_user_file_leaves_unrelated_siblings_and_can_retry(self):
        path = self.root / "Gauge.qml"
        sibling = self.root / ".Gauge.qml.playground-tmp"
        sibling.write_bytes(b"unrelated")
        filesystem.write_user_file(path, b"new", path, None)
        self.assertEqual(path.read_bytes(), b"new")
        self.assertEqual(sibling.read_bytes(), b"unrelated")

    def test_write_user_file_replaces_symlink_target_and_leaves_link(self):
        folder = self.root / "target"
        folder.mkdir()
        target = folder / "Other.qml"
        target.write_bytes(b"old")
        link = self.root / "Gauge.qml"
        link.symlink_to("target/Other.qml")
        filesystem.write_user_file(link, b"new")
        self.assertEqual(target.read_bytes(), b"new")
        self.assertEqual(os.readlink(link), "target/Other.qml")
        self.assertEqual(set(self.root.iterdir()), {folder, link})
        self.assertEqual(list(folder.iterdir()), [target])

    def test_write_user_file_creates_only_in_an_existing_directory(self):
        path = self.root / "Gauge.qml"
        filesystem.write_user_file(path, b"new")
        self.assertEqual(path.read_bytes(), b"new")
        with self.assertRaises(OSError):
            filesystem.write_user_file(self.root / "absent" / path.name, b"new")
        with self.assertRaises(OSError):
            filesystem.write_user_file(path / "not-a-directory.qml", b"new")
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_write_user_file_refuses_a_directory(self):
        path = self.root / "Gauge.qml"
        path.mkdir()
        with self.assertRaises(ValueError):
            filesystem.write_user_file(path, b"new")
        self.assertTrue(path.is_dir())
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_write_user_file_refuses_a_link_to_root_before_creating_a_sibling(self):
        link = self.root / "Gauge.qml"
        link.symlink_to("/")
        original_open = os.open

        def forbid_creation(name, flags, *args, **kwargs):
            self.assertFalse(flags & os.O_CREAT)
            return original_open(name, flags, *args, **kwargs)

        with mock.patch.object(os, "open", side_effect=forbid_creation):
            with self.assertRaises(ValueError):
                filesystem.write_user_file(link, b"new")
        self.assertEqual(os.readlink(link), "/")

    def test_write_user_file_refuses_a_device_node(self):
        # Use the real device node's metadata, but keep the destination inside
        # the fixture even if the regular-file check regresses.
        info = Path("/dev/null").stat()
        path = self.root / "Gauge.qml"
        path.touch()
        original_stat = os.stat

        def device_metadata(name, **kwargs):
            if name == path.name and kwargs.get("dir_fd") is not None:
                return info
            return original_stat(name, **kwargs)

        with mock.patch.object(os, "stat", side_effect=device_metadata):
            with self.assertRaises(ValueError):
                filesystem.write_user_file(path, b"new")
        self.assertEqual(path.read_bytes(), b"")
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_write_user_file_removes_its_temp_when_rename_fails(self):
        path = self.root / "Gauge.qml"
        path.write_bytes(b"old")

        def reject_rename(source, destination, *, src_dir_fd, dst_dir_fd):
            self.assertEqual(src_dir_fd, dst_dir_fd)
            self.assertEqual(destination, path.name)
            self.assertEqual(filesystem.read_user_bytes(src_dir_fd, source), b"new")
            raise OSError("rename failed")

        with mock.patch.object(os, "replace", side_effect=reject_rename):
            with self.assertRaisesRegex(OSError, "rename failed"):
                filesystem.write_user_file(path, b"new")
        self.assertEqual(path.read_bytes(), b"old")
        self.assertEqual(list(self.root.iterdir()), [path])

    def test_inspection_shell(self):
        (self.root / "Services").mkdir()
        (self.root / "Services" / "Theming").mkdir()
        certified = "Services/Theming/PluginThemeSource.qml"
        (self.root / certified).write_text("QtObject {}")
        (self.root / "Services" / "Theme.qml").write_text("QtObject {}")
        (self.root / "Services" / "Utility.js").write_text("value = 1")
        (self.root / "Alias.qml").symlink_to(self.root / "Services" / "Theme.qml")
        (self.root / ".git").mkdir()
        (self.root / ".git" / "Hidden.qml").write_text("Item {}")
        result = self.fs("inspection-shell", self.root)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {
            "paths": ["Services/Theme.qml", certified], "sources": {certified: "QtObject {}"},
        })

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

    def test_applied_preview_snapshot_keeps_independent_bytes_until_released(self):
        installed = self.root / "installed"
        (installed / "Parts").mkdir(parents=True)
        entry = installed / "Parts" / "Nonstandard.qml"
        entry.write_bytes(b"old")
        (installed / ".git").touch()
        first = self.root / "applied-1"
        second = self.root / "applied-2"
        copied = self.fs("copy-preview", installed, str(first))
        self.assertEqual(copied.returncode, 0, copied.stderr)
        entry.write_bytes(b"new")
        self.assertNotEqual(self.fs("copy-preview", installed, str(first)).returncode, 0)
        self.assertEqual(self.fs("copy-preview", installed, str(second)).returncode, 0)
        self.assertFalse((first / ".git").exists())
        self.assertEqual((first / "Parts" / entry.name).read_bytes(), b"old")
        self.assertEqual((second / "Parts" / entry.name).read_bytes(), b"new")
        self.assertEqual(self.fs("remove-preview", first).returncode, 0)
        self.assertFalse(first.exists())
        self.assertTrue(second.is_dir())
        self.assertEqual(entry.read_bytes(), b"new")

    def test_applied_preview_rejects_links_and_cleans_only_its_staging_directory(self):
        installed = self.root / "installed"
        installed.mkdir()
        outside = self.root / "outside.qml"
        outside.write_bytes(b"unchanged")
        (installed / "Entry.qml").symlink_to(outside)
        destination = self.root / "applied-1"
        result = self.fs("copy-preview", installed, str(destination))
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(destination.exists())
        self.assertTrue((installed / "Entry.qml").is_symlink())
        self.assertEqual(outside.read_bytes(), b"unchanged")


if __name__ == "__main__":
    unittest.main(verbosity=2)

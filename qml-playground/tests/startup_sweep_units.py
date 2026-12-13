"""The startup sweep removes only the Playground's disposable roots."""

from pathlib import Path
import subprocess
import tempfile
import unittest

from filesystem_units import filesystem


class StartupSweepTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.data = self.root / "data"

    def mkdir(self, relative):
        path = self.root / relative
        path.mkdir(parents=True)
        return path

    def test_missing_data(self):
        self.assertEqual(filesystem.sweep_staged_roots(self.data, ""), (0, []))
        self.assertFalse(self.data.exists())

    def test_only_applied_copies_and_file_revisions_are_removed(self):
        applied = self.mkdir("data/preview/clock-123abc/applied-1")
        outside = self.mkdir("outside/applied-2")
        (outside / "Gauge.qml").write_text("outside")
        (applied / "link").symlink_to(outside, target_is_directory=True)
        (applied.parent / "applied-2").symlink_to(outside, target_is_directory=True)
        (applied.parent.parent / "weather-123abc").symlink_to(outside.parent, target_is_directory=True)
        unrelated = self.mkdir("data/preview/clock-123abc/3-0123456789ab")
        odd = self.mkdir("data/preview/clock-123abc/applied-not-a-sequence")
        revision = self.mkdir("data/files/file:" + "a" * 32 + "/rev/1")
        file_slot = revision.parent.parent
        (file_slot / "history").mkdir()
        (file_slot / "draft").write_text("draft")
        (file_slot / "sequence").write_text("1")
        (revision.parent / "2").symlink_to(outside, target_is_directory=True)
        (file_slot.parent / ("file:" + "b" * 32)).symlink_to(outside, target_is_directory=True)
        durable = self.mkdir("data/rev/clock-123abc/1-0123456789ab")

        self.assertEqual(filesystem.sweep_staged_roots(self.data, ""), (2, []))
        self.assertEqual(filesystem.sweep_staged_roots(self.data, ""), (0, []))
        self.assertFalse(applied.exists())
        self.assertFalse(revision.exists())
        for path in (durable, unrelated, odd, file_slot / "history"):
            self.assertTrue(path.is_dir(), path)
        for path in (applied.parent / "applied-2", revision.parent / "2"):
            self.assertTrue(path.is_symlink(), path)
        self.assertEqual((outside / "Gauge.qml").read_text(), "outside")
        self.assertEqual((file_slot / "draft").read_text(), "draft")
        self.assertEqual((file_slot / "sequence").read_text(), "1")

    def test_only_exact_detached_preview_registrations_are_returned(self):
        self.mkdir("data")
        repo = self.data / "repo.git"

        def git(*argv):
            return subprocess.run(["git", "--git-dir=" + str(repo), "-c", "user.name=Playground",
                                   "-c", "user.email=playground@localhost", *argv], input="",
                                  check=True, capture_output=True, text=True).stdout

        git("init", "--bare", "--quiet", "--template=")
        tree = git("mktree").strip()
        head = git("commit-tree", tree, "-m", "Fixture").strip()
        previews = self.data / "preview" / "clock-123abc"
        partial, missing, broken, linked, branch, durable, outside = (
            folder / f"{i}-{head[:12]}" for i, folder in enumerate(
                [previews] * 5 + [self.data / "rev" / previews.name, self.root / "outside"], 1))
        for path in (partial, missing, broken, linked, durable, outside):
            git("worktree", "add", "--detach", str(path), head)
        git("worktree", "add", "-b", "retained", str(branch), head)
        (missing / ".git").unlink()
        missing.rmdir()
        (broken / ".git").unlink()
        (linked / ".git").unlink()
        (linked / ".git").symlink_to(partial / ".git")

        inventory = git("worktree", "list", "--porcelain", "-z")
        removed, worktrees = filesystem.sweep_staged_roots(self.data, inventory)
        self.assertEqual(removed, 0)
        self.assertCountEqual(worktrees, map(str, (partial, missing, broken)))
        for path in (partial, broken, linked, branch, durable, outside):
            self.assertTrue(path.is_dir(), path)
        self.assertEqual(git("worktree", "list", "--porcelain", "-z"), inventory)

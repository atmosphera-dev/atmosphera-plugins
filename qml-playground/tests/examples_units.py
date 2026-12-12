import unittest
import json
import shutil
import sys
from contextlib import redirect_stderr
from io import StringIO
from itertools import combinations
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

import editor
from examples import native_panel_instance, stable_download_point, warning_source
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))


class ClockCliTests(unittest.TestCase):
    flags = ("--clock-geometry", "--clock-highlight", "--undo-redo", "--compositor-reopen")
    argv = ("editor.py", "--shell", "shell", "--catalog", "catalog", "--output", "profile",
            "--guest-uuid", "guest", "--case", "examples", "--example", "clock", "--expect", "green")

    class WorkspaceCheckReached(Exception):
        pass

    def test_clock_checks_cannot_share_a_profile(self):
        for flags in combinations(self.flags, 2):
            with self.subTest(flags=flags), patch.object(sys, "argv", [*self.argv, *flags]), \
                    patch.object(editor.Path, "cwd", side_effect=self.WorkspaceCheckReached), \
                    redirect_stderr(StringIO()) as stderr:
                with self.assertRaises(SystemExit) as raised:
                    editor.main()
                self.assertEqual(raised.exception.code, 2)
                self.assertEqual(stderr.getvalue().splitlines()[-1],
                                 "editor.py: error: These Clock checks change the draft and need a clean profile each; "
                                 "run them as separate invocations: " + " ".join(flags))

    def test_each_clock_check_is_accepted_alone(self):
        for flag in self.flags:
            with self.subTest(flag=flag), patch.object(sys, "argv", [*self.argv, flag]), \
                    patch.object(editor.Path, "cwd", side_effect=self.WorkspaceCheckReached):
                with self.assertRaises(self.WorkspaceCheckReached):
                    editor.main()


class WarningSourceTests(unittest.TestCase):
    def test_balanced_syntax_error_passes_admission_for_every_weather_entry(self):
        from preview_admission import inspect_preview_tree
        source = Path(__file__).resolve().parents[2] / "playground-example-weather"
        with TemporaryDirectory() as folder:
            root = Path(folder) / "weather"
            shutil.copytree(source, root)
            original = (root / "Forecast.js").read_text()
            offset, insertion, broken = warning_source(original)
            self.assertEqual(original[:offset] + insertion + original[offset:], broken)
            self.assertEqual(broken.splitlines()[5], "const fixture = ;")
            (root / "Forecast.js").write_text(broken)
            entries = json.loads((root / "manifest.json").read_text())["entryPoints"]
            for role in ("panel", "barWidget"):
                with self.subTest(role=role):
                    result = inspect_preview_tree(root, entries[role],
                        [file for name, file in entries.items() if name not in ("panel", "barWidget")], "warning")
                    self.assertTrue(result["admitted"], result)


class NativeDownloadTests(unittest.TestCase):
    def test_moving_disappearing_and_settled_target(self):
        early = {"x": 997.5, "y": 373.5}
        final = {"x": 1431.5, "y": 373.5}
        rows = iter([early, early, final, final, None, final, final, final])
        times = iter([0, .2, .4, .6, .7, .8, 1, 1.2])

        def until(settled, _message):
            for _ in range(7):
                self.assertIsNone(settled())
            return settled()

        self.assertEqual(stable_download_point(lambda: next(rows), until, "clock", lambda: next(times)), (1432, 374))


class PanelInstanceTests(unittest.TestCase):
    def test_requests_the_named_placement_and_requires_an_id(self):
        call = Mock(return_value="opaque")
        self.assertEqual(native_panel_instance(call, "fixture:clock", "bar"), "opaque")
        call.assert_called_once_with("m9Examples", "nativeInstance", "fixture:clock", "bar")
        call.return_value = ""
        with self.assertRaisesRegex(AssertionError, "no unplaced panel instance for fixture:weather"):
            native_panel_instance(call, "fixture:weather", "unplaced")


if __name__ == "__main__":
    unittest.main()

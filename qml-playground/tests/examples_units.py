import unittest
import json
import shutil
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from examples import stable_download_point, warning_source
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))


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


if __name__ == "__main__":
    unittest.main()

import json
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "qml-playground" / "tests"))
from weather_changelog import BAR_EDGES, WeatherChangelog, rendered_bar_previews, settled_islands


class SampleWeatherClick(unittest.TestCase):
    def test_moved_target_must_receive_hover_before_press_and_close_is_observed(self):
        old = {"point": [1723, 16], "hovered": False}
        new = {"point": [1785, 16], "hovered": True}
        replies = iter((old, new, new, ["Sample forecast", "18\u00b0"], new, new, []))
        from integration import require

        with patch("weather_changelog.read", side_effect=lambda *_: next(replies)), \
                patch("weather_changelog.require", require), \
                patch("weather_changelog.until", side_effect=lambda check, _: next(filter(None, (check() for _ in range(4))))), \
                patch("weather_changelog.fixture_input") as drive, patch("weather_changelog.put_json") as save:
            WeatherChangelog("cold", False).sample_weather(Path("fixture"), object(), "source:weather")
        self.assertEqual([invocation.args for invocation in drive.call_args_list], [
            ("move", 1723, 16), ("move", 1785, 16), ("button", "down"), ("button", "up"),
            ("move", 1785, 16), ("button", "down"), ("button", "up"),
        ])
        self.assertEqual(save.call_args.args[1]["texts"], ["Sample forecast", "18\u00b0"])


class NativePanelInstances(unittest.TestCase):
    def test_forecast_uses_mounted_desktop_id_and_changelog_gets_unplaced_id(self):
        suite = WeatherChangelog("cold", False)
        forecast, changelog = "source:forecast", "source:changelog"
        suite.installed_keys = ("source:weather", forecast, changelog)
        rows = [{"id": "Weather", "box": [1, 2, 3, 4], "texts": ["23"]},
                {"id": "plugin:" + forecast, "box": [5, 2, 3, 4], "texts": ["23"],
                 "placement": {"screenName": "Virtual-1", "index": 1}}]
        events, opened = [], set()

        def call(target, method, *args):
            if method in {"nativeDesktopInstance", "nativeInstance", "nativePanel"}:
                events.append((method, *args))
            if method == "nativeDesktopInstance":
                return "placed-forecast"
            if method == "nativeInstance":
                return "unplaced-changelog"
            if method == "nativePanel":
                key, action, _ = args
                (opened.add if action == "open" else opened.remove)(key)
                return "true"
            if method == "weatherWidgets":
                return json.dumps(rows)
            if method == "presentation":
                return '{"texts":["23"]}' if args[0] in opened else "null"
            return {"captureNative": "true", "captureStatus": "saved", "dismissPoint": "[1, 2]"}[method]

        with patch("weather_changelog.until", side_effect=lambda check, _: check()), \
                patch("weather_changelog.put_json"), \
                patch("weather_changelog.fixture_input",
                      side_effect=lambda *args: opened.remove(changelog) if args == ("button", "up") else None):
            suite.native(Path("fixture"), call)
        self.assertEqual(events, [
            ("nativeDesktopInstance", forecast, "Virtual-1", "1"),
            ("nativePanel", forecast, "open", "placed-forecast"),
            ("nativePanel", forecast, "close", "placed-forecast"),
            ("nativeInstance", changelog, "unplaced"),
            ("nativePanel", changelog, "open", "unplaced-changelog"),
        ])


class SettledPreviews(unittest.TestCase):
    def test_current_terminal_attempt_is_required_not_old_serving_content(self):
        expected = {("forecast", "panel", ""): "loaded", ("changelog", "panel", ""): "static-refusal"}
        generations = {"forecast": 2, "changelog": 1}
        panel = {"key": "forecast", "role": "panel", "edge": "", "texts": ["23°C"],
                 "attempt": {"generation": 2, "status": "loaded", "serving": "draft-2"}}
        denial = {"key": "changelog", "role": "panel", "edge": "",
                  "attempt": {"generation": 1, "status": "static-refusal"}}
        self.assertTrue(settled_islands({"islands": [panel, denial]}, expected, generations))
        self.assertIsNone(settled_islands({"islands": [panel]}, expected, generations))
        for change in ({"status": "loading"}, {"generation": 1}, {"serving": None}):
            with self.subTest(change=change):
                stale = {**panel, "attempt": {**panel["attempt"], **change}}
                self.assertIsNone(settled_islands({"islands": [stale, denial]}, expected, generations))
        obsolete = {**denial, "attempt": {**denial["attempt"], "serving": "applied-1"}}
        self.assertIsNone(settled_islands({"islands": [panel, obsolete]}, expected, generations))

    def test_bar_witness_requires_visible_title_or_icon_and_axis_correct_space(self):
        title = "Fixture Alpha"
        active = {}
        spacer = {}
        for edge in BAR_EDGES:
            vertical = edge in ("left", "right")
            row = {"visible": True, "opacity": 1, "vertical": vertical}
            active[edge] = {**row, "size": [32, 32], "title": title, "icon": "foot",
                            "texts": [] if vertical else [title], "names": ["foot"] if vertical else []}
            spacer[edge] = {**row, "size": [32, 20] if vertical else [20, 32]}
        self.assertTrue(rendered_bar_previews(active, title))
        self.assertTrue(rendered_bar_previews(spacer))
        self.assertFalse(rendered_bar_previews(active, "Fixture Beta"))
        self.assertFalse(rendered_bar_previews({**active, "left": {**active["left"], "names": []}}, title))
        self.assertFalse(rendered_bar_previews({**active, "top": {**active["top"], "opacity": 0}}, title))
        self.assertFalse(rendered_bar_previews({**spacer, "left": {**spacer["left"], "size": [20, 32]}}))

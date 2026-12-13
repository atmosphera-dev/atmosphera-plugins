import contextlib
import io
import json
import sys
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "qml-playground" / "tests"))
from weather_changelog import BAR_EDGES, WeatherChangelog, place_bar, rendered_bar_previews, settled_islands
import editor
import verify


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
    def test_closing_and_missing_receipt_do_not_prove_unmount(self):
        call = Mock(side_effect=("true", None, "false"))

        def wait(check, _):
            self.assertFalse(check())
            self.assertFalse(check())
            self.assertTrue(check())

        with patch("weather_changelog.until", side_effect=wait):
            WeatherChangelog("native", False).wait_for_panel_unmount(call, "source:forecast", "Forecast")
        self.assertEqual(call.call_args.args, ("cohortWeatherChangelog", "panelMounted", "source:forecast"))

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
            if method == "panelMounted":
                return "true" if args[0] in opened else "false"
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
    def test_missing_bar_sample_can_be_polled(self):
        self.assertFalse(rendered_bar_previews(None, "Fixture Alpha"))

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


class SettingsCapture(unittest.TestCase):
    def test_each_placement_captures_separate_before_and_after_files(self):
        captures = Mock()
        call = Mock()
        call.side_effect = lambda _, method, *args: "[1, 2]" if method == "barControl" else "false"
        previous = ()
        with patch("weather_changelog.until", side_effect=lambda check, _: check()), \
                patch("weather_changelog.fixture_input"), patch("weather_changelog.put_json"):
            for query in ("weather", "active", "spacer"):
                key = "source:" + query
                placement = (*previous, "plugin:" + key)
                payload = json.dumps({"widgets": {"right": [{"id": widget} for widget in placement]}})
                with patch.object(Path, "read_text", return_value=payload):
                    place_bar(Path("fixture"), key, query, call, lambda: 7, captures, previous)
                previous = placement
        self.assertEqual([entry.args for entry in captures.call_args_list], [
            (f"settings-bar-{stage}-{query}", 7, "Atmosphera")
            for query in ("weather", "active", "spacer") for stage in ("widgets", "placement")
        ])

    def test_already_fullscreen_does_not_toggle(self):
        action = Mock()
        self.assertEqual(editor.ensure_settings_fullscreen(7, action, lambda *_: "true"), 7)
        action.assert_not_called()

    def test_waits_for_resize_after_one_toggle(self):
        events = []
        samples = iter(("false", "false", "true"))

        def read(*_):
            events.append("read")
            return next(samples)

        def wait(check, _):
            self.assertFalse(check())
            self.assertTrue(check())

        with patch("editor.until", side_effect=wait):
            self.assertEqual(editor.ensure_settings_fullscreen(7, lambda *args: events.append(args), read), 7)
        self.assertEqual(events, ["read", ("fullscreen-window", 7), "read", "read"])


class ApplyMode(unittest.TestCase):
    def test_apply_requires_playground(self):
        flags = ["--shell", "shell", "--catalog", "catalog", "--output", "out", "--guest-uuid", "guest",
                 "--cohort", "weather-changelog", "--check-apply", "--mode"]
        for mode in ("cold", "native"):
            with self.subTest(mode=mode), contextlib.redirect_stderr(io.StringIO()) as stderr:
                with self.assertRaises(SystemExit) as raised:
                    verify.parse_args([*flags, mode])
                self.assertEqual(raised.exception.code, 2)
                self.assertIn("--check-apply requires --mode playground", stderr.getvalue())
        _, args = verify.parse_args([*flags, "playground"])
        self.assertTrue(args.check_apply)

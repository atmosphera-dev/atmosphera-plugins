import unittest
from pathlib import Path
from unittest.mock import patch

from verify import BAR_EDGES, WeatherChangelog, rendered_bar_previews, settled_islands


class SampleWeatherClick(unittest.TestCase):
    def test_moved_target_must_receive_hover_before_press_and_close_is_observed(self):
        old = {"point": [1723, 16], "hovered": False}
        new = {"point": [1785, 16], "hovered": True}
        replies = iter((old, new, new, ["Sample forecast", "18\u00b0"], new, new, []))
        from integration import require

        with patch("verify.read", side_effect=lambda *_: next(replies)), \
                patch("verify.require", require, create=True), \
                patch("verify.until", side_effect=lambda check, _: next(filter(None, (check() for _ in range(4)))),
                      create=True), \
                patch("verify.fixture_input", create=True) as drive, patch("verify.put_json", create=True) as save:
            WeatherChangelog("cold", False).sample_weather(Path("fixture"), object(), "source:weather")
        self.assertEqual([invocation.args for invocation in drive.call_args_list], [
            ("move", 1723, 16), ("move", 1785, 16), ("button", "down"), ("button", "up"),
            ("move", 1785, 16), ("button", "down"), ("button", "up"),
        ])
        self.assertEqual(save.call_args.args[1]["texts"], ["Sample forecast", "18\u00b0"])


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

import json
import unittest
from pathlib import Path

from cohort6 import settled_mount
from fixture_ipc import click_current


class Cohort6Input(unittest.TestCase):
    def test_click_rejects_shifted_target_and_waits_for_effect_at_fresh_center(self):
        events = []
        row = {"center": [10, 20]}

        def call(target, method, role, name, *point):
            if method == "clickPoint":
                return json.dumps(row["center"])
            return name if list(map(int, point)) == row["center"] else "Launcher"

        def send(*args):
            events.append(args)
            if args == ("move", 10, 20):
                row["center"] = [30, 40]

        def until(check, message):
            self.assertFalse(check())
            events.append(("settled",))
            self.assertTrue(check(), message)
            return True

        def click():
            return click_current(call, "cohort6", "bar", "Settings", send, until, self.assertTrue,
                                 lambda: ("settled",) in events, "Settings did not open")

        with self.assertRaisesRegex(AssertionError, "expected Settings .* found Launcher"):
            click()
        self.assertEqual(events, [("move", 10, 20)])
        self.assertTrue(click())
        self.assertEqual(events[1:], [("move", 30, 40), ("button", "down"), ("button", "up"), ("settled",)])

    def test_only_ready_placed_plugin_bar_satisfies_wait(self):
        placeholder = {"point": [10, 20], "settingsReady": False}
        pending = {"point": [10, 20], "settingsReady": False, "placed": True}
        ready = dict(pending, settingsReady=True)
        self.assertEqual([settled_mount(row, True) for row in (placeholder, pending, ready)], [None, None, ready])
        self.assertIs(settled_mount(placeholder, False), placeholder)

    def test_panels_open_by_input_not_an_implicit_native_panel_instance(self):
        self.assertNotIn("nativePanel", Path(__file__).with_name("cohort6.py").read_text())

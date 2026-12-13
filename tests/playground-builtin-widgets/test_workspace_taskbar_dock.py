import json
import unittest
from pathlib import Path
from unittest.mock import patch

import workspace_taskbar_dock as dock


class WorkspaceTaskbarDockInput(unittest.TestCase):
    def test_click_rejects_old_center_and_waits_for_apply_at_fresh_center(self):
        point = [10, 20]
        events = []

        def call(target, method, role, name, *actual):
            self.assertEqual((target, role, name), ("cohortWidgets", "settings", "cohort-apply"))
            self.assertEqual(method, "clickState")
            aimed = ("move", *point) in events
            return json.dumps({"point": point, "geometry": point, "hit": name,
                               "motion": {"sequence": 1, "point": point} if aimed else None})

        def send(*event):
            events.append(event)
            if event == ("move", 10, 20):
                point[:] = [30, 40]

        def until(effect, what):
            if what.startswith("fresh motion"):
                self.assertIsNone(effect())
                self.assertIsNone(effect())
                return effect()
            self.assertFalse(effect())
            self.assertEqual(events[-1], ("button", "up"))
            events.append(("applied",))
            self.assertTrue(effect(), what)
            return True

        def click():
            return dock.click_widget(call, "settings", "cohort-apply", lambda: ("applied",) in events,
                                     "settings not applied")

        with patch.multiple(dock, fixture_input=send, until=until, require=self.assertTrue, create=True):
            self.assertTrue(click())
        self.assertEqual(events, [("move", 10, 20), ("move", 30, 40),
                                  ("button", "down"), ("button", "up"), ("applied",)])

    def test_bar_does_not_use_placeholder_or_unready_placement(self):
        core = {"point": [1, 2]}
        waiting = {"point": [3, 4], "pluginSettings": {"ready": False}}
        ready = {**waiting, "pluginSettings": {"ready": True}}
        ids = ("Workspace", "plugin:test:workspace")
        self.assertFalse(dock.placements_ready(ids, (core, None)))
        self.assertFalse(dock.placements_ready(ids, (core, waiting)))
        self.assertTrue(dock.placements_ready(ids, (core, ready)))

    def test_no_implicit_native_panel_invocation(self):
        for file in ("workspace_taskbar_dock.py", "dock_toplevels.py", "workspace-taskbar-dock-probe.inc",
                     "dock-toplevel-probe.inc"):
            self.assertNotIn("nativePanel", Path(__file__).with_name(file).read_text())

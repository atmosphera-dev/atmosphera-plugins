import json
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from cohort6 import PANEL_KEYBOARD_PROBE, close_with_escape, settled_mount
from fixture_ipc import click_current


class Cohort6Input(unittest.TestCase):
    def test_click_rejects_shifted_target_and_waits_for_effect_at_fresh_center(self):
        events = []
        row = {"center": [10, 20]}
        address = "Virtual-1:top:left:3"

        def call(target, method, role, name, *point):
            self.assertEqual(method, "clickState")
            self.assertEqual((name, *point), (address, "Settings"))
            center = row["center"]
            return json.dumps({"point": center, "geometry": center, "hit": name,
                               "motion": {"sequence": 1, "point": center} if ("move", *center) in events else None})

        def send(*args):
            events.append(args)
            if args == ("move", 10, 20):
                row["center"] = [30, 40]

        def until(check, message):
            if message.startswith("fresh motion"):
                self.assertIsNone(check())
                self.assertIsNone(check())
                return check()
            self.assertFalse(check())
            events.append(("settled",))
            self.assertTrue(check(), message)
            return True

        def click():
            return click_current(call, "cohort6", "bar", "Settings", send, until, self.assertTrue,
                                 lambda: ("settled",) in events, "Settings did not open", placement=address)

        self.assertTrue(click())
        self.assertEqual(events, [("move", 10, 20), ("move", 30, 40),
                                  ("button", "down"), ("button", "up"), ("settled",)])

    def test_only_ready_placed_plugin_bar_satisfies_wait(self):
        placeholder = {"point": [10, 20], "settingsReady": False}
        pending = {"point": [10, 20], "settingsReady": False, "placed": True}
        ready = dict(pending, settingsReady=True)
        self.assertEqual([settled_mount(row, True) for row in (placeholder, pending, ready)], [None, None, ready])
        self.assertIs(settled_mount(placeholder, False), placeholder)

    def test_panels_open_by_input_not_an_implicit_native_panel_instance(self):
        self.assertNotIn("nativePanel", Path(__file__).with_name("cohort6.py").read_text())

    def test_escape_waits_for_focus_receipt_before_sending(self):
        for slug, key in (("control-center", "site:copy"), ("session-menu", ""), ("launcher", "site:launcher")):
            with self.subTest(slug=slug, key=key):
                events = []
                readiness = iter((None, "false", "true"))

                def call(target, name, panel_slug, panel_key):
                    self.assertEqual((target, name, panel_slug, panel_key),
                                     ("cohort6", "panelKeyboardReady", slug, key))
                    reply = next(readiness)
                    events.append(reply)
                    return reply

                def wait(check, what):
                    for _ in range(3):
                        if check():
                            return
                    self.fail(what)

                def opened():
                    events.append("close checked")
                    return False

                close_with_escape(call, slug, key, opened, lambda *args: events.append(args), wait, "still open")
                before_press = [None, "false", "true"] if slug != "launcher" else []
                self.assertEqual(events, before_press + [("key", "esc"), "close checked"])

    def test_panel_keyboard_receipt_needs_the_expected_panel_and_active_host(self):
        probe = PANEL_KEYBOARD_PROBE.replace("PanelService", "panels").replace("Quickshell.screens[0]", "null")
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_cohort6_keyboard.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + '''
  id: fixture
  QtObject {
    id: panels
    property Item openedPanel: null
    function getPanel(name, screen, fallback) {
      return name === "controlCenterPanel" ? corePanel : null;
    }
  }
  Component {
    id: detached
    Item { property bool keyboardActive: true; property string currentPluginId: "site:copy" }
  }
  Window {
    id: host
    width: 100; height: 100; visible: true
    Item { id: corePanel; property bool keyboardActive: true }
    Item { id: copyPanel; property bool keyboardActive: false; property string currentPluginId: "site:copy" }
  }
  TestCase {
    name: "Cohort6KeyboardReceipt"
    function test_expected_keyboard_owner() {
      const coldPanel = detached.createObject(null);
      panels.openedPanel = coldPanel;
      verify(!fixture.panelKeyboardReady("control-center", "site:copy"));
      host.requestActivate();
      tryCompare(host, "active", true);
      panels.openedPanel = copyPanel;
      verify(!fixture.panelKeyboardReady("control-center", "site:copy"));
      copyPanel.keyboardActive = true;
      verify(!fixture.panelKeyboardReady("control-center", "site:other"));
      verify(!fixture.panelKeyboardReady("control-center", ""));
      verify(fixture.panelKeyboardReady("control-center", "site:copy"));
      panels.openedPanel = corePanel;
      verify(fixture.panelKeyboardReady("control-center", ""));
      verify(!fixture.panelKeyboardReady("control-center", "site:copy"));
      coldPanel.destroy();
    }
  }
}
''')
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

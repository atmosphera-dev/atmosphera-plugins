import json
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

from connections import IPC, Connections, airplane_available, placement, vpn_rows_match
from fixture_ipc import read

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "qml-playground" / "tests"))


class ConnectionReceipts(unittest.TestCase):
    def test_shifted_shortcut_rejects_stale_point_and_clicks_fresh_point(self):
        probe = Path(__file__).with_name("connections-probe.inc").read_text()
        probe = (probe.replace('target: "builtinConnections"', 'id: connectionIpc\n    target: "builtinConnections"')
                 .replace('return PanelService.getPanel(name, Quickshell.screens[0], false);', 'return controlCenter;'))
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_connections_click_target.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + """
  component IpcHandler: QtObject { property string target }
  Item {
    id: shortcuts
    width: 240; height: 60
    Item {
      x: 90; width: 30; height: 30; enabled: false
      property string widgetId: "AirplaneMode"
      property bool widgetScreen: true
      property string entryPoint: "controlCenterWidget"
      property Item item: this
    }
    Item {
      id: bell
      x: 130; width: 30; height: 30
      property string widgetId: "Notifications"
      property bool widgetScreen: true
      property string entryPoint: "controlCenterWidget"
      property Item item: this
    }
  }
  QtObject {
    id: controlCenter
    property bool keyboardActive: true
    property bool isPanelOpen: true
    property var panelFeedback: ({view: shortcuts})
  }
  QtObject {
    id: motionProbe
    property Item receiver: null
    function state(items, name, observed, layerShell) {
      receiver = observed;
      return JSON.stringify({items: items.map(([id]) => id), name, layerShell});
    }
  }
  QtObject {
    id: examplesFixture
    function find(item, predicate) {
      if (!item) return null;
      if (predicate(item)) return item;
      for (const child of item.children) {
        const match = find(child, predicate);
        if (match) return match;
      }
      return null;
    }
    function visibleItems(item, predicate) { return item.children.filter(predicate); }
  }
  TestCase {
    name: "ConnectionsClickTarget"
    when: windowShown
    function test_disabledShortcutUsesWindowContentReceiver() {
      const state = JSON.parse(connectionIpc.clickState("shortcut", "AirplaneMode", "background"));
      compare(motionProbe.receiver, shortcuts.Window.window.contentItem);
      compare(state.name, "AirplaneMode");
      verify(state.items.includes("AirplaneMode"));
      verify(state.layerShell);
    }
    function test_shift() {
      const stale = JSON.parse(connectionIpc.clickPoint("shortcut", "Notifications"));
      shortcuts.children[0].x = bell.x;
      bell.x = 170;
      compare(connectionIpc.clickTarget("shortcut", "Notifications", ...stale), "AirplaneMode");
      const fresh = JSON.parse(connectionIpc.clickPoint("shortcut", "Notifications"));
      verify(fresh[0] !== stale[0]);
      compare(connectionIpc.clickTarget("shortcut", "Notifications", ...fresh), "Notifications");
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_click_checks_identity_after_motion_and_before_press(self):
        target = "Notifications"

        def require(condition, message):
            if not condition:
                raise AssertionError(message)

        def until(check, message):
            if message.startswith("fresh motion"):
                self.assertIsNone(check())
            return check()

        driver = Mock(require=require, until=until)
        fixture = Connections("native", False, driver=driver)
        events = []
        driver.fixture_input.side_effect = lambda *args: events.append(args)

        def call(endpoint, method, *args):
            self.assertEqual(endpoint, IPC)
            self.assertEqual((method, args), ("clickState", ("shortcut", target, "")))
            point = [150 if shifted else 100, 70]
            aimed = ("move", *point) in events
            return json.dumps({"point": point, "geometry": point,
                               "hit": "AirplaneMode" if aimed and not shifted else target,
                               "motion": {"sequence": 1, "point": point} if aimed else None})

        shifted = False
        with self.assertRaisesRegex(AssertionError, "Notifications.*AirplaneMode"):
            fixture.click_control(call, "shortcut", target, lambda: True, "missing effect", button="right-button")
        shifted = True
        fixture.click_control(call, "shortcut", target, lambda: True, "missing effect", button="right-button")
        self.assertEqual(events, [
            ("move", 100, 70), ("move", 150, 70),
            ("right-button", "down"), ("right-button", "up"),
        ])

    def test_geometry_reports_boolean_readiness_for_bar_replacement(self):
        probe = Path(__file__).with_name("connections-probe.inc").read_text()
        probe = (probe.replace('target: "builtinConnections"', 'id: connectionIpc\n    target: "builtinConnections"')
                 .replace("Quickshell.screens", "fixtureBar.screens")
                 .replace("BarService.", "fixtureBar."))
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_connections_bar_readiness.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + """
  component IpcHandler: QtObject { property string target }
  Item { id: placeholder }
  Item { id: placed; property var pluginApi: placedApi }
  QtObject { id: placedApi; property bool settingsReady: false }
  QtObject {
    id: fixtureBar
    property var screens: [{name: "Virtual-1"}]
    property Item widget: placeholder
  }
  QtObject {
    id: examplesFixture
    function configuredBarItem(id, section) {
      return id === "plugin:fixture:network" && section === "right" ? fixtureBar.widget : null;
    }
    function find(item, predicate) { return null; }
    function values(item, key) { return []; }
  }
  TestCase {
    name: "ConnectionsBarReadiness"
    function ready() { return JSON.parse(connectionIpc.geometry("bar", "plugin:fixture:network")).settingsReady; }
    function test_replacement() {
      compare(ready(), false);
      fixtureBar.widget = placed;
      compare(ready(), false);
      placedApi.settingsReady = true;
      compare(ready(), true);
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_mount_wait_only_accepts_ready_copied_bars(self):
        pairs = {"network": ["Network", "plugin:network"], "vpn": ["VPN", "plugin:vpn"]}
        core = {"visible": True}
        placeholder = {"visible": True, "settingsReady": False}
        pending = {"visible": False, "settingsReady": False}
        ready = {"visible": False, "settingsReady": True}
        for current in (core, placeholder, pending, ready):
            def call(target, method, role, identifier):
                self.assertEqual((target, method, role), (IPC, "geometry", "bar"))
                return json.dumps({"plugin:network": current, "plugin:vpn": ready}.get(identifier, core))

            expected = {"network": [core, ready], "vpn": [core, ready]} if current is ready else None
            self.assertEqual(Connections.mounted_bars(call, pairs), expected)

    def test_native_width_opens_and_closes_its_fresh_unplaced_instance(self):
        key = "fixture:playground-example-network"
        ids = iter(("before", "pending", "after"))
        events = []
        opened = False

        def require(condition, message):
            self.assertTrue(condition, message)

        def call(target, method, *args):
            nonlocal opened
            if target == "m9Examples":
                events.append((method, *args))
            if method == "nativeInstance":
                return next(ids)
            if method == "nativePanel":
                opened = args[1] == "open"
                return "true"
            self.assertEqual((target, method, args), (IPC, "geometry", ("panel", key)))
            return '{"preferredWidth":440}' if opened else "null"

        driver = Mock(require=require, until=lambda check, _: check())
        fixture = Connections("playground", True, driver=driver)
        for _ in range(3):
            self.assertEqual(fixture.native_width(call, key), 440)
        self.assertEqual(events, [entry for instance in ("before", "pending", "after") for entry in (
            ("nativeInstance", key, "unplaced"),
            ("nativePanel", key, "open", instance),
            ("nativePanel", key, "close", instance),
        )])

    def test_ipc_reads_json_and_normalizes_empty_response(self):
        call = Mock(side_effect=['{"ready": true}', ""])
        self.assertEqual(read(call, IPC, "geometry", "bar"), {"ready": True})
        call.assert_called_once_with(IPC, "geometry", "bar")
        self.assertIsNone(read(call, IPC, "geometry", "panel"))

    def test_placement_uses_instance_settings_only_for_plugins(self):
        fields = {"showCounter": True}
        self.assertEqual(placement("NotificationHistory", plugin=False, fields=fields),
                         {"id": "NotificationHistory", **fields})
        self.assertEqual(placement("plugin:key", plugin=True, fields=fields),
                         {"id": "plugin:key", "instanceSettings": fields})

    def test_notification_ids_are_role_specific(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "config/settings").mkdir(parents=True)
            (root / "VERSION").write_text("0.14.0\n")
            panel = root / "Modules/MainScreen/SmartPanel.qml"
            panel.parent.mkdir(parents=True)
            handler = "          mouse.accepted = true; // Accept and ignore - prevents propagation to background\n"
            panel.write_text("  id: root\n" + handler)
            def put_json(path, value):
                path.write_text(json.dumps(value))

            driver = Mock(spec=["put_json"])
            driver.put_json.side_effect = put_json
            Connections("cold", False, driver=driver).prepare(root, root, "fixture:owner")
            bar = json.loads((root / "config/settings/bar.json").read_text())
            center = json.loads((root / "config/settings/controlCenter.json").read_text())
            bar_ids = {row["id"] for row in bar["widgets"]["left"]}
            shortcut_ids = {row["id"] for row in center["shortcuts"]["left"]}
            self.assertIn("NotificationHistory", bar_ids)
            self.assertIn("Notifications", shortcut_ids)
            self.assertNotIn("NotificationHistory", shortcut_ids)
            self.assertNotIn("Notifications", bar_ids)
            self.assertIn(handler + '          if (root.objectName.startsWith("controlCenterPanel")) {', panel.read_text())

    def test_vpn_menu_matches_real_rows_and_empty_state(self):
        settings = {"action": "widget-settings"}
        connect = {"pluginId": "connect:second", "enabled": True}
        disconnect = {"pluginId": "disconnect:first", "enabled": True}
        menu = {"active": ["first"], "inactive": ["second"], "rows": [disconnect, connect, settings]}
        self.assertTrue(vpn_rows_match(menu))
        self.assertFalse(vpn_rows_match({**menu, "rows": [disconnect, disconnect, settings]}))
        self.assertFalse(vpn_rows_match({**menu, "rows": [disconnect, {**connect, "enabled": False}, settings]}))
        self.assertTrue(vpn_rows_match({"active": [], "inactive": [], "rows": [settings]}))
        self.assertFalse(vpn_rows_match({"active": [], "inactive": [], "rows": []}))

    def test_airplane_requires_both_radios_not_their_enabled_state(self):
        for wifi in (False, True):
            for bluetooth in (False, True):
                with self.subTest(wifi=wifi, bluetooth=bluetooth):
                    self.assertEqual(airplane_available({"wifiAvailable": wifi, "wifiEnabled": True,
                                                        "bluetoothAvailable": bluetooth, "bluetoothEnabled": False}),
                                     wifi and bluetooth)

    def test_admission_waits_for_current_final_attempt(self):
        bar = {"barWidget": "BarWidget.qml"}
        rows = [{"key": "key", "role": "barWidget", "edge": edge, "file": bar["barWidget"],
                 "attempt": {"status": "static-refusal", "generation": 3}}
                for edge in ("top", "right", "bottom", "left")]
        ticket = {"generation": 3, "entries": {"barWidget": {"admitted": False}}}

        def receipts(_call, target, method, *args):
            return ticket if (target, method) == (IPC, "admissions") else {"islands": rows}

        with patch("connections.read", side_effect=receipts):
            self.assertEqual(Connections.settled(None, "key", bar), rows)
            rows[-1]["attempt"]["generation"] = 2
            self.assertIsNone(Connections.settled(None, "key", bar))
            rows[-1]["attempt"] = {"status": "waiting"}
            self.assertIsNone(Connections.settled(None, "key", bar))

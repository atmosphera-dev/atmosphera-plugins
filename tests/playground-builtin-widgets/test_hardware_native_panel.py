import json
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "qml-playground" / "tests"))
from hardware import Hardware


class HardwareBarReadiness(unittest.TestCase):
    def test_geometry_reports_boolean_readiness_for_bar_replacement(self):
        probe = Path(__file__).with_name("hardware-probe.inc").read_text()
        probe = (probe.replace('target: "builtinHardware"', 'id: hardwareIpc\n    target: "builtinHardware"')
                 .replace("Quickshell.screens", "fixtureBar.screens")
                 .replace("BarService.", "fixtureBar."))
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_hardware_bar_readiness.qml"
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
      return id === "plugin:fixture:battery" && section === "right" ? fixtureBar.widget : null;
    }
    function values(item, key) { return []; }
  }
  TestCase {
    name: "HardwareBarReadiness"
    function ready() { return JSON.parse(hardwareIpc.geometry("bar", "plugin:fixture:battery")).settingsReady; }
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
        pairs = {"battery": ["Battery", "plugin:battery"], "brightness": ["Brightness", "plugin:brightness"]}
        core = {"visible": True}
        placeholder = {"visible": True, "settingsReady": False}
        pending = {"visible": False, "settingsReady": False}
        ready = {"visible": False, "settingsReady": True}
        for current, expected in ((placeholder, None), (pending, None), (ready, {
            "battery": [core, ready], "brightness": [core, ready],
        })):
            def call(target, method, role, identifier):
                self.assertEqual((target, method, role), ("builtinHardware", "geometry", "bar"))
                return json.dumps({"plugin:battery": current, "plugin:brightness": ready}.get(identifier, core))

            self.assertEqual(Hardware.mounted_bars(call, pairs), expected)


class LockKeysFields(unittest.TestCase):
    def test_settings_load_all_values_from_field_handles(self):
        plugin = Path(__file__).resolve().parents[2] / "playground-example-lock-keys"
        settings = (plugin / "Settings.qml").read_text()
        # Use the actual settings-page state and save method with a field-only
        # editor. Controls and persistence are exercised by the native fixture.
        state = settings.split("\n  required property var pluginApi\n", 1)[1].split("\n  RowLayout {\n", 1)[0]
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_lock_keys_fields.qml"
            spec.write_text("""import QtQuick
import QtTest
Item {
  Item {
    id: page
    readonly property var pluginApi: editor
""" + state + """
  }
  QtObject {
    id: editor
    readonly property var manifest: ({metadata: {defaultSettings: {showCapsLock: true, showNumLock: true,
      showScrollLock: true, capsLockIcon: "letter-c", numLockIcon: "letter-n", scrollLockIcon: "letter-s", hideWhenOff: false}}})
    property var values: ({showCapsLock: false, showNumLock: true, showScrollLock: false,
      capsLockIcon: "", numLockIcon: "letter-a", scrollLockIcon: "letter-z", hideWhenOff: true})
    function field(key) {
      return {value: values[key], set: value => {
        const next = Object.assign({}, editor.values);
        next[key] = value;
        editor.values = next;
      }};
    }
  }
  TestCase {
    name: "LockKeysFields"
    function test_values() {
      compare(page.valueShowCapsLock, false);
      compare(page.valueShowNumLock, true);
      compare(page.valueShowScrollLock, false);
      compare(page.capsIcon, "");
      compare(page.numIcon, "letter-a");
      compare(page.scrollIcon, "letter-z");
      compare(page.valueHideWhenOff, true);
      compare(page.settingValue("notDeclared"), undefined);
      page.saveSettings({showCapsLock: true, numLockIcon: ""});
      compare(editor.values.showCapsLock, true);
      compare(editor.values.numLockIcon, "");
      editor.values = ({showCapsLock: undefined, capsLockIcon: undefined});
      compare(page.valueShowCapsLock, true);
      compare(page.capsIcon, "letter-c");
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)


class BrightnessPanelInstances(unittest.TestCase):
    def test_each_width_observation_opens_and_closes_its_fresh_unplaced_instance(self):
        key = "source:playground-example-brightness"
        ids = iter(("before", "after"))
        events = []
        opened = False

        def call(target, method, *args):
            nonlocal opened
            if target == "m9Examples":
                events.append((method, *args))
            if method == "nativeInstance":
                return next(ids)
            if method == "nativePanel":
                opened = args[1] == "open"
                return "true"
            self.assertEqual(method, "geometry")
            return '{"preferredWidth":440}' if opened else "null"

        with patch("hardware.until", side_effect=lambda check, _: check()):
            self.assertEqual(Hardware.native_width(call, key), 440)
            self.assertEqual(Hardware.native_width(call, key), 440)
        self.assertEqual(events, [
            ("nativeInstance", key, "unplaced"),
            ("nativePanel", key, "open", "before"),
            ("nativePanel", key, "close", "before"),
            ("nativeInstance", key, "unplaced"),
            ("nativePanel", key, "open", "after"),
            ("nativePanel", key, "close", "after"),
        ])

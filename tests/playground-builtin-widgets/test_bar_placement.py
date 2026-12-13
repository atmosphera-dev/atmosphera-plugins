import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from fixture_ipc import load_motion_probe


class BarPlacement(unittest.TestCase):
    def test_hardware_distinguishes_two_batteries_in_either_registry_order(self):
        cohorts = Path(__file__).parent
        examples = cohorts.parents[1] / "qml-playground" / "tests" / "examples-probe.inc"
        probe = examples.read_text() + load_motion_probe(editor=False)
        probe += (cohorts / "hardware-probe.inc").read_text().replace(
            'target: "builtinHardware"', 'id: hardwareIpc\n    target: "builtinHardware"')
        probe = (probe.replace("Quickshell.screens", "fixtureBar.screens")
                 .replace("BarService.", "fixtureBar.").replace("Settings.getBar", "fixtureBar.getBar"))
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_bar_placement.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + """
  width: 320; height: 240
  component IpcHandler: QtObject { property string target }
  component BatterySlot: Item {
    property var surfacePlacement
    property alias battery: battery
    Item { id: battery; width: 40; height: 30 }
  }
  BatterySlot {
    id: leftSlot
    x: 20
    surfacePlacement: ({output: "Virtual-1", edge: "top", section: "left", index: 0})
  }
  BatterySlot {
    id: centerSlot
    x: 160
    surfacePlacement: ({output: "Virtual-1", edge: "top", section: "center", index: 0})
  }
  QtObject {
    id: fixtureBar
    property var screens: [{name: "Virtual-1", x: 0, y: 0, width: 1920, height: 1080}]
    property bool reverse: false
    readonly property var left: ({widgetId: "Battery", screenName: "Virtual-1", section: "left", index: 0, instance: leftSlot.battery})
    readonly property var center: ({widgetId: "Battery", screenName: "Virtual-1", section: "center", index: 0, instance: centerSlot.battery})
    readonly property var widgetInstances: reverse ? ({left, center}) : ({center, left})
    function getAllRegisteredWidgets() { return Object.values(widgetInstances); }
    function getWidgetWithMetadata(id, screen, section) {
      return getAllRegisteredWidgets().find(row => row.widgetId === id && row.screenName === screen && row.section === section);
    }
    function getBarWidgetsForScreen(screen) { return {left: [{id: "Battery"}], center: [{id: "Battery"}], right: []}; }
    function getBarPositionForScreen(screen) { return "top"; }
  }
  TestCase {
    name: "BarPlacement"
    when: windowShown
    function address(section, edge = "top", index = 0, screen = "Virtual-1") {
      return `${screen}:${edge}:${section}:${index}`;
    }
    function state(at, id = "Battery") { return JSON.parse(hardwareIpc.clickState("bar", at, id)); }
    function test_duplicateBattery() {
      for (const reverse of [false, true]) {
        fixtureBar.reverse = reverse;
        for (const slot of [leftSlot, centerSlot]) {
          const at = address(slot.surfacePlacement.section);
          const live = state(at);
          verify(live !== null, "no live target at " + at);
          const p = slot.battery.mapToGlobal(20, 15);
          compare(live.point, [Math.round(p.x), Math.round(p.y)]);
          compare(live.hit, at);
        }
        compare(state("Battery"), null);
        compare(state(address("left", "bottom")), null);
        compare(state(address("left", "top", 1)), null);
        compare(state(address("left", "top", 0, "Virtual-2")), null);
        compare(state(address("left"), "Brightness"), null);
      }
      compare(examplesFixture.barAddress("Battery", ""), "");
      compare(examplesFixture.barAddress("Battery", "center"), address("center"));
      centerSlot.battery.visible = false;
      compare(state(address("center")), null);
      verify(state(address("left")) !== null);
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

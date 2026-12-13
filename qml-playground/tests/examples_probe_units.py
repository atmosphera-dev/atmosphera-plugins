import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


class NativePanelProbe(unittest.TestCase):
    def test_exact_instance_dispatch(self):
        # Run the actual include with an in-process IPC stub and shell doubles.
        probe = Path(__file__).with_name("examples-probe.inc").read_text()
        probe = (probe.replace('target: "m9Examples"', 'id: examplesIpc\n    target: "m9Examples"')
                 .replace("Quickshell.", "fixtureShell.")
                 .replace("BarService.", "fixtureBar.").replace("Settings.getBar", "fixtureBar.getBar")
                 .replace(" Service.", " fixtureService.")
                 .replace("PluginInstances.", "fixtureInstances."))
        with TemporaryDirectory() as work:
            spec = Path(work) / "tst_native_panel_probe.qml"
            spec.write_text("import QtQuick\nimport QtTest\nItem {\n" + probe + """
  component IpcHandler: QtObject { property string target }
  QtObject { id: output; property string name: "Virtual-1" }
  QtObject { id: fixtureShell; property var screens: [output] }
  Item {
    property var surfacePlacement: ({output: output.name, edge: "top", section: "right", index: 0})
    Item { id: barClock; property var pluginApi: barApi }
  }
  QtObject { id: barApi; property string pluginId: checks.key }
  QtObject { id: desktopApi; property string pluginId: checks.key }
  QtObject { id: weatherBase; property var invocation: weatherApi }
  QtObject { id: weatherApi; property string pluginId: "fixture:weather" }
  QtObject { id: weatherReplacement; property string pluginId: "fixture:weather" }
  Item {
    id: previewRoot
    Item { id: fadedParent; opacity: 0; Text { text: "parent transparent" } }
    Text { text: "self transparent"; opacity: 0 }
    Text { text: "hidden"; visible: false }
    Text { text: "drawn"; opacity: .5 }
    Item { id: icon; property string name: "foot"; opacity: 0 }
  }
  QtObject {
    id: fixtureBar
    readonly property var widgetInstances: ({clock: {widgetId: "plugin:" + checks.key, screenName: output.name,
                                                     section: "right", index: 0, instance: barClock}})
    function getBarWidgetsForScreen(screen) { return {right: [{id: "plugin:" + checks.key}]}; }
    function getBarPositionForScreen(screen) { return "top"; }
  }
  QtObject {
    id: fixtureInstances
    function createInvocationApi(base) { return base.invocation; }
    function apiFor(key, placement) {
      return key === checks.key && placement.kind === "desktop" && placement.screenName === output.name
             && placement.index === 1 ? desktopApi : null;
    }
  }
  QtObject {
    id: fixtureService
    property var mounted: []
    property var panel: null
    property var calls: []
    function getPluginAPI(key) { return key === weatherApi.pluginId ? weatherBase : null; }
    function invokePluginPanel(key, action, screen, anchor, api) {
      const target = api ?? mounted[mounted.length - 1];
      calls.push({api, action});
      if (!target || target.pluginId !== key || screen !== output) return false;
      if (action === "open") {
        panel = target;
        return true;
      }
      if (action !== "close" || panel !== target) return false;
      panel = null;
      return true;
    }
  }
  TestCase {
    id: checks
    name: "NativePanelProbe"
    property string key: "fixture:clock"

    function init() {
      fixtureService.mounted = [barApi, desktopApi]; // Desktop mounted last.
      fixtureService.panel = null;
      fixtureService.calls = [];
      weatherBase.invocation = weatherApi;
    }
    function test_openAndCloseBar() {
      const id = examplesIpc.nativeInstance(key, "bar");
      verify(id.length > 0);
      verify(examplesIpc.nativePanel(key, "open", id));
      compare(fixtureService.panel, barApi);
      verify(examplesIpc.nativePanel(key, "close", id));
      compare(fixtureService.panel, null);
      compare(fixtureService.calls.length, 2);
      compare(fixtureService.calls[0].api, barApi);
      compare(fixtureService.calls[1].api, fixtureService.calls[0].api);
    }
    function test_renderedValuesRequireEffectiveOpacity() {
      compare(examplesFixture.renderedValues(previewRoot, "text"), ["drawn"]);
      compare(examplesFixture.renderedValues(previewRoot, "name"), []);
      compare(examplesFixture.renderedValues(fadedParent.children[0], "text"), []);
      icon.opacity = 1;
      compare(examplesFixture.renderedValues(previewRoot, "name"), ["foot"]);
      icon.opacity = 0;
    }
    function test_rejectUnknownAndMissingIds() {
      fixtureService.panel = barApi;
      for (const id of ["unknown-id", ""]) {
        ignoreWarning("Unknown native panel instance id: " + JSON.stringify(id));
        verify(!examplesIpc.nativePanel(key, "close", id));
      }
      compare(fixtureService.calls.length, 0);
      compare(fixtureService.panel, barApi);
    }
    function test_openAndCloseExactDesktopPlacement() {
      fixtureService.mounted = [desktopApi, barApi]; // Bar mounted last.
      compare(examplesIpc.nativeDesktopInstance(key, output.name, 0), "");
      const id = examplesIpc.nativeDesktopInstance(key, output.name, 1);
      verify(id.length > 0);
      verify(examplesIpc.nativePanel(key, "open", id));
      compare(fixtureService.panel, desktopApi);
      verify(examplesIpc.nativePanel(key, "close", id));
      compare(fixtureService.panel, null);
      compare(fixtureService.calls[1].api, fixtureService.calls[0].api);
    }
    function test_unplacedPairAfterReplacement() {
      const key = weatherApi.pluginId;
      const first = examplesIpc.nativeInstance(key, "unplaced");
      verify(examplesIpc.nativePanel(key, "open", first));
      compare(fixtureService.panel, weatherApi);
      verify(examplesIpc.nativePanel(key, "close", first));
      weatherBase.invocation = weatherReplacement;
      const second = examplesIpc.nativeInstance(key, "unplaced");
      verify(first !== second);
      verify(examplesIpc.nativePanel(key, "open", second));
      compare(fixtureService.panel, weatherReplacement);
      verify(examplesIpc.nativePanel(key, "close", second));
      compare(fixtureService.calls[3].api, fixtureService.calls[2].api);
    }
  }
}
""")
            run = subprocess.run(["/usr/lib/qt6/bin/qmltestrunner", "-input", str(spec)],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

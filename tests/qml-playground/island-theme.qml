// Run from a disposable shell root with the Clock registered in its profile.
pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Quickshell
import qs.Commons
import qs.Services.Plugins
import qs.Services.Theming

ShellRoot {
  id: root

  readonly property string clockKey: Quickshell.env("PLAYGROUND_THEME_CLOCK")
  readonly property string clockDir: Quickshell.env("PLAYGROUND_THEME_CLOCK_DIR")
  readonly property url frameUrl: Quickshell.env("PLAYGROUND_THEME_FRAME")

  SettingsBootstrap {}

  IslandPluginTheme { id: neutral }

  // Supply the whole theme shape, with distinctive, writable test inputs.
  IslandPluginTheme {
    id: standIn
    property color foreground: "#234567"
    property color primary: "#b34712"
    property int margin: 17
    palette: Object.assign({}, neutral._defaultPalette, {mOnSurface: foreground, mPrimary: primary})
    styleValues: Object.assign({}, neutral._defaultStyle, {marginM: margin})
  }

  Item {
    id: plane
    width: 400
    height: 300
  }

  Component {
    id: plainHost
    PluginSurfaceHost {
      pluginKey: root.clockKey
      entryPoint: "barWidget"
      hostId: "no-theme-provider"
      width: 100
      height: 32
    }
  }

  TestResult { id: result }

  TestCase {
    id: test
    name: "PlaygroundIslandTheme"
    when: !!Registry.installedPlugins[root.clockKey]

    function mountedEntry(host) {
      for (const lease of host.children)
        for (const child of lease.children)
          if (child.visible && child.pluginApi)
            return child;
      return null;
    }

    function test_inheritsLiveTheme() {
      const component = Qt.createComponent(root.frameUrl);
      compare(component.status, Component.Ready, component.errorString());
      const placementType = Qt.createComponent(String(root.frameUrl).replace(/IslandFrame\.qml$/, "IslandPlacement.qml"));
      compare(placementType.status, Component.Ready, placementType.errorString());
      const placement = createTemporaryObject(placementType, plane, {edge: "top", orderedFrames: []});
      verify(placement);
      const frame = createTemporaryObject(component, plane, {
        theme: standIn.values, tr: key => key, surfaceOwner: plane,
        pluginKey: root.clockKey, pluginName: "Clock", role: "barWidget", file: "BarWidget.qml",
        edge: "top", barMetrics: {barHeight: 32, capsuleHeight: 26, barFontSize: 12},
        workArea: Qt.rect(0, 0, plane.width, plane.height),
        movementPlane: plane, placement
      });
      verify(frame);
      frame.mount({root: root.clockDir, generation: 1}, {retain: () => () => {}}, {}, {});
      const host = findChild(frame, "playgroundSurfaceHost");
      verify(host);
      tryCompare(host, "status", "loaded");
      const entry = mountedEntry(host);
      verify(entry);
      const theme = entry.pluginApi.theme;
      const receipt = host.receipt;
      verify(theme !== standIn.values, "the island owns its theme projection");
      console.info("Mounted foreground:", theme.mOnSurface, "provider:", standIn.foreground);
      compare(theme.mOnSurface, standIn.foreground, "mounted foreground comes from the provider");
      compare(theme.mPrimary, standIn.primary);
      compare(theme.marginM, standIn.margin);
      compare(entry.contentItem.color, standIn.foreground);
      compare(entry.horizontalPadding, standIn.margin);

      standIn.foreground = "#56789a";
      tryCompare(entry.contentItem, "color", standIn.foreground);
      compare(theme.mOnSurface, standIn.foreground);
      verify(mountedEntry(host) === entry && entry.pluginApi.theme === theme);
      verify(host.receipt === receipt, "changing the provider did not request a revision");
      frame.release();
    }

    function test_withoutProviderKeepsNeutralTheme() {
      const host = createTemporaryObject(plainHost, plane);
      verify(host.requestRevision({root: root.clockDir, revisionId: "neutral"}));
      tryCompare(host, "status", "loaded");
      const entry = mountedEntry(host);
      verify(entry);
      compare(entry.pluginApi.theme.mPrimary, Qt.color("#a8c7fa"));
      compare(entry.contentItem.color, Qt.color("#e3e3e3"));
      compare(entry.horizontalPadding, 9);
      host.release();
    }

    onCompletedChanged: {
      if (completed) {
        console.info("PLAYGROUND_ISLAND_THEME", result.passCount, result.failCount, result.skipCount);
        Qt.exit(result.failCount || result.skipCount || result.passCount < 3 ? 1 : 0);
      }
    }
  }
}

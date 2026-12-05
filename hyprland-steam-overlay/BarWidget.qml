import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.UI
import qs.Widgets

AtmoIconButton {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  tooltipApi: root.pluginApi

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  property bool steamRunning: false

  baseSize: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name)
  applyUiScale: false
  icon: "brand-steam"
  tooltipText: steamRunning ? "Steam Running - Toggle Overlay" : "Steam Stopped"
  tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(screen?.name)
  customRadius: root.theme.radiusL

  colorBg: root.theme.capsuleColor
  colorFg: root.theme.mOnSurface
  colorBgHover: root.theme.mHover
  colorFgHover: root.theme.mOnHover
  colorBorder: "transparent"
  colorBorderHover: "transparent"

  border.color: root.theme.capsuleBorderColor
  border.width: root.theme.capsuleBorderWidth

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": "Toggle Overlay",
        "id": "toggle-overlay",
        "icon": "brand-steam"
      }
    ], action => {
      if (action === "toggle-overlay") {
        if (pluginApi?.mainInstance) {
          pluginApi.mainInstance.toggleOverlay(pluginApi.settingsContext);
        }
      }
    });
  }

  // Process to check Steam status
  Process {
    id: checkSteamProcess
    command: ["pidof", "steam"]
    running: false

    onExited: (exitCode, exitStatus) => {
      steamRunning = (exitCode === 0);
    }
  }

  // Update steam status periodically
  Timer {
    interval: 5000
    repeat: true
    running: true
    onTriggered: {
      checkSteamProcess.running = true;
    }
  }

  Component.onCompleted: {
    checkSteamProcess.running = true;
  }

  onClicked: {
    if (pluginApi?.mainInstance) {
      Logger.i("SteamOverlay.BarWidget", "Calling Steam overlay toggle");
      pluginApi.mainInstance.toggleOverlay(pluginApi.settingsContext);
    }
  }

  onRightClicked: {
    root.openWidgetMenu();
  }
}

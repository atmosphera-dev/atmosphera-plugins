import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

PanelWindow {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var panelScreen: null
  property bool active: false

  readonly property string screenName: panelScreen ? panelScreen.name : ""
  readonly property string barPosition: Settings.getBarPositionForScreen(screenName)
  readonly property real barHeight: root.theme.getBarHeightForScreen(screenName)
  readonly property real sideMargin: root.theme.marginM
  readonly property real panelWidth: {
    var screenWidth = panelScreen ? panelScreen.width : 1920;
    return Math.min(1080 * root.theme.uiScaleRatio, Math.max(860 * root.theme.uiScaleRatio, screenWidth * 0.52));
  }

  screen: panelScreen
  visible: active && panelScreen !== null
  color: "transparent"
  implicitWidth: Math.round(panelWidth)

  anchors {
    top: true
    bottom: true
    right: true
  }

  margins {
    top: sideMargin + (barPosition === "top" ? barHeight : 0)
    bottom: sideMargin + (barPosition === "bottom" ? barHeight : 0)
    right: sideMargin + (barPosition === "right" ? barHeight : 0)
  }

  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
  WlrLayershell.exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "noctalia-hermes-pinned-" + (screenName || "unknown")

  Rectangle {
    anchors.fill: parent
    color: root.theme.mSurface
    border.color: root.theme.mOutline
    border.width: root.theme.borderS
    radius: root.theme.radiusL
  }

  Panel {
    anchors.fill: parent
    pluginApi: root.pluginApi
  }
}

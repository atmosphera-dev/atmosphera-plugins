import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  readonly property var cfg: pluginApi?.pluginSettings ?? ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  readonly property bool vibrantEnabled: cfg.enabled ?? defaults.enabled ?? false
  readonly property int vibranceValue: cfg.vibranceValue ?? defaults.vibranceValue ?? 512
  readonly property int displayIndex: (cfg.displayIndex ?? defaults.displayIndex ?? 1) - 1

  readonly property real contentWidth: root.layout?.capsuleHeight ?? root.theme.capsuleHeight
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  function toggle() {
    return pluginApi?.mainInstance?.toggle(pluginApi) ?? false;
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusL
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    AtmoIcon {
      anchors.centerIn: parent
      icon: "contrast"
      applyUiScale: false
      color: root.vibrantEnabled ? root.theme.mPrimary : (mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface)
    }
  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [{
      "label": root.vibrantEnabled ? pluginApi?.tr("panel.disable-vibrance") : pluginApi?.tr("panel.enable-vibrance"),
      "id": "toggle",
      "icon": root.vibrantEnabled ? "eye-off" : "eye"
    }], action => {
      if (action === "toggle") {
        root.toggle();
      }
    });
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        root.toggle();
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }
}

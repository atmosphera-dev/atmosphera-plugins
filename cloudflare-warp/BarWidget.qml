import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Services.UI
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

  readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  readonly property string connectedColorKey: pluginApi?.pluginSettings?.connectedColor ?? pluginApi?.manifest?.metadata?.defaultSettings?.connectedColor ?? "primary"

  readonly property string disconnectedColorKey: pluginApi?.pluginSettings?.disconnectedColor ?? pluginApi?.manifest?.metadata?.defaultSettings?.disconnectedColor ?? "none"

  readonly property color resolvedIconColor: {
    var key = (mainInstance?.warpConnected ?? false) ? connectedColorKey : disconnectedColorKey;
    var resolved = root.theme.resolveColorKeyOptional(key);
    // resolveColorKeyOptional ritorna "transparent" per "none" — fallback al colore neutro
    if (!resolved || resolved === "transparent" || resolved.a === 0)
      return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface;
    return resolved;
  }

  readonly property real contentWidth: {
    if (!(mainInstance?.warpInstalled ?? false)) {
      return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight);
    }
    if ((mainInstance?.warpMode ?? "") !== "") {
      return contentRow.implicitWidth + root.theme.marginM * 2;
    }
    return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight);
  }
  readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    radius: root.theme.radiusL

    RowLayout {
      id: contentRow
      anchors.centerIn: parent
      spacing: root.theme.marginS
      layoutDirection: Qt.LeftToRight

      Item {
        implicitWidth: root.theme.fontSizeXXL
        implicitHeight: root.theme.fontSizeXXL

        CloudflareIcon {
          theme: root.theme
          anchors.fill: parent
          pointSize: root.theme.fontSizeXXL
          applyUiScale: false
          color: root.resolvedIconColor
          opacity: (mainInstance?.isRefreshing ?? false) ? 0.5 : 1.0
        }

        Rectangle {
          visible: !(mainInstance?.warpConnected ?? false)
          anchors.centerIn: parent
          width: parent.width * 1.1
          height: 2
          radius: root.theme.radiusXXXS
          color: root.resolvedIconColor
          opacity: 0.9
          rotation: -45
        }
      }

      NText {
        visible: (mainInstance?.warpInstalled ?? false) && (mainInstance?.warpMode ?? "") !== ""
        text: mainInstance?.warpMode ?? ""
        pointSize: root.theme.fontSizeXS
        color: root.resolvedIconColor
        Layout.leftMargin: root.theme.marginXS
        Layout.rightMargin: root.theme.marginS
      }
    }
  }

  function openWidgetMenu() {
    pluginApi?.showContextMenu(root, () => [
      {
        "label": (mainInstance?.warpConnected ?? false) ? pluginApi?.tr("context.disconnect") : pluginApi?.tr("context.connect"),
        "id": "toggle-warp",
        "icon": (mainInstance?.warpConnected ?? false) ? "plug-x" : "plug",
        "enabled": mainInstance?.warpInstalled ?? false
      }
    ], action => {
      if (action === "toggle-warp") {
        mainInstance?.toggleWarp();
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
        pluginApi?.openPanel(root.screen, root);
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu();
      }
    }
  }
}

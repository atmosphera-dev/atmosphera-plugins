import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets
import qs.Services.UI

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

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property bool tailscaleConnected: mainInstance?.tailscaleRunning ?? false
  readonly property bool tailscaleConnecting: (mainInstance?.isRefreshing ?? false) && !(mainInstance?.tailscaleRunning ?? false)

  readonly property bool barIsVertical: root.layout?.barIsVertical ?? (Settings.data.bar.position === "left" || Settings.data.bar.position === "right")

  readonly property real contentWidth: {
    if ((mainInstance?.compactMode ?? false) || !(mainInstance?.tailscaleRunning ?? false)) {
      return (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)
    }
    return contentRow.implicitWidth + root.theme.marginM * 2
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

      TailscaleIcon {
        theme: root.theme
        pointSize: root.theme.fontSizeL
        applyUiScale: false
        connected: root.tailscaleConnected
        connecting: root.tailscaleConnecting
        hovered: mouseArea.containsMouse
        litColor: root.theme.mPrimary
      }

      // Show details when not in compact mode and there's something to show
      ColumnLayout {
        visible: !(mainInstance?.compactMode ?? false) && (mainInstance?.tailscaleRunning ?? false) && ((mainInstance?.showIpAddress ?? false) || (mainInstance?.showPeerCount ?? false))
        spacing: 2
        Layout.leftMargin: root.theme.marginXS
        Layout.rightMargin: root.theme.marginS

        // IP Address
        NText {
          visible: (mainInstance?.showIpAddress ?? false) && (mainInstance?.tailscaleIp ?? false)
          text: mainInstance?.tailscaleIp || ""
          pointSize: root.theme.fontSizeXS
          color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
          font.family: Settings.data.ui.fontFixed
        }

        // Peer count
        NText {
          visible: mainInstance?.showPeerCount ?? false
          text: (mainInstance?.peerCount || 0) + " " + pluginApi?.tr("panel.peers")
          pointSize: root.theme.fontSizeXS
          color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        }
      }
    }
  }

  function openWidgetMenu() {
    root.pluginApi?.showContextMenu(root, () => [
      {
        "label": pluginApi?.tr("context.login"),
        "id": "login",
        "icon": "login",
        "visible": mainInstance?.needsLogin ?? false
      },
      {
        "label": (mainInstance?.tailscaleRunning ?? false)
          ? pluginApi?.tr("context.disconnect")
          : pluginApi?.tr("context.connect"),
        "id": "toggle-tailscale",
        "icon": (mainInstance?.tailscaleRunning ?? false) ? "plug-x" : "plug",
        "enabled": mainInstance?.tailscaleInstalled ?? false,
        "visible": !(mainInstance?.needsLogin ?? false)
      }
    ], action => {
      if (action === "toggle-tailscale") {
        if (mainInstance) {
          mainInstance.toggleTailscale()
        }
      } else if (action === "login") {
        if (mainInstance) {
          mainInstance.loginTailscale()
        }
      }
    })
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onClicked: (mouse) => {
      if (mouse.button === Qt.LeftButton) {
        if (pluginApi) {
          pluginApi.openPanel(root.screen, root)
        }
      } else if (mouse.button === Qt.RightButton) {
        root.openWidgetMenu()
      }
    }
  }
}

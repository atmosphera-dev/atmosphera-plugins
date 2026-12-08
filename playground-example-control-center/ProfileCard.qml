// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Commons
import qs.Services.System
import qs.Services.UI
import qs.Widgets

// Header card with avatar, user and quick actions
NBox {
  id: root
  required property var pluginApi
  required property var closePanel
  required property var openSessionMenu
  readonly property var tooltipApi: pluginApi
  readonly property var theme: pluginApi.theme

  property string uptimeText: "--"

  RowLayout {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.margins: root.theme.marginM
    spacing: root.theme.marginM

    NImageRounded {
      Layout.preferredWidth: Math.round(root.theme.baseWidgetSize * 1.25 * root.theme.uiScaleRatio)
      Layout.preferredHeight: Math.round(root.theme.baseWidgetSize * 1.25 * root.theme.uiScaleRatio)
      radius: Layout.preferredWidth / 2
      imagePath: Settings.preprocessPath(Settings.data.general.avatarImage)
      fallbackIcon: "person"
      borderColor: root.theme.mPrimary
      borderWidth: root.theme.borderS * 1.5
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root.theme.marginXXS
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: HostService.displayName
        font.weight: root.theme.fontWeightBold
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("system.uptime", {
                        "uptime": uptimeText
                      })
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
      }
    }

    RowLayout {
      spacing: root.theme.marginS
      Layout.fillWidth: false
      Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
      Item {
        Layout.fillWidth: true
      }
      AtmoIconButton {
        tooltipApi: root.tooltipApi
        icon: Icon.sessionControl
        tooltipText: I18n.tr("tooltips.session-menu")
        onClicked: root.openSessionMenu(this)
      }

      AtmoIconButton {
        tooltipApi: root.tooltipApi
        icon: Icon.close
        tooltipText: I18n.tr("common.close")
        onClicked: root.closePanel()
      }
    }
  }

  // ----------------------------------
  // Uptime
  Timer {
    interval: 60000
    repeat: true
    running: true
    onTriggered: uptimeProcess.running = true
  }

  Process {
    id: uptimeProcess
    command: ["cat", "/proc/uptime"]
    running: true

    stdout: StdioCollector {
      onStreamFinished: {
        var uptimeSeconds = parseFloat(this.text.trim().split(' ')[0]);
        uptimeText = Time.formatVagueHumanReadableDuration(uptimeSeconds);
        uptimeProcess.running = false;
      }
    }
  }

  function updateSystemInfo() {
    uptimeProcess.running = true;
  }
}

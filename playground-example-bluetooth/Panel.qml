// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Bluetooth/BluetoothPanel.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Hardware
import qs.Services.Networking
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var panelFeedback: pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight
  readonly property real contentPreferredHeight: panelContent.contentPreferredHeight

  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)
  readonly property real maxContentHeight: Math.round(500 * root.theme.uiScaleRatio)

  Rectangle {
    anchors.fill: parent
    id: panelContent
    color: "transparent"

    property real contentPreferredHeight: Math.min(root.maxContentHeight, mainColumn.implicitHeight + root.theme.margin2L)

    ColumnLayout {
      id: mainColumn
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Header
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + root.theme.margin2M

        RowLayout {
          id: headerRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM

          AtmoIcon {
            icon: BluetoothService.enabled ? "bluetooth" : "bluetooth-off"
            pointSize: root.theme.fontSizeXXL
            color: BluetoothService.enabled ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
          }

          NLabel {
            label: I18n.tr("common.bluetooth")
            Layout.fillWidth: true
          }

          NToggle {
            id: bluetoothSwitch
            checked: BluetoothService.enabled
            enabled: !NetworkService.airplaneModeEnabled && BluetoothService.bluetoothAvailable
            onToggled: checked => BluetoothService.setBluetoothEnabled(checked)
            baseSize: root.theme.baseWidgetSize * 0.65
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: Settings.data.network.bluetoothAutoConnect ? "bluetooth-connected" : "bluetooth"
            tooltipText: Settings.data.network.bluetoothAutoConnect ? I18n.tr("tooltips.bluetooth-auto-connect-on") : I18n.tr("tooltips.bluetooth-auto-connect-off")
            colorFg: Settings.data.network.bluetoothAutoConnect ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: Settings.data.network.bluetoothAutoConnect = !Settings.data.network.bluetoothAutoConnect
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: Icon.settings
            tooltipText: I18n.tr("tooltips.open-settings")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: SettingsPanelService.openToTab(15, 1, screen)
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: Icon.close
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: {
              root.pluginApi.closePanel(root.screen);
            }
          }
        }
      }

      NScrollView {
        id: bluetoothScrollView
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        reserveScrollbarSpace: false
        gradientColor: root.theme.mSurface

        ColumnLayout {
          id: devicesList
          width: bluetoothScrollView.availableWidth
          spacing: root.theme.marginM

          // Adapter not available of disabled
          NBox {
            id: disabledBox
            visible: !BluetoothService.enabled
            Layout.fillWidth: true
            Layout.preferredHeight: disabledColumn.implicitHeight + root.theme.margin2M

            ColumnLayout {
              id: disabledColumn
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginL

              Item {
                Layout.fillHeight: true
              }

              AtmoIcon {
                icon: Icon.bluetoothOff
                pointSize: 48
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: I18n.tr("bluetooth.panel.disabled")
                pointSize: root.theme.fontSizeL
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: I18n.tr("bluetooth.panel.enable-message")
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
              }

              Item {
                Layout.fillHeight: true
              }
            }
          }

          // Empty state when no paired devices
          NBox {
            id: emptyBox
            visible: {
              if (!BluetoothService.enabled || !BluetoothService.devices)
                return false;
              // Pulling pairedDevices count from the source component
              return (btSource.pairedDevices.length === 0 && btSource.connectedDevices.length === 0);
            }
            Layout.fillWidth: true
            Layout.preferredHeight: emptyColumn.implicitHeight + root.theme.margin2M

            ColumnLayout {
              id: emptyColumn
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginL

              Item {
                Layout.fillHeight: true
              }

              AtmoIcon {
                icon: Icon.bluetooth
                pointSize: 48
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: I18n.tr("bluetooth.panel.no-devices")
                pointSize: root.theme.fontSizeL
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NButton {
                tooltipApi: root.pluginApi
                text: I18n.tr("common.settings")
                icon: Icon.settings
                Layout.alignment: Qt.AlignHCenter
                onClicked: SettingsPanelService.openToTab(15, 1, screen)
              }

              Item {
                Layout.fillHeight: true
              }
            }
          }

          // Pull connected/paired lists from BluetoothSubTab
          BluetoothSubTab {
            theme: root.theme
            feedback: root.pluginApi
            id: btSource
            Layout.fillWidth: true
            visible: !disabledBox.visible && !emptyBox.visible
          }
        }
      }
    }
  }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets
import qs.Portals
import Quickshell

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer

  property real contentPreferredWidth:  440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 360 * root.theme.uiScaleRatio * Settings.data.ui.fontDefaultScale

  readonly property bool allowAttach: true

  property bool deviceSwitcherOpen: false

  readonly property var main: pluginApi?.mainInstance ?? ({})

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: deviceData

      function getBatteryIcon(percentage, isCharging) {
        if (isCharging)      return "battery-charging"
        if (percentage <  5) return "battery"
        if (percentage < 25) return "battery-1"
        if (percentage < 50) return "battery-2"
        if (percentage < 75) return "battery-3"
        return "battery-4"
      }

      function getCellularTypeIcon(type) {
        switch (type) {
          case "5G":       return "signal-5g"
          case "LTE":      return "signal-4g"
          case "HSPA":     return "signal-h"
          case "UMTS":     return "signal-3g"
          case "EDGE":     return "signal-e"
          case "GPRS":     return "signal-g"
          case "GSM":      return "signal-2g"
          case "CDMA":
          case "CDMA2000": return "signal-3g"
          case "iDEN":     return "signal-2g"
          default:         return "wave-square"
        }
      }

      function getCellularStrengthIcon(strength) {
        switch (strength) {
          case 0:  return "antenna-bars-1"
          case 1:  return "antenna-bars-2"
          case 2:  return "antenna-bars-3"
          case 3:  return "antenna-bars-4"
          case 4:  return "antenna-bars-5"
          default: return "antenna-bars-off"
        }
      }

      function getSignalStrengthText(strength) {
        switch (strength) {
          case 0:  return pluginApi?.tr("panel.signal.very-weak")
          case 1:  return pluginApi?.tr("panel.signal.weak")
          case 2:  return pluginApi?.tr("panel.signal.fair")
          case 3:  return pluginApi?.tr("panel.signal.good")
          case 4:  return pluginApi?.tr("panel.signal.excellent")
          default: return pluginApi?.tr("panel.signal.unknown")
        }
      }

      anchors { fill: parent; margins: root.theme.marginL }
      spacing: root.theme.marginL

      // ── Header ───────────────────────────────────────────────────────────────
      NBox {
        id: headerBox
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight + root.theme.marginXL

        RowLayout {
          id: headerRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          AtmoIcon {
            icon: "device-mobile"
            pointSize: root.theme.fontSizeXXL
            color: root.theme.mPrimary
          }

          NText {
            text: pluginApi?.tr("panel.title")
            pointSize: root.theme.fontSizeL
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
          }

          Item {
            Layout.preferredWidth:  root.theme.baseWidgetSize * 0.8
            Layout.preferredHeight: root.theme.baseWidgetSize * 0.8

            AtmoIconButton {
              tooltipApi: root.pluginApi
              anchors.fill: parent
              visible: !main.isRefreshing
              icon: "refresh"
              tooltipText: pluginApi?.tr("panel.refresh")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: main.refreshDevices()
              enabled: main.daemonAvailable ?? false
            }

            AtmoIcon {
              anchors.centerIn: parent
              visible: main.isRefreshing
              icon: "refresh"
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant

              NumberAnimation on rotation {
                from: 0
                to: 360
                duration: 1000
                loops: Animation.Infinite
                running: main && main.isRefreshing
              }
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            readonly property bool multipleDevices: (main.devices?.length ?? 0) > 1
            icon: "swipe"
            tooltipText: multipleDevices ? pluginApi?.tr("panel.other-devices") : ""
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: deviceSwitcherOpen = !deviceSwitcherOpen
            enabled: (main.daemonAvailable ?? false) && multipleDevices
            opacity: multipleDevices ? 1.0 : 0.0
          }

          Item { Layout.fillWidth: true }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "close"
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: {
              if (pluginApi)
                pluginApi.withCurrentScreen(s => pluginApi.closePanel(s))
            }
          }
        }
      }

      // ── Content loader ───────────────────────────────────────────────────────
      Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        active: true
        sourceComponent: {
          var m = main
          if (!m.daemonAvailable)                                       return daemonNotRunningCard
          if (deviceSwitcherOpen)                                        return deviceSwitcherCard
          if (m.mainDevice !== null && m.mainDevice !== undefined) {
            if (!m.mainDevice.isReachable)                               return deviceNotReachableCard
            if ( m.mainDevice.isPaired)                                  return deviceConnectedCard
            if (!m.mainDevice.isPaired)                                  return noDevicePairedCard
          }
          if (!m.devices || m.devices.length === 0)                      return noDevicesAvailableCard
          return null
        }
      }

      // ── CARD: connected ──────────────────────────────────────────────────────
      Component {
        id: deviceConnectedCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          Component.onCompleted: {
            root.contentPreferredHeight = headerBox.height + contentLayout.implicitHeight + root.theme.marginL * 8
          }
          Component.onDestruction: {
            root.contentPreferredHeight = 360 * root.theme.uiScaleRatio * Settings.data.ui.fontDefaultScale
          }

          ColumnLayout {
            id: contentLayout
            anchors { fill: parent; margins: root.theme.marginL }
            spacing: root.theme.marginL

            RowLayout {
              NText {
                text: main.mainDevice?.name ?? ""
                pointSize: root.theme.fontSizeXXL
                font.weight: root.theme.fontWeightBold
                color: root.theme.mOnSurface
                Layout.fillWidth: true
              }

              PortalFilePicker {
                id: shareFilePicker
                title: pluginApi?.tr("panel.send-file-picker")
                selectionMode: "files"
                allowMultiSelection: true
                initialPath: Quickshell.env("HOME")
                nameFilters: ["*"]
                property string _targetId: ""

                function openForDevice(deviceId) {
                  if (_targetId || !deviceId) return
                  _targetId = deviceId
                  openFilePicker()
                }

                onCancelled: _targetId = ""
                onAccepted: paths => {
                  const targetId = _targetId
                  _targetId = ""
                  if (!targetId || !main?.devices.some(device => device.id === targetId && device.isPaired && device.isReachable)) return
                  for (const path of paths)
                    main.shareFile(targetId, path)
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "device-mobile-search"
                tooltipText: pluginApi?.tr("panel.browse-device")
                onClicked: main.browseFiles(main.mainDevice.id)
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "device-mobile-share"
                tooltipText: pluginApi?.tr("panel.send-file")
                onClicked: shareFilePicker.openForDevice(main?.mainDevice?.id)
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "radar"
                tooltipText: pluginApi?.tr("panel.find-device")
                onClicked: main.triggerFindMyPhone(main.mainDevice.id)
              }
            }

            Loader {
              Layout.fillWidth: true
              Layout.fillHeight: true
              active: main.mainDevice !== null && main.mainDevice !== undefined
              sourceComponent: deviceStatsComponent
            }
          }

          Component {
            id: deviceStatsComponent

            RowLayout {
              spacing: root.theme.marginM

              Rectangle {
                width: 100 * root.theme.uiScaleRatio
                color: "transparent"
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignCenter

                PhoneDisplay {
                  Layout.alignment: Qt.AlignCenter
                  backgroundImage: ""
                }
              }

              Item { width: root.theme.marginL }

              GridLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                columns: 1
                rowSpacing: root.theme.marginL

                // Battery
                RowLayout {
                  spacing: root.theme.marginM
                  AtmoIcon {
                    icon: deviceData.getBatteryIcon(main.mainDevice?.batteryCharge ?? -1, main.mainDevice?.batteryCharging ?? false)
                    pointSize: root.theme.fontSizeXXXL; applyUiScale: true; color: root.theme.mOnSurface
                  }
                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio
                    NText { text: pluginApi?.tr("panel.card.battery"); pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface }
                    NText {
                      text: (main.mainDevice?.batteryCharge ?? -1) !== -1 ? (main.mainDevice.batteryCharge + "%") : pluginApi?.tr("panel.signal.unknown")
                      pointSize: root.theme.fontSizeL; font.weight: root.theme.fontWeightMedium; color: root.theme.mOnSurface
                    }
                  }
                }

                // Network type
                RowLayout {
                  spacing: root.theme.marginM
                  AtmoIcon {
                    icon: deviceData.getCellularTypeIcon(main.mainDevice?.networkType ?? "")
                    pointSize: root.theme.fontSizeXXXL; applyUiScale: true; color: root.theme.mOnSurface
                  }
                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio
                    NText { text: pluginApi?.tr("panel.card.network"); pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface }
                    NText {
                      text: main.mainDevice?.networkType || pluginApi?.tr("panel.signal.unknown")
                      pointSize: root.theme.fontSizeL; font.weight: root.theme.fontWeightMedium; color: root.theme.mOnSurface
                    }
                  }
                }

                // Signal strength
                RowLayout {
                  spacing: root.theme.marginM
                  AtmoIcon {
                    icon: deviceData.getCellularStrengthIcon(main.mainDevice?.networkStrength ?? -1)
                    pointSize: root.theme.fontSizeXXXL; applyUiScale: true; color: root.theme.mOnSurface
                  }
                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio
                    NText { text: pluginApi?.tr("panel.card.signal-strength"); pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface }
                    NText {
                      text: deviceData.getSignalStrengthText(main.mainDevice?.networkStrength ?? -1)
                      pointSize: root.theme.fontSizeL; font.weight: root.theme.fontWeightMedium; color: root.theme.mOnSurface
                    }
                  }
                }

                // Notifications
                RowLayout {
                  spacing: root.theme.marginM
                  AtmoIcon {
                    icon: "notification"
                    pointSize: root.theme.fontSizeXXXL; applyUiScale: true; color: root.theme.mOnSurface
                  }
                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio
                    NText { text: pluginApi?.tr("panel.card.notifications"); pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface }
                    NText {
                      text: main.mainDevice?.notificationIds?.length ?? 0
                      pointSize: root.theme.fontSizeL; font.weight: root.theme.fontWeightMedium; color: root.theme.mOnSurface
                    }
                  }
                }
              }
            }
          }
        }
      }

      // ── CARD: not paired ─────────────────────────────────────────────────────
      Component {
        id: noDevicePairedCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors { fill: parent; margins: root.theme.marginL }
            spacing: root.theme.marginL

            NText {
              text: main.mainDevice?.name ?? ""
              pointSize: root.theme.fontSizeXXL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.fillHeight: true
              color: "transparent"

              ColumnLayout {
                anchors { fill: parent; margins: root.theme.marginM }
                spacing: root.theme.marginM

                NButton {
                  text: pluginApi?.tr("panel.pair")
                  Layout.alignment: Qt.AlignHCenter
                  enabled: !(main.mainDevice?.isPairRequested ?? false)
                  onClicked: {
                    main.requestPairing(main.mainDevice.id)
                    main.refreshDevices()
                  }
                }

                RowLayout {
                  Layout.alignment: Qt.AlignHCenter
                  spacing: root.theme.marginM

                  AtmoIcon {
                    icon: "key"
                    pointSize: root.theme.fontSizeXL
                    color: root.theme.mOnSurface
                    Layout.alignment: Qt.AlignHCenter
                    opacity: (main.mainDevice?.isPairRequested ?? false) ? 1.0 : 0.0
                  }

                  NText {
                    text: main.mainDevice?.verificationKey ?? ""
                    Layout.alignment: Qt.AlignHCenter
                    pointSize: root.theme.fontSizeL
                    font.weight: root.theme.fontWeightBold
                    color: root.theme.mOnSurface
                    opacity: (main.mainDevice?.isPairRequested ?? false) ? 1.0 : 0.0
                  }
                }

                NBusyIndicator {
                  Layout.alignment: Qt.AlignHCenter
                  opacity: (main.mainDevice?.isPairRequested ?? false) ? 1.0 : 0.0
                  size: root.theme.baseWidgetSize * 0.5
                  running: main.mainDevice?.isPairRequested ?? false
                }
              }
            }
          }
        }
      }

      // ── CARD: no devices ─────────────────────────────────────────────────────
      Component {
        id: noDevicesAvailableCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors { fill: parent; margins: root.theme.marginM }
            spacing: root.theme.marginM

            Item { Layout.fillHeight: true }
            AtmoIcon {
              icon: "device-mobile-off"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.valent-error.no-devices")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }
            Item { Layout.fillHeight: true }
          }
        }
      }

      // ── CARD: device not reachable ───────────────────────────────────────────
      Component {
        id: deviceNotReachableCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors { fill: parent; margins: root.theme.marginM }
            spacing: root.theme.marginM

            Item { Layout.fillHeight: true }
            AtmoIcon {
              icon: "device-mobile-off"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.valent-error.device-unavailable")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
            }
            NButton {
              text: pluginApi?.tr("panel.unpair")
              Layout.alignment: Qt.AlignHCenter
              onClicked: main.unpairDevice(main.mainDevice.id)
            }
            Item { Layout.fillHeight: true }
          }
        }
      }

      // ── CARD: daemon not running ─────────────────────────────────────────────
      Component {
        id: daemonNotRunningCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors { fill: parent; margins: root.theme.marginM }
            spacing: root.theme.marginM

            Item { Layout.fillHeight: true }
            AtmoIcon {
              icon: "exclamation-circle"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.valent-error.unavailable-title")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
            }
            NText {
              text: pluginApi?.tr("panel.valent-error.unavailable-desc")
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
            }
            Item { Layout.fillHeight: true }
          }
        }
      }

      // ── CARD: device switcher ────────────────────────────────────────────────
      Component {
        id: deviceSwitcherCard

        Rectangle {
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          NScrollView {
            horizontalPolicy: ScrollBar.AlwaysOff
            verticalPolicy: ScrollBar.AsNeeded
            contentWidth: parent.width
            reserveScrollbarSpace: false
            gradientColor: root.theme.mSurface

            ColumnLayout {
              anchors { fill: parent; margins: root.theme.marginM }
              spacing: root.theme.marginM

              Repeater {
                model: main.devices ?? []
                Layout.fillWidth: true

                NButton {
                  required property var modelData
                  text: modelData.name
                  Layout.fillWidth: true
                  backgroundColor: modelData.id === (main.mainDevice?.id ?? "")
                    ? root.theme.mSecondary
                    : root.theme.mPrimary
                  onClicked: {
                    main.setMainDevice(modelData.id)
                    deviceSwitcherOpen = false
                    if (pluginApi) {
                      pluginApi.pluginSettings.mainDeviceId = modelData.id
                      pluginApi.saveSettings()
                    }
                  }
                }
              }

              Item { Layout.fillHeight: true }
            }
          }
        }
      }

    }
  }
}

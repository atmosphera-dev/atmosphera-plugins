pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets
import qs.Portals
import "./Services"
import Quickshell

// Panel Component
Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API (injected by PluginPanelSlot)
  property var pluginApi: null
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var mainDevice: settingsConsumer?.mainDevice ?? null

  // SmartPanel
  readonly property var geometryPlaceholder: panelContainer

  property real contentPreferredWidth: 440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 360 * root.theme.uiScaleRatio * Settings.data.ui.fontDefaultScale

  readonly property bool allowAttach: true

  property bool deviceSwitcherOpen: false

  anchors.fill: parent

  Component.onCompleted: {
    if (pluginApi) {
      Logger.i("KDEConnect", "Panel initialized");
    }
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: deviceData

      function getBatteryIcon(percentage, isCharging) {
        if (percentage < 0) return "battery-exclamation"
        if (isCharging) return "battery-charging-2"
        if (percentage < 5) return "battery"
        if (percentage < 25) return "battery-1"
        if (percentage < 50) return "battery-2"
        if (percentage < 75) return "battery-3"
        return "battery-4"
      }

      function getCellularTypeIcon(type) {
        switch (type) {
          case "5G":
            return "signal-5g"
          case "LTE":
            return "signal-4g"
          case "HSPA":
            return "signal-h"
          case "UMTS":
            return "signal-3g"
          case "EDGE":
            return "signal-e"
          case "GPRS":
            return "signal-g"
          case "GSM":
            return "signal-2g"
          case "CDMA":
            return "signal-3g"
          case "CDMA2000":
            return "signal-3g"
          case "iDEN":
            return "signal-2g"
          default:
            return "wave-square"
        }
      }

      function getCellularStrengthIcon(strength) {
        switch (strength) {
          case 0:
            return "antenna-bars-1"
          case 1:
            return "antenna-bars-2"
          case 2:
            return "antenna-bars-3"
          case 3:
            return "antenna-bars-4"
          case 4:
            return "antenna-bars-5"
          default:
            return "antenna-bars-off"
        }
      }

      function getSignalStrengthText(strength) {
        switch (strength) {
          case 0:
            return pluginApi?.tr("panel.signal.very-weak")
          case 1:
            return pluginApi?.tr("panel.signal.weak")
          case 2:
            return pluginApi?.tr("panel.signal.fair")
          case 3:
            return pluginApi?.tr("panel.signal.good")
          case 4:
            return pluginApi?.tr("panel.signal.excellent")
          default:
            return pluginApi?.tr("panel.unknown")
        }
      }

      anchors {
        fill: parent
        margins: root.theme.marginL
      }
      spacing: root.theme.marginL

      NBox {
        id: headerBox
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight + (root.theme.marginXL)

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

          AtmoIconButton {
            tooltipApi: root.pluginApi
            readonly property bool multipleDevices: KDEConnect.devices.length > 1
            icon: "swipe"
            tooltipText: multipleDevices ? pluginApi?.tr("panel.other-devices") : ""
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: {
              deviceSwitcherOpen = !deviceSwitcherOpen
            }
            enabled: KDEConnect.daemonAvailable && multipleDevices
            opacity: multipleDevices ? 1.0 : 0.0
          }

          Item {
            Layout.fillWidth: true
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "close"
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: {
              if (pluginApi)
                pluginApi.withCurrentScreen(s => pluginApi.closePanel(s));
            }
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        active: true
        sourceComponent:  (KDEConnect.busctlCmd === null || KDEConnect.busctlCmd === "")       ? busctlNotFoundCard               :
                          (!KDEConnect.daemonAvailable)                                        ? kdeConnectDaemonNotRunningCard   :
                          (deviceSwitcherOpen)                                                 ? deviceSwitcherCard               :
                          (root.mainDevice !== null && !root.mainDevice.reachable) ? deviceNotReachableCard           :
                          (root.mainDevice !== null &&  root.mainDevice.paired)    ? deviceConnectedCard              :
                          (root.mainDevice !== null && !root.mainDevice.paired)    ? noDevicePairedCard               :
                          (KDEConnect.devices.length === 0)                                    ? noDevicesAvailableCard           :
                          null
      }

      Component {
        id: deviceConnectedCard

        Rectangle {
          Layout.fillWidth: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          Component.onCompleted: {
            root.contentPreferredHeight = headerBox.height + contentLayout.implicitHeight + (root.theme.marginL * 8)
          }

          Component.onDestruction: {
            root.contentPreferredHeight = 360 * root.theme.uiScaleRatio * Settings.data.ui.fontDefaultScale
          }

          ColumnLayout {
            id: contentLayout
            anchors {
              fill: parent
              margins: root.theme.marginL
            }
            spacing: root.theme.marginL

            RowLayout {
              NText {
                text: root.mainDevice.name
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
                  if (!targetId) return
                  for (const path of paths)
                    root.settingsConsumer?.shareFile(targetId, path)
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "device-mobile-search"
                tooltipText: pluginApi?.tr("panel.browse-device")
                onClicked: {
                  root.settingsConsumer?.browseFiles()
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "device-mobile-share"
                tooltipText: pluginApi?.tr("panel.send-file")
                onClicked: {
                  shareFilePicker.openForDevice(root.settingsConsumer?.mainDevice?.id)
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "radar"
                tooltipText: pluginApi?.tr("panel.find-device")
                onClicked: {
                  root.settingsConsumer?.triggerFindMyPhone()
                }
              }
            }

            // Device Status
            Loader {
              Layout.fillWidth: true
              Layout.fillHeight: true
              active: root.mainDevice !== null
              sourceComponent: deviceStatsWithPhone
            }

          }

          Component {
            id: deviceStatsWithPhone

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

                  onClicked: root.settingsConsumer?.wakeUpDevice()
                }
              }

              Item {
                width: root.theme.marginL
              }

              // Stats Grid
              GridLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                columns: 1
                rowSpacing: root.theme.marginL

                // Battery Section
                RowLayout {
                  spacing: root.theme.marginM

                  AtmoIcon {
                    icon: deviceData.getBatteryIcon(root.mainDevice.battery, root.mainDevice.charging)
                    pointSize: root.theme.fontSizeXXXL
                    applyUiScale: true
                    color: root.theme.mOnSurface
                  }

                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio

                    NText {
                      text: pluginApi?.tr("panel.card.battery")
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurface
                    }

                    NText {
                      text: root.mainDevice.battery < 0 ? pluginApi?.tr("panel.unknown") : (root.mainDevice.battery + "%")
                      pointSize: root.theme.fontSizeL
                      font.weight: root.theme.fontWeightMedium
                      color: root.theme.mOnSurface
                    }
                  }
                }

                // Network Type Section
                RowLayout {
                  spacing: root.theme.marginM

                  AtmoIcon {
                    icon: deviceData.getCellularTypeIcon(root.mainDevice.cellularNetworkType)
                    pointSize: root.theme.fontSizeXXXL
                    applyUiScale: true
                    color: root.theme.mOnSurface
                  }

                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio

                    NText {
                      text: pluginApi?.tr("panel.card.network")
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurface
                    }

                    NText {
                      text: root.mainDevice.cellularNetworkType || pluginApi?.tr("panel.unknown")
                      pointSize: root.theme.fontSizeL
                      font.weight: root.theme.fontWeightMedium
                      color: root.theme.mOnSurface
                    }
                  }
                }

                // Signal Strength Section
                RowLayout {
                  spacing: root.theme.marginM

                  AtmoIcon {
                    icon: deviceData.getCellularStrengthIcon(root.mainDevice.cellularNetworkStrength)
                    pointSize: root.theme.fontSizeXXXL
                    applyUiScale: true
                    color: root.theme.mOnSurface
                  }

                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio

                    NText {
                      text: pluginApi?.tr("panel.card.signal-strength")
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurface
                    }

                    NText {
                      text: deviceData.getSignalStrengthText(root.mainDevice.cellularNetworkStrength)
                      pointSize: root.theme.fontSizeL
                      font.weight: root.theme.fontWeightMedium
                      color: root.theme.mOnSurface
                    }
                  }
                }

                // Notifications Section
                RowLayout {
                  spacing: root.theme.marginM

                  AtmoIcon {
                    icon: "notification"
                    pointSize: root.theme.fontSizeXXXL
                    applyUiScale: true
                    color: root.theme.mOnSurface
                  }

                  ColumnLayout {
                    spacing: 2 * root.theme.uiScaleRatio

                    NText {
                      text: pluginApi?.tr("panel.card.notifications")
                      pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurface
                    }

                    NText {
                      text: root.mainDevice.notificationIds.length
                      pointSize: root.theme.fontSizeL
                      font.weight: root.theme.fontWeightMedium
                      color: root.theme.mOnSurface
                    }
                  }
                }

              }
            }
          }
        }
      }

      Component {
        id: noDevicePairedCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            anchors {
              fill: parent
              margins: root.theme.marginL
            }
            spacing: root.theme.marginL

            RowLayout {
              NText {
                text: root.mainDevice.name
                pointSize: root.theme.fontSizeXXL
                font.weight: root.theme.fontWeightBold
                color: root.theme.mOnSurface
                Layout.fillWidth: true
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.fillHeight: true
              color: "transparent"

              ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                NButton {
                  text: pluginApi?.tr("panel.pair")
                  Layout.alignment: Qt.AlignHCenter
                  enabled: !root.mainDevice.pairRequested
                  onClicked: {
                    root.settingsConsumer?.requestPairing()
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
                    opacity: root.mainDevice.pairRequested ? 1.0 : 0.0
                  }

                  NText {
                    text: root.mainDevice.verificationKey
                    Layout.alignment: Qt.AlignHCenter
                    pointSize: root.theme.fontSizeL
                    font.weight: root.theme.fontWeightBold
                    color: root.theme.mOnSurface
                    opacity: root.mainDevice.pairRequested ? 1.0 : 0.0
                  }
                }

                NBusyIndicator {
                  Layout.alignment: Qt.AlignHCenter
                  opacity: root.mainDevice.pairRequested ? 1.0 : 0.0
                  size: root.theme.baseWidgetSize * 0.5
                  running: root.mainDevice.pairRequested
                }
              }
            }
          }
        }
      }

      Component {
        id: noDevicesAvailableCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: emptyState
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: "device-mobile-off"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }

            Item {}

            NText {
              text: pluginApi?.tr("panel.kdeconnect-error.no-devices")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              wrapMode: Text.WordWrap
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }
      }

      Component {
        id: deviceNotReachableCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: emptyState
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: "device-mobile-off"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }

            Item {}

            NText {
              text: pluginApi?.tr("panel.kdeconnect-error.device-unavailable")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              wrapMode: Text.WordWrap
            }

            Item {

            }

            NButton {
              text: pluginApi?.tr("panel.unpair")
              Layout.alignment: Qt.AlignHCenter
              onClicked: {
                root.settingsConsumer?.unpairDevice()
              }
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }
      }


      Component {
        id: busctlNotFoundCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: emptyState
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: "exclamation-circle"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }

            Item {}

            NText {
              text: pluginApi?.tr("panel.busctl-error.unavailable-title")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            NText {
              text: pluginApi?.tr("panel.busctl-error.unavailable-desc")
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }
      }

      Component {
        id: kdeConnectDaemonNotRunningCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          ColumnLayout {
            id: emptyState
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: "exclamation-circle"
              pointSize: 48 * root.theme.uiScaleRatio
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }

            Item {}

            NText {
              text: pluginApi?.tr("panel.kdeconnect-error.unavailable-title")
              pointSize: root.theme.fontSizeL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            NText {
              text: pluginApi?.tr("panel.kdeconnect-error.unavailable-desc")
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignCenter
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }
      }

      Component {
        id: deviceSwitcherCard

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusM

          NScrollView{
            horizontalPolicy: ScrollBar.AlwaysOff
            verticalPolicy: ScrollBar.AsNeeded
            contentWidth: parent.width
            reserveScrollbarSpace: false
            gradientColor: root.theme.mSurface

            ColumnLayout {
              id: emptyState
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginM

              Repeater {
                model: KDEConnect.devices
                Layout.fillWidth: true

                NButton {
                  required property var modelData
                  text: modelData.name
                  Layout.fillWidth: true
                  backgroundColor: modelData.id === root.mainDevice?.id ? root.theme.mSecondary : root.theme.mPrimary

                  onClicked: {
                    root.settingsConsumer?.selectDevice(modelData.id, root.pluginApi);
                    deviceSwitcherOpen = false;

                  }
                }
              }

              Item {
                Layout.fillHeight: true
              }
            }
          }
        }
      }
    }
  }
}

// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Battery/BatteryPanel.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Hardware
import qs.Services.Networking
import qs.Services.Power
import qs.Widgets

Item {
  id: root

  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight
  readonly property real contentPreferredHeight: mainLayout.implicitHeight + theme.margin2L


  readonly property var settings: pluginApi.pluginSettings ?? ({})
  readonly property bool powerProfileAvailable: PowerProfileService.available
  readonly property bool showPowerProfiles: settings.showPowerProfiles ?? false
  readonly property bool showAtmospheraPerformance: settings.showAtmospheraPerformance ?? false

  // Quickshell PowerProfile::Enum (src/services/upower/powerprofiles.hpp):
  // PowerSaver = 0, Balanced = 1, Performance = 2, in slider order.
  property int profileIndex: PowerProfileService.profile
  readonly property bool isLowBattery: BatteryService.isLowBattery
  readonly property bool isCriticalBattery: BatteryService.isCriticalBattery
  readonly property var primaryDevice: BatteryService.primaryDevice

  Connections {
    target: PowerProfileService
    function onProfileChanged() {
      root.profileIndex = PowerProfileService.profile;
    }
  }

  ColumnLayout {
    id: mainLayout
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginM

    // HEADER
    NBox {
      Layout.fillWidth: true
      implicitHeight: headerRow.implicitHeight + root.theme.margin2M

      RowLayout {
        id: headerRow
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginM

        AtmoIcon {
          pointSize: root.theme.fontSizeXXL
          color: (BatteryService.isCharging(primaryDevice) || BatteryService.isCharged(primaryDevice)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(primaryDevice) || BatteryService.isLowBattery(primaryDevice)) ? root.theme.mError : root.theme.mOnSurface
          icon: BatteryService.getIcon(BatteryService.getPercentage(primaryDevice), BatteryService.isCharging(primaryDevice), BatteryService.isCharged(primaryDevice), BatteryService.isDeviceReady(primaryDevice))
        }

        ColumnLayout {
          spacing: root.theme.marginXXS
          Layout.fillWidth: true

          NText {
            text: I18n.tr("common.battery")
            pointSize: root.theme.fontSizeL
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            elide: Text.ElideRight
          }
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.close
          tooltipText: I18n.tr("common.close")
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: root.pluginApi.closePanel(root.screen)
        }
      }
    }

    // Charge level + health/time
    NBox {
      Layout.fillWidth: true
      implicitHeight: chargeLayout.implicitHeight + root.theme.margin2L
      visible: BatteryService.laptopBatteries.length > 0 || BatteryService.bluetoothBatteries.length > 0

      ColumnLayout {
        id: chargeLayout
        anchors.fill: parent
        anchors.margins: root.theme.marginL
        spacing: root.theme.marginL

        // Laptop batteries section
        Repeater {
          model: BatteryService.laptopBatteries
          delegate: ColumnLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: root.theme.marginS

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              ColumnLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS

                RowLayout {
                  Item {
                    id: batteryInfoItem
                    implicitWidth: batteryInfoRow.implicitWidth
                    implicitHeight: batteryInfoRow.implicitHeight

                    RowLayout {
                      id: batteryInfoRow
                      anchors.fill: parent

                      AtmoIcon {
                        icon: BatteryService.getIcon(BatteryService.getPercentage(modelData), BatteryService.isCharging(modelData), BatteryService.isCharged(modelData), BatteryService.isDeviceReady(modelData))
                        color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                      }

                      NText {
                        readonly property string dName: BatteryService.getDeviceName(modelData)
                        text: dName ? dName : I18n.tr("common.battery")
                        color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                        pointSize: root.theme.fontSizeS
                      }
                    }

                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      onEntered: {
                        if (modelData.healthSupported) {
                          root.pluginApi.showTooltip(batteryInfoItem, `${I18n.tr("battery.battery-health")}: ${Math.round(modelData.healthPercentage)}%`);
                        }
                      }
                      onExited: root.pluginApi.hideTooltip(batteryInfoItem)
                    }
                  }

                  Item {
                    Layout.fillWidth: true
                  }

                  NText {
                    text: BatteryService.getTimeRemainingText(modelData)
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurfaceVariant
                  }
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginS
                  Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(8 * root.theme.uiScaleRatio)
                    radius: Math.min(root.theme.radiusL, height / 2)
                    color: root.theme.mSurface

                    Rectangle {
                      anchors.verticalCenter: parent.verticalCenter
                      height: parent.height
                      radius: parent.radius
                      width: {
                        var p = BatteryService.getPercentage(modelData);
                        var ratio = Math.max(0, Math.min(1, p / 100));
                        return parent.width * ratio;
                      }
                      color: root.theme.mPrimary
                    }
                  }

                  NText {
                    Layout.preferredWidth: 40 * root.theme.uiScaleRatio
                    horizontalAlignment: Text.AlignRight
                    text: `${BatteryService.getPercentage(modelData)}%`
                    color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                    pointSize: root.theme.fontSizeS
                    font.weight: root.theme.fontWeightBold
                  }
                }
              }
            }
          }
        }

        NDivider {
          Layout.fillWidth: true
          visible: BatteryService.laptopBatteries.length > 0 && BatteryService.bluetoothBatteries.length > 0
        }

        // Other devices (Bluetooth) section
        Repeater {
          model: BatteryService.bluetoothBatteries
          delegate: ColumnLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: root.theme.marginS
            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              AtmoIcon {
                icon: BluetoothService.getDeviceIcon(modelData)
                color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
              }

              NText {
                readonly property string dName: BatteryService.getDeviceName(modelData)
                text: dName ? dName : I18n.tr("common.bluetooth")
                color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                pointSize: root.theme.fontSizeS
              }
            }
            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              Rectangle {
                Layout.fillWidth: true
                height: Math.round(8 * root.theme.uiScaleRatio)
                radius: Math.min(root.theme.radiusL, height / 2)
                color: root.theme.mSurface

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  height: parent.height
                  radius: parent.radius
                  width: {
                    var p = BatteryService.getPercentage(modelData);
                    var ratio = Math.max(0, Math.min(1, p / 100));
                    return parent.width * ratio;
                  }
                  color: root.theme.mPrimary
                }
              }

              NText {
                Layout.preferredWidth: 40 * root.theme.uiScaleRatio
                horizontalAlignment: Text.AlignRight
                text: `${BatteryService.getPercentage(modelData)}%`
                color: (BatteryService.isCharging(modelData) || BatteryService.isCharged(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                pointSize: root.theme.fontSizeS
                font.weight: root.theme.fontWeightBold
              }
            }
          }
        }
      }
    }

    NBox {
      Layout.fillWidth: true
      height: controlsLayout.implicitHeight + root.theme.margin2L
      visible: showPowerProfiles || showAtmospheraPerformance

      ColumnLayout {
        id: controlsLayout
        anchors.fill: parent
        anchors.margins: root.theme.marginL
        spacing: root.theme.marginM

        ColumnLayout {
          visible: powerProfileAvailable && showPowerProfiles

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            NText {
              text: I18n.tr("battery.power-profile")
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            NText {
              text: PowerProfileService.getName(profileIndex)
              color: root.theme.mOnSurfaceVariant
            }
          }

          NValueSlider {
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            from: 0
            to: 2
            stepSize: 1
            snapAlways: true
            heightRatio: 0.5
            value: profileIndex
            enabled: root.powerProfileAvailable
            onPressedChanged: (pressed, v) => {
              if (!pressed) {
                root.profileIndex = v;
                PowerProfileService.setProfile(v);
              }
            }
            onMoved: v => {
              profileIndex = v;
            }
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            AtmoIcon {
              icon: Icon.powersaver
              pointSize: root.theme.fontSizeS
              color: PowerProfileService.getIcon() === "powersaver" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }

            AtmoIcon {
              icon: Icon.balanced
              pointSize: root.theme.fontSizeS
              color: PowerProfileService.getIcon() === "balanced" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
            }

            AtmoIcon {
              icon: Icon.performance
              pointSize: root.theme.fontSizeS
              color: PowerProfileService.getIcon() === "performance" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }
          }
        }

        NDivider {
          Layout.fillWidth: true
          visible: showPowerProfiles && PowerProfileService.available && showAtmospheraPerformance
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: showAtmospheraPerformance

          NText {
            text: I18n.tr("toast.atmosphera-performance.label")
            pointSize: root.theme.fontSizeM
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
            Layout.fillWidth: true
          }

          AtmoIcon {
            icon: PowerProfileService.atmospheraPerformanceMode ? "rocket" : "rocket-off"
            pointSize: root.theme.fontSizeL
            color: PowerProfileService.atmospheraPerformanceMode ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
          }

          NToggle {
            checked: PowerProfileService.atmospheraPerformanceMode
            onToggled: checked => PowerProfileService.atmospheraPerformanceMode = checked
          }
        }
      }
    }
  }
}

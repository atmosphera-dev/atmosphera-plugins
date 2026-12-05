pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.Commons
import qs.Services.Hardware
import qs.Services.Networking
import qs.Services.Power
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var cfg: pluginApi?.pluginSettings || ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property var settingsClient: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property var monitor: settingsClient?.observation
  readonly property string deviceNativePath: cfg.deviceNativePath ?? defaults.deviceNativePath ?? "__default__"
  readonly property var selectedDevice: monitor?.selectedDevice ?? null
  readonly property var primaryDevice: selectedDevice
  readonly property bool showPowerProfiles: cfg.showPowerProfiles ?? defaults.showPowerProfiles ?? false
  readonly property bool showNoctaliaPerformance: cfg.showNoctaliaPerformance ?? defaults.showNoctaliaPerformance ?? false
  readonly property bool powerProfileAvailable: PowerProfileService.available
  readonly property var powerProfiles: [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
  readonly property bool profilesAvailable: PowerProfileService.available
  readonly property int refreshIntervalSeconds: Math.max(1, cfg.refreshIntervalSeconds ?? defaults.refreshIntervalSeconds ?? 5)
  property int profileIndex: profileToIndex(PowerProfileService.profile)
  property int refreshNonce: 0

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 500 * root.theme.uiScaleRatio

  anchors.fill: parent

  Connections {
    target: PowerProfileService
    function onProfileChanged() {
      root.profileIndex = root.profileToIndex(PowerProfileService.profile);
    }
  }

  Timer {
    interval: root.refreshIntervalSeconds * 1000
    repeat: true
    running: true
    onTriggered: root.refreshNonce++
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: mainLayout
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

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
            color: (BatteryService.isCharging(root.primaryDevice) || BatteryService.isPluggedIn(root.primaryDevice)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(root.primaryDevice) || BatteryService.isLowBattery(root.primaryDevice)) ? root.theme.mError : root.theme.mOnSurface
            icon: BatteryService.getIcon(BatteryService.getPercentage(root.primaryDevice), BatteryService.isCharging(root.primaryDevice), BatteryService.isPluggedIn(root.primaryDevice), BatteryService.isDeviceReady(root.primaryDevice))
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

            NText {
              text: statusText(root.primaryDevice)
              pointSize: root.theme.fontSizeS
              color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
              elide: Text.ElideRight
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "settings"
            tooltipText: pluginApi?.tr("menu.settings")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: root.pluginApi?.openSettings(root)
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "close"
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: {
              if (pluginApi) {
                pluginApi.closePanel(pluginApi.panelOpenScreen);
              }
            }
          }
        }
      }

      NBox {
        Layout.fillWidth: true
        implicitHeight: detailsLayout.implicitHeight + root.theme.margin2L

        ColumnLayout {
          id: detailsLayout
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginM

          Repeater {
            model: detailRows(root.primaryDevice, root.monitor ? root.monitor.refreshNonce : root.refreshNonce)

            delegate: RowLayout {
              required property var modelData
              Layout.fillWidth: true
              spacing: root.theme.marginM

              NText {
                Layout.preferredWidth: 150 * root.theme.uiScaleRatio
                text: modelData.label
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                elide: Text.ElideRight
              }

              NText {
                Layout.fillWidth: true
                text: modelData.value
                pointSize: root.theme.fontSizeS
                font.weight: root.theme.fontWeightBold
                color: root.theme.mOnSurface
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
              }
            }
          }
        }
      }

      NBox {
        Layout.fillWidth: true
        implicitHeight: chargeLayout.implicitHeight + root.theme.margin2L
        visible: BatteryService.laptopBatteries.length > 0 || BatteryService.bluetoothBatteries.length > 0

        ColumnLayout {
          id: chargeLayout
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginL

          Repeater {
            model: BatteryService.laptopBatteries
            delegate: ColumnLayout {
              required property var modelData
              Layout.fillWidth: true
              spacing: root.theme.marginS

              RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS

                AtmoIcon {
                  icon: BatteryService.getIcon(BatteryService.getPercentage(modelData), BatteryService.isCharging(modelData), BatteryService.isPluggedIn(modelData), BatteryService.isDeviceReady(modelData))
                  color: (BatteryService.isCharging(modelData) || BatteryService.isPluggedIn(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                }

                NText {
                  readonly property string dName: BatteryService.getDeviceName(modelData)
                  text: dName ? dName : I18n.tr("common.battery")
                  color: (BatteryService.isCharging(modelData) || BatteryService.isPluggedIn(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                  pointSize: root.theme.fontSizeS
                  Layout.fillWidth: true
                  elide: Text.ElideRight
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
                    width: parent.width * Math.max(0, Math.min(1, BatteryService.getPercentage(modelData) / 100))
                    color: root.theme.mPrimary
                  }
                }

                NText {
                  Layout.preferredWidth: 40 * root.theme.uiScaleRatio
                  horizontalAlignment: Text.AlignRight
                  text: `${BatteryService.getPercentage(modelData)}%`
                  color: (BatteryService.isCharging(modelData) || BatteryService.isPluggedIn(modelData)) ? root.theme.mPrimary : (BatteryService.isCriticalBattery(modelData) || BatteryService.isLowBattery(modelData)) ? root.theme.mError : root.theme.mOnSurface
                  pointSize: root.theme.fontSizeS
                  font.weight: root.theme.fontWeightBold
                }
              }
            }
          }

          NDivider {
            Layout.fillWidth: true
            visible: BatteryService.laptopBatteries.length > 0 && BatteryService.bluetoothBatteries.length > 0
          }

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
                  color: root.theme.mOnSurface
                }

                NText {
                  readonly property string dName: BatteryService.getDeviceName(modelData)
                  text: dName ? dName : I18n.tr("common.bluetooth")
                  pointSize: root.theme.fontSizeS
                  color: root.theme.mOnSurface
                  Layout.fillWidth: true
                  elide: Text.ElideRight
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
                    width: parent.width * Math.max(0, Math.min(1, BatteryService.getPercentage(modelData) / 100))
                    color: root.theme.mPrimary
                  }
                }

                NText {
                  Layout.preferredWidth: 40 * root.theme.uiScaleRatio
                  horizontalAlignment: Text.AlignRight
                  text: `${BatteryService.getPercentage(modelData)}%`
                  color: root.theme.mPrimary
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
        visible: root.showPowerProfiles || root.showNoctaliaPerformance

        ColumnLayout {
          id: controlsLayout
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginM

          ColumnLayout {
            visible: root.powerProfileAvailable && root.showPowerProfiles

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
                text: PowerProfileService.getName(root.profileIndex)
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
              value: root.profileIndex
              enabled: root.profilesAvailable
              onPressedChanged: (pressed, v) => {
                if (!pressed) {
                  setProfileByIndex(v);
                }
              }
              onMoved: v => {
                root.profileIndex = v;
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              AtmoIcon {
                icon: "powersaver"
                pointSize: root.theme.fontSizeS
                color: PowerProfileService.getIcon() === "powersaver" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
              }

              AtmoIcon {
                icon: "balanced"
                pointSize: root.theme.fontSizeS
                color: PowerProfileService.getIcon() === "balanced" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                Layout.fillWidth: true
              }

              AtmoIcon {
                icon: "performance"
                pointSize: root.theme.fontSizeS
                color: PowerProfileService.getIcon() === "performance" ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
              }
            }
          }

          NDivider {
            Layout.fillWidth: true
            visible: root.showPowerProfiles && PowerProfileService.available && root.showNoctaliaPerformance
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS
            visible: root.showNoctaliaPerformance

            NText {
              text: I18n.tr("toast.noctalia-performance.label")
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

  function profileToIndex(p) {
    return powerProfiles.indexOf(p) ?? 1;
  }

  function indexToProfile(idx) {
    return powerProfiles[idx] ?? PowerProfile.Balanced;
  }

  function setProfileByIndex(idx) {
    var prof = indexToProfile(idx);
    root.profileIndex = idx;
    PowerProfileService.setProfile(prof);
  }

  function detailRows(device, tick) {
    return [
      {
        "label": pluginApi?.tr("panel.status"),
        "value": statusText(device)
      },
      {
        "label": powerLabel(device),
        "value": formatPower(device, false, true)
      },
      {
        "label": timeLabel(device),
        "value": formatRemainingTime(device, true)
      },
      {
        "label": pluginApi?.tr("panel.batteryLevel"),
        "value": BatteryService.isDeviceReady(device) ? `${BatteryService.getPercentage(device)}%` : pluginApi?.tr("common.unavailable")
      },
      {
        "label": pluginApi?.tr("panel.batteryHealth"),
        "value": healthText(device)
      },
      {
        "label": pluginApi?.tr("panel.powerProfile"),
        "value": powerProfileText()
      }
    ];
  }

  function statusText(device) {
    return root.monitor?.statusText() ?? pluginApi?.tr("status.noBattery");
  }

  function formatPower(device, compact, showUnavailable) {
    return root.monitor?.formatPower(compact, showUnavailable) ?? (showUnavailable ? pluginApi?.tr("common.unavailable") : "");
  }

  function formatRemainingTime(device, showUnavailable) {
    return root.monitor?.formatRelevantTime(showUnavailable) ?? (showUnavailable ? pluginApi?.tr("common.unavailable") : "");
  }

  function healthText(device) {
    return root.monitor?.healthText() ?? pluginApi?.tr("common.unavailable");
  }

  function powerLabel(device) {
    if (root.monitor && root.monitor.sysfsOk) {
      return root.monitor.isChargingHardware ? pluginApi?.tr("panel.chargingPower") : pluginApi?.tr("panel.currentPower");
    }

    return BatteryService.isCharging(device) ? pluginApi?.tr("panel.chargingPower") : pluginApi?.tr("panel.currentPower");
  }

  function timeLabel(device) {
    if (root.monitor && root.monitor.sysfsOk) {
      return root.monitor.isChargingHardware ? pluginApi?.tr("panel.timeUntilFull") : pluginApi?.tr("panel.remainingTime");
    }

    return BatteryService.isCharging(device) ? pluginApi?.tr("panel.timeUntilFull") : pluginApi?.tr("panel.remainingTime");
  }

  function powerProfileText() {
    if (!PowerProfileService.available) {
      return pluginApi?.tr("profile.unavailable");
    }

    switch (PowerProfileService.getIcon()) {
    case "powersaver":
      return pluginApi?.tr("profile.powerSaver");
    case "performance":
      return pluginApi?.tr("profile.performance");
    case "balanced":
      return pluginApi?.tr("profile.balanced");
    default:
      return pluginApi?.tr("profile.unknown");
    }
  }
}

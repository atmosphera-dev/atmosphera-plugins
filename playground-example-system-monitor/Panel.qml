// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/SystemStats/SystemStatsPanel.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.System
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
  readonly property real contentPreferredHeight: mainColumn.implicitHeight + theme.margin2L
  readonly property real cardHeight: 90 * root.theme.uiScaleRatio

  readonly property string diskPath: pluginApi.pluginSettings?.diskPath ?? "/"

  property string samplingId: ""
  Component.onCompleted: {
    samplingId = "playground-example-system-monitor-panel:" + String(root);
    SystemStatService.registerComponent(samplingId);
  }
  Component.onDestruction: {
    if (samplingId)
      SystemStatService.unregisterComponent(samplingId);
  }

  ColumnLayout {
    id: mainColumn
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
          icon: Icon.systemStats
          pointSize: root.theme.fontSizeXXL
          color: root.theme.mPrimary
        }

        NText {
          text: I18n.tr("system-monitor.title")
          pointSize: root.theme.fontSizeL
          font.weight: root.theme.fontWeightBold
          color: root.theme.mOnSurface
          Layout.fillWidth: true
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

    // CPU Card (dual-line: usage % + temperature °C)
    NBox {
      Layout.fillWidth: true
      Layout.preferredHeight: root.cardHeight

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        anchors.bottomMargin: root.theme.radiusM * 0.5
        spacing: root.theme.marginXS

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          AtmoIcon {
            icon: Icon.cpuUsage
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
          }

          NText {
            text: `${Math.round(SystemStatService.cpuUsage)}% (${SystemStatService.cpuFreq.replace(/[^0-9.]/g, "")} GHz)`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
            font.family: Settings.data.ui.fontFixed
          }

          AtmoIcon {
            icon: Icon.cpuTemperature
            pointSize: root.theme.fontSizeXS
            color: root.theme.mSecondary
          }

          NText {
            text: `${Math.round(SystemStatService.cpuTemp)}°C`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mSecondary
            font.family: Settings.data.ui.fontFixed
            Layout.rightMargin: root.theme.marginS
          }

          Item {
            Layout.fillWidth: true
          }

          NText {
            text: I18n.tr("system-monitor.cpu-usage")
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        NGraph {
          Layout.fillWidth: true
          Layout.fillHeight: true
          values: SystemStatService.cpuHistory
          values2: SystemStatService.cpuTempHistory
          minValue: 0
          maxValue: 100
          minValue2: Math.max(SystemStatService.cpuTempHistoryMin - 5, 0)
          maxValue2: Math.max(SystemStatService.cpuTempHistoryMax + 5, 1)
          color: root.theme.mPrimary
          color2: root.theme.mSecondary
          strokeWidth: Math.max(1, root.theme.uiScaleRatio)
          fill: true
          fillOpacity: 0.15
          updateInterval: SystemStatService.cpuUsageIntervalMs
        }
      }
    }

    // Memory Card (single-line + optional swap indicator)
    NBox {
      Layout.fillWidth: true
      Layout.preferredHeight: root.cardHeight

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        anchors.bottomMargin: root.theme.radiusM * 0.5
        spacing: root.theme.marginXS

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          AtmoIcon {
            icon: Icon.systemMemory
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
          }

          NText {
            text: `${Math.round(SystemStatService.memPercent)}% (${(SystemStatService.memGb).toFixed(1)} GiB)`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
            font.family: Settings.data.ui.fontFixed
          }

          Item {
            Layout.fillWidth: true
          }

          NText {
            text: I18n.tr("common.memory")
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        NGraph {
          Layout.fillWidth: true
          Layout.fillHeight: true
          values: SystemStatService.memHistory
          minValue: 0
          maxValue: 100
          color: root.theme.mPrimary
          strokeWidth: Math.max(1, root.theme.uiScaleRatio)
          fill: true
          fillOpacity: 0.15
          updateInterval: SystemStatService.memIntervalMs
        }
      }
    }

    // Network Card (dual-line: RX + TX speeds)
    NBox {
      Layout.fillWidth: true
      Layout.preferredHeight: root.cardHeight

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginS
        anchors.bottomMargin: root.theme.radiusM * 0.5
        spacing: root.theme.marginXS

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          AtmoIcon {
            icon: Icon.networkDownload
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
          }

          NText {
            text: SystemStatService.formatSpeed(SystemStatService.rxSpeed).replace(/([0-9.]+)([A-Za-z]+)/, "$1 $2") + "/s"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mPrimary
            font.family: Settings.data.ui.fontFixed
            Layout.rightMargin: root.theme.marginS
          }

          AtmoIcon {
            icon: Icon.networkUpload
            pointSize: root.theme.fontSizeXS
            color: root.theme.mSecondary
          }

          NText {
            text: SystemStatService.formatSpeed(SystemStatService.txSpeed).replace(/([0-9.]+)([A-Za-z]+)/, "$1 $2") + "/s"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mSecondary
            font.family: Settings.data.ui.fontFixed
          }

          Item {
            Layout.fillWidth: true
          }

          NText {
            text: I18n.tr("common.network")
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }
        }

        NGraph {
          Layout.fillWidth: true
          Layout.fillHeight: true
          values: SystemStatService.rxSpeedHistory
          values2: SystemStatService.txSpeedHistory
          minValue: 0
          maxValue: SystemStatService.rxMaxSpeed
          minValue2: 0
          maxValue2: SystemStatService.txMaxSpeed
          color: root.theme.mPrimary
          color2: root.theme.mSecondary
          strokeWidth: Math.max(1, root.theme.uiScaleRatio)
          fill: true
          fillOpacity: 0.15
          updateInterval: SystemStatService.networkIntervalMs
          animateScale: true
        }
      }
    }

    // Detailed Stats section
    NBox {
      Layout.fillWidth: true
      implicitHeight: detailsColumn.implicitHeight + root.theme.margin2M

      ColumnLayout {
        id: detailsColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginXS

        // Load Average
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: SystemStatService.nproc > 0

          AtmoIcon {
            icon: Icon.cpuUsage
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("system-monitor.load-average") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: `${SystemStatService.loadAvg1.toFixed(2)} • ${SystemStatService.loadAvg5.toFixed(2)} • ${SystemStatService.loadAvg15.toFixed(2)}`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
          }
        }

        // GPU Temperature (only if available)
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: SystemStatService.gpuAvailable

          AtmoIcon {
            icon: Icon.gpuTemperature
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("system-monitor.gpu-temp") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: `${Math.round(SystemStatService.gpuTemp)}°C`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
          }
        }

        // Hottest CPU core (coretemp per-core readings)
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: SystemStatService.hottestCoreTemp > 0

          AtmoIcon {
            icon: Icon.cpuTemperature
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("system-monitor.cpu-hottest-core") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: `${SystemStatService.hottestCoreTemp}°C`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
          }
        }

        // Fan speed
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: SystemStatService.fanRpm > 0

          AtmoIcon {
            icon: Icon.fan
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("system-monitor.fan-speed") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: `${SystemStatService.fanRpm} RPM`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
          }
        }

        // Extra sensors (DDR, EC, NVMe, etc.) — skip CPU/GPU, shown above
        Repeater {
          model: SystemStatService.sensors.filter(s => s.temp > 0 && s.chip !== "coretemp" && s.chip !== "amdgpu" && s.chip !== "xe")

          delegate: RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS
            required property var modelData

            AtmoIcon {
              icon: Icon.cpuTemperature
              pointSize: root.theme.fontSizeM
              color: root.theme.mPrimary
            }

            NText {
              text: (modelData.label || modelData.chip) + ":"
              pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
              elide: Text.ElideRight
            }

            NText {
              text: `${modelData.temp}°C` + (modelData.crit > 0 ? ` / ${modelData.crit}°C` : "")
              pointSize: root.theme.fontSizeXS
              color: modelData.crit > 0 && modelData.temp >= modelData.crit - Settings.data.hardwareHealth.warnOffsetC ? root.theme.mError : root.theme.mOnSurface
              horizontalAlignment: Text.AlignRight
            }
          }
        }

        // Disk usage
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS

          AtmoIcon {
            icon: Icon.systemStorage
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("system-monitor.disk") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: {
              const usedGb = SystemStatService.diskUsedGb[root.diskPath] || 0;
              const sizeGb = SystemStatService.diskSizeGb[root.diskPath] || 0;
              const percent = SystemStatService.diskPercents[root.diskPath] || 0;
              return `${percent}% (${usedGb.toFixed(1)} / ${sizeGb.toFixed(1)} GB)`;
            }
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideMiddle
          }
        }

        // Swap details (only visible if swap is enabled)
        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginS
          visible: SystemStatService.swapTotalGb > 0

          AtmoIcon {
            icon: Icon.systemSwap
            pointSize: root.theme.fontSizeM
            color: root.theme.mPrimary
          }

          NText {
            text: I18n.tr("bar.system-monitor.swap-usage-label") + ":"
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
          }

          NText {
            text: `${(SystemStatService.swapGb).toFixed(1)} / ${(SystemStatService.swapTotalGb).toFixed(1)} GiB`
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
          }
        }
      }
    }
  }
}

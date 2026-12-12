// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Cards/SystemMonitorCard.qml.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.System
import qs.Widgets

// Unified system card: monitors CPU, temp, memory, disk
NBox {
  id: root
  required property var pluginApi
  readonly property var theme: pluginApi.theme

  property string samplingId: ""
  Component.onCompleted: {
    samplingId = "playground-example-system-monitor-card:" + String(root);
    SystemStatService.registerComponent(samplingId);
  }
  Component.onDestruction: {
    if (samplingId)
      SystemStatService.unregisterComponent(samplingId);
  }

  readonly property string diskPath: Settings.data.controlCenter.diskPath || "/"
  readonly property real contentScale: 0.95 * root.theme.uiScaleRatio

  Item {
    id: content
    anchors.fill: parent
    anchors.margins: root.theme.marginS

    Column {
      anchors.fill: parent

      Item {
        width: parent.width
        height: parent.height / 4

        NCircleStat {
          tooltipApi: root.pluginApi
          anchors.centerIn: parent
          ratio: SystemStatService.cpuUsage / 100
          icon: Icon.cpuUsage
          contentScale: root.contentScale
          fillColor: SystemStatService.cpuColor
          tooltipText: I18n.tr("system-monitor.cpu-usage") + `: ${Math.round(SystemStatService.cpuUsage)}%`
        }
      }

      Item {
        width: parent.width
        height: parent.height / 4

        NCircleStat {
          tooltipApi: root.pluginApi
          anchors.centerIn: parent
          ratio: SystemStatService.cpuTemp / 100
          suffix: "°C"
          icon: Icon.cpuTemperature
          contentScale: root.contentScale
          fillColor: SystemStatService.tempColor
          tooltipText: I18n.tr("system-monitor.cpu-temp") + `: ${Math.round(SystemStatService.cpuTemp)}°C`
        }
      }

      Item {
        width: parent.width
        height: parent.height / 4

        NCircleStat {
          tooltipApi: root.pluginApi
          anchors.centerIn: parent
          ratio: SystemStatService.memPercent / 100
          icon: Icon.systemMemory
          contentScale: root.contentScale
          fillColor: SystemStatService.memColor
          tooltipText: I18n.tr("common.memory") + `: ${Math.round(SystemStatService.memPercent)}%`
        }
      }

      Item {
        width: parent.width
        height: parent.height / 4

        NCircleStat {
          tooltipApi: root.pluginApi
          anchors.centerIn: parent
          ratio: (SystemStatService.diskPercents[root.diskPath] ?? 0) / 100
          icon: Icon.systemStorage
          contentScale: root.contentScale
          fillColor: SystemStatService.getDiskColor(root.diskPath)
          tooltipText: I18n.tr("system-monitor.disk") + `: ${SystemStatService.diskPercents[root.diskPath] || 0}%\n${root.diskPath}`
        }
      }
    }
  }
}

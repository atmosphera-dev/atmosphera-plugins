// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Settings/DesktopWidgets/WidgetSettings/SystemStatSettings.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

ColumnLayout {
  id: root
  spacing: root.theme.marginM
  width: 700

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  property var widgetSettings: null
  readonly property var widgetData: widgetSettings?.data ?? ({})
  readonly property var widgetMetadata: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  signal settingsChanged(var settings)

  property string valueStatType: widgetData.statType !== undefined ? widgetData.statType : widgetMetadata.statType
  property string valueDiskPath: widgetData.diskPath !== undefined ? widgetData.diskPath : widgetMetadata.diskPath
  property bool valueShowBackground: widgetData.showBackground !== undefined ? widgetData.showBackground : widgetMetadata.showBackground
  property bool valueRoundedCorners: widgetData.roundedCorners !== undefined ? widgetData.roundedCorners : widgetMetadata.roundedCorners
  property string valueLayout: widgetData.layout !== undefined ? widgetData.layout : widgetMetadata.layout

  function saveSettings(fields) {
    if (fields)
      settingsChanged(fields);
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("panels.desktop-widgets.system-stat-stat-type-label")
    description: I18n.tr("panels.desktop-widgets.system-stat-stat-type-description")
    currentKey: valueStatType
    minimumWidth: 260 * root.theme.uiScaleRatio
    model: {
      let items = [
            {
              "key": "CPU",
              "name": I18n.tr("system-monitor.cpu-usage")
            },
            {
              "key": "Memory",
              "name": I18n.tr("common.memory")
            },
            {
              "key": "Network",
              "name": I18n.tr("bar.system-monitor.network-traffic-label")
            },
            {
              "key": "Disk",
              "name": I18n.tr("system-monitor.disk")
            }
          ];
      if (Settings.data.systemMonitor.enableDgpuMonitoring)
        items.push({
                     "key": "GPU",
                     "name": I18n.tr("panels.system-monitor.gpu-section-label")
                   });
      return items;
    }
    onSelected: key => {
      valueStatType = key;
      saveSettings({statType: valueStatType});
    }
    defaultValue: widgetMetadata.statType
  }

  NComboBox {
    Layout.fillWidth: true
    visible: valueStatType === "Disk"
    label: I18n.tr("bar.system-monitor.disk-path-label")
    description: I18n.tr("bar.system-monitor.disk-path-description")
    model: {
      const paths = Object.keys(SystemStatService.diskPercents).sort();
      return paths.map(path => ({
        key: path,
        name: path
      }));
    }
      currentKey: valueDiskPath
      onSelected: key => {
      valueDiskPath = key;
      saveSettings({diskPath: valueDiskPath});
    }
      defaultValue: widgetMetadata.diskPath
    }

      NDivider {
      Layout.fillWidth: true
    }

      NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.desktop-widgets.system-stat-show-background-label")
      description: I18n.tr("panels.desktop-widgets.system-stat-show-background-description")
      checked: valueShowBackground
      onToggled: checked => {
      valueShowBackground = checked;
      saveSettings({showBackground: valueShowBackground});
    }
      defaultValue: widgetMetadata.showBackground
    }

      NToggle {
      Layout.fillWidth: true
      visible: valueShowBackground
      label: I18n.tr("panels.desktop-widgets.system-stat-rounded-corners-label")
      description: I18n.tr("panels.desktop-widgets.system-stat-rounded-corners-description")
      checked: valueRoundedCorners
      onToggled: checked => {
      valueRoundedCorners = checked;
      saveSettings({roundedCorners: valueRoundedCorners});
    }
      defaultValue: widgetMetadata.roundedCorners
    }

      NDivider {
      Layout.fillWidth: true
    }

      NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.desktop-widgets.system-stat-layout-label")
      description: I18n.tr("panels.desktop-widgets.system-stat-layout-description")
      currentKey: valueLayout
      minimumWidth: 260 * root.theme.uiScaleRatio
      model: [
      {
      "key": "side",
      "name": I18n.tr("panels.desktop-widgets.system-stat-layout-side")
    },
      {
      "key": "bottom",
      "name": I18n.tr("panels.desktop-widgets.system-stat-layout-bottom")
    }
      ]
      onSelected: key => {
      valueLayout = key;
      saveSettings({layout: valueLayout});
    }
      defaultValue: widgetMetadata.layout
    }
    }

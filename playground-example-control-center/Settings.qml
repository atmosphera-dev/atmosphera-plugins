// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Portals
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root
  spacing: root.theme.marginM

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  readonly property var widgetData: pluginApi.pluginSettings ?? ({})
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings


  // Local state
  property string valueIcon: widgetData.icon !== undefined ? widgetData.icon : widgetMetadata.icon
  property bool valueUseDistroLogo: widgetData.useDistroLogo !== undefined ? widgetData.useDistroLogo : widgetMetadata.useDistroLogo
  property string valueCustomIconPath: widgetData.customIconPath !== undefined ? widgetData.customIconPath : widgetMetadata.customIconPath
  property bool valueEnableColorization: widgetData.enableColorization !== undefined ? widgetData.enableColorization : widgetMetadata.enableColorization
  property string valueColorizeSystemIcon: widgetData.colorizeSystemIcon !== undefined ? widgetData.colorizeSystemIcon : widgetMetadata.colorizeSystemIcon

  function saveSettings(fields) {
    if (fields) {
      for (const key of Object.keys(fields))
        pluginApi.field(key)?.set(fields[key]);
    }
  }

  NToggle {
    label: I18n.tr("bar.control-center.use-distro-logo-label")
    description: I18n.tr("bar.control-center.use-distro-logo-description")
    checked: valueUseDistroLogo
    onToggled: checked => {
      valueUseDistroLogo = checked;
      saveSettings({useDistroLogo: valueUseDistroLogo});
    }
    defaultValue: widgetMetadata.useDistroLogo
  }

  NToggle {
    label: I18n.tr("bar.custom-button.enable-colorization-label")
    description: I18n.tr("bar.control-center.enable-colorization-description")
    checked: valueEnableColorization
    onToggled: checked => {
      valueEnableColorization = checked;
      saveSettings({enableColorization: valueEnableColorization});
    }
    defaultValue: widgetMetadata.enableColorization
  }

  NColorChoice {
    visible: valueEnableColorization
    label: I18n.tr("common.select-icon-color")
    description: I18n.tr("bar.control-center.color-selection-description")
    currentKey: valueColorizeSystemIcon
    onSelected: function (key) {
      valueColorizeSystemIcon = key;
      saveSettings({colorizeSystemIcon: valueColorizeSystemIcon});
    }
    defaultValue: widgetMetadata.colorizeSystemIcon
  }

  RowLayout {
    spacing: root.theme.marginM

    NLabel {
      label: I18n.tr("common.icon")
      description: I18n.tr("bar.control-center.icon-description")
    }

    NImageRounded {
      Layout.preferredWidth: root.theme.fontSizeXL * 2
      Layout.preferredHeight: root.theme.fontSizeXL * 2
      Layout.alignment: Qt.AlignVCenter
      radius: Math.min(root.theme.radiusL, Layout.preferredWidth / 2)
      imagePath: valueCustomIconPath
      visible: valueCustomIconPath !== "" && !valueUseDistroLogo
    }

    AtmoIcon {
      Layout.alignment: Qt.AlignVCenter
      icon: valueIcon
      pointSize: root.theme.fontSizeXXL * 1.5
      visible: valueIcon !== "" && valueCustomIconPath === "" && !valueUseDistroLogo
    }
  }

  RowLayout {
    spacing: root.theme.marginM
    NButton {
      enabled: !valueUseDistroLogo
      text: I18n.tr("bar.control-center.browse-library")
      onClicked: iconPicker.open()
    }

    NButton {
      enabled: !valueUseDistroLogo
      text: I18n.tr("bar.control-center.browse-file")
      onClicked: imagePicker.openFilePicker()
    }
  }

  AtmoIconPicker {
    id: iconPicker
    initialIcon: valueIcon
    onIconSelected: iconName => {
      valueIcon = iconName;
      valueCustomIconPath = "";
      saveSettings({icon: valueIcon, customIconPath: valueCustomIconPath});
    }
  }

  PortalFilePicker {
    id: imagePicker
    title: I18n.tr("bar.control-center.select-custom-icon")
    selectionMode: "files"
    nameFilters: ImageCacheService.basicImageFilters.concat(["*.svg"])
    initialPath: Quickshell.env("HOME")
    onAccepted: paths => {
      if (paths.length > 0) {
        valueCustomIconPath = paths[0]; // Use first selected file
        saveSettings({customIconPath: valueCustomIconPath});
      }
    }
  }
}

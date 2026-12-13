import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  spacing: pluginApi.theme.marginM

  required property var pluginApi
  readonly property var widgetMetadata: pluginApi.manifest.metadata.defaultSettings
  readonly property bool isVerticalBar: pluginApi.globalBarEdge === "left" || pluginApi.globalBarEdge === "right"
  readonly property bool valueShowTitle: !isVerticalBar && pluginApi.field("showTitle").value

  NPluginSettingsField {
    id: hideModeRow
    field: root.pluginApi.field("hideMode")

    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.hide-mode-label")
      description: I18n.tr("bar.taskbar.hide-mode-description")
      model: [
        {
          "key": "visible",
          "name": I18n.tr("hide-modes.visible")
        },
        {
          "key": "hidden",
          "name": I18n.tr("hide-modes.hidden")
        },
        {
          "key": "transparent",
          "name": I18n.tr("hide-modes.transparent")
        }
      ]
      currentKey: hideModeRow.field.value
      onSelected: key => hideModeRow.field.set(key)
    }
  }

  NPluginSettingsField {
    id: onlySameOutputRow
    field: root.pluginApi.field("onlySameOutput")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.only-same-monitor-label")
      description: I18n.tr("bar.taskbar.only-same-monitor-description")
      checked: onlySameOutputRow.field.value
      onToggled: checked => onlySameOutputRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: onlyActiveWorkspacesRow
    field: root.pluginApi.field("onlyActiveWorkspaces")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.only-active-workspaces-label")
      description: I18n.tr("bar.taskbar.only-active-workspaces-description")
      checked: onlyActiveWorkspacesRow.field.value
      onToggled: checked => onlyActiveWorkspacesRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: colorizeIconsRow
    field: root.pluginApi.field("colorizeIcons")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.tray.colorize-icons-label")
      description: I18n.tr("bar.taskbar.colorize-icons-description")
      checked: colorizeIconsRow.field.value
      onToggled: checked => colorizeIconsRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: showPinnedAppsRow
    field: root.pluginApi.field("showPinnedApps")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.show-pinned-apps-label")
      description: I18n.tr("bar.taskbar.show-pinned-apps-description")
      checked: showPinnedAppsRow.field.value
      onToggled: checked => showPinnedAppsRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: iconScaleRow
    field: root.pluginApi.field("iconScale")

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.icon-scale-label")
      description: I18n.tr("bar.taskbar.icon-scale-description")
      from: 0.5
      to: 1
      stepSize: 0.01
      value: iconScaleRow.field.value
      onMoved: value => iconScaleRow.field.set(value)
      text: Math.round(value * 100) + "%"
    }
  }

  NPluginSettingsField {
    id: showTitleRow
    field: root.pluginApi.field("showTitle")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.show-title-label")
      description: isVerticalBar ? I18n.tr("bar.taskbar.show-title-description-disabled") : I18n.tr("bar.taskbar.show-title-description")
      checked: root.valueShowTitle
      onToggled: checked => showTitleRow.field.set(checked)
      enabled: !isVerticalBar
    }
  }

  NPluginSettingsField {
    id: titleWidthRow
    field: root.pluginApi.field("titleWidth")
    visible: root.valueShowTitle && !isVerticalBar

    NTextInput {
      id: titleWidthInput
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.title-width-label")
      description: I18n.tr("bar.taskbar.title-width-description")
      text: String(titleWidthRow.field.value)
      placeholderText: I18n.tr("placeholders.enter-width-pixels")
      onEditCommitted: titleWidthRow.field.set(parseInt(text) || root.widgetMetadata.titleWidth)
    }
  }

  NPluginSettingsField {
    id: smartWidthRow
    field: root.pluginApi.field("smartWidth")
    visible: !isVerticalBar && root.valueShowTitle

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.smart-width-label")
      description: I18n.tr("bar.taskbar.smart-width-description")
      checked: smartWidthRow.field.value
      onToggled: checked => smartWidthRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: maxTaskbarWidthRow
    field: root.pluginApi.field("maxTaskbarWidth")
    visible: root.pluginApi.field("smartWidth").value && root.valueShowTitle

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.max-width-label")
      description: I18n.tr("bar.taskbar.max-width-description")
      from: 10
      to: 100
      stepSize: 5
      value: maxTaskbarWidthRow.field.value
      onMoved: value => maxTaskbarWidthRow.field.set(Math.round(value))
      text: Math.round(value) + "%"
    }
  }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  spacing: root.pluginApi.theme.marginM

  required property var pluginApi
  readonly property var labelModeField: pluginApi.field("labelMode")
  readonly property var showApplicationsField: pluginApi.field("showApplications")

  function saveSettings() {
    characterCountInput.commitEdit();
  }

  NPluginSettingsField {
    id: labelModeRow
    field: root.pluginApi.field("labelMode")

    NComboBox {
      Layout.fillWidth: true
      id: labelModeCombo
      label: I18n.tr("bar.workspace.label-mode-label")
      description: I18n.tr("bar.workspace.label-mode-description")
      model: [
        {
          "key": "none",
          "name": I18n.tr("common.none")
        },
        {
          "key": "index",
          "name": I18n.tr("options.workspace-labels.index")
        },
        {
          "key": "name",
          "name": I18n.tr("options.workspace-labels.name")
        },
        {
          "key": "index+name",
          "name": I18n.tr("options.workspace-labels.index-and-name")
        }
      ]
      currentKey: labelModeRow.field.value
      onSelected: key => labelModeRow.field.set(key)
      minimumWidth: 200
    }
  }

  NPluginSettingsField {
    id: characterCountRow
    field: root.pluginApi.field("characterCount")
    visible: root.labelModeField.value === "name"

    NSpinBox {
      Layout.fillWidth: true
      id: characterCountInput
      label: I18n.tr("bar.workspace.character-count-label")
      description: I18n.tr("bar.workspace.character-count-description")
      from: 1
      to: 10
      value: characterCountRow.field.value
      requestValue: value => characterCountRow.field.set(value)
    }
  }

  NPluginSettingsField {
    id: pillSizeRow
    field: root.pluginApi.field("pillSize")
    visible: !root.showApplicationsField.value

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.pill-size-label")
      description: I18n.tr("bar.workspace.pill-size-description")
      from: 0.4
      to: 1.0
      stepSize: 0.01
      value: pillSizeRow.field.value
      onMoved: value => pillSizeRow.field.set(value)
      text: Math.round(pillSizeRow.field.value * 100) + "%"
    }
  }

  NPluginSettingsField {
    id: fontWeightRow
    field: root.pluginApi.field("fontWeight")

    NComboBox {
      Layout.fillWidth: true
      id: fontWeightCombo
      label: I18n.tr("bar.workspace.font-weight-label")
      description: I18n.tr("bar.workspace.font-weight-description")
      model: [
        {
          "key": "regular",
          "name": I18n.tr("common.font-weight-regular")
        },
        {
          "key": "medium",
          "name": I18n.tr("common.font-weight-medium")
        },
        {
          "key": "semibold",
          "name": I18n.tr("common.font-weight-semibold")
        },
        {
          "key": "bold",
          "name": I18n.tr("common.font-weight-bold")
        },
      ]
      currentKey: fontWeightRow.field.value
      onSelected: key => fontWeightRow.field.set(key)
      minimumWidth: 200
    }
  }

  NPluginSettingsField {
    id: hideUnoccupiedRow
    field: root.pluginApi.field("hideUnoccupied")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.hide-unoccupied-label")
      description: I18n.tr("bar.workspace.hide-unoccupied-description")
      checked: hideUnoccupiedRow.field.value
      onToggled: checked => hideUnoccupiedRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: showLabelsOnlyWhenOccupiedRow
    field: root.pluginApi.field("showLabelsOnlyWhenOccupied")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.show-labels-only-when-occupied-label")
      description: I18n.tr("bar.workspace.show-labels-only-when-occupied-description")
      checked: showLabelsOnlyWhenOccupiedRow.field.value
      onToggled: checked => showLabelsOnlyWhenOccupiedRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: followFocusedScreenRow
    field: root.pluginApi.field("followFocusedScreen")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.follow-focused-screen-label")
      description: I18n.tr("bar.workspace.follow-focused-screen-description")
      checked: followFocusedScreenRow.field.value
      onToggled: checked => followFocusedScreenRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: enableScrollWheelRow
    field: root.pluginApi.field("enableScrollWheel")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.enable-scrollwheel-label")
      description: I18n.tr("bar.workspace.enable-scrollwheel-description")
      checked: enableScrollWheelRow.field.value
      onToggled: checked => enableScrollWheelRow.field.set(checked)
    }
  }

  NDivider {
    Layout.fillWidth: true
  }

  NPluginSettingsField {
    id: showApplicationsRow
    field: root.pluginApi.field("showApplications")

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.show-applications-label")
      description: I18n.tr("bar.workspace.show-applications-description")
      checked: showApplicationsRow.field.value
      onToggled: checked => showApplicationsRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: showApplicationsHoverRow
    field: root.pluginApi.field("showApplicationsHover")
    visible: root.showApplicationsField.value

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.show-applications-hover-label")
      description: I18n.tr("bar.workspace.show-applications-hover-description")
      checked: showApplicationsHoverRow.field.value
      onToggled: checked => showApplicationsHoverRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: showBadgeRow
    field: root.pluginApi.field("showBadge")
    visible: root.showApplicationsField.value

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.show-badge-label")
      description: I18n.tr("bar.workspace.show-badge-description")
      checked: showBadgeRow.field.value
      onToggled: checked => showBadgeRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: colorizeIconsRow
    field: root.pluginApi.field("colorizeIcons")
    visible: root.showApplicationsField.value

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("bar.tray.colorize-icons-label")
      description: I18n.tr("bar.active-window.colorize-icons-description")
      checked: colorizeIconsRow.field.value
      onToggled: checked => colorizeIconsRow.field.set(checked)
    }
  }

  NPluginSettingsField {
    id: unfocusedIconsOpacityRow
    field: root.pluginApi.field("unfocusedIconsOpacity")
    visible: root.showApplicationsField.value

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.unfocused-icons-opacity-label")
      description: I18n.tr("bar.workspace.unfocused-icons-opacity-description")
      from: 0
      to: 1
      stepSize: 0.01
      value: unfocusedIconsOpacityRow.field.value
      onMoved: value => unfocusedIconsOpacityRow.field.set(value)
      text: Math.floor(unfocusedIconsOpacityRow.field.value * 100) + "%"
    }
  }

  NPluginSettingsField {
    id: groupedBorderOpacityRow
    field: root.pluginApi.field("groupedBorderOpacity")
    visible: root.showApplicationsField.value

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.grouped-border-opacity-label")
      description: I18n.tr("bar.workspace.grouped-border-opacity-description")
      from: 0
      to: 1
      stepSize: 0.01
      value: groupedBorderOpacityRow.field.value
      onMoved: value => groupedBorderOpacityRow.field.set(value)
      text: Math.floor(groupedBorderOpacityRow.field.value * 100) + "%"
    }
  }

  NPluginSettingsField {
    id: iconScaleRow
    field: root.pluginApi.field("iconScale")
    visible: root.showApplicationsField.value

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("bar.taskbar.icon-scale-label")
      description: I18n.tr("bar.taskbar.icon-scale-description")
      from: 0.5
      to: 1
      stepSize: 0.01
      value: iconScaleRow.field.value
      onMoved: value => iconScaleRow.field.set(value)
      text: Math.round(iconScaleRow.field.value * 100) + "%"
    }
  }

  NDivider {
    Layout.fillWidth: true
  }

  NPluginSettingsField {
    id: focusedColorRow
    field: root.pluginApi.field("focusedColor")

    NColorChoice {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.focused-color-label")
      description: I18n.tr("bar.workspace.focused-color-description")
      currentKey: focusedColorRow.field.value
      onSelected: key => focusedColorRow.field.set(key)
    }
  }

  NPluginSettingsField {
    id: occupiedColorRow
    field: root.pluginApi.field("occupiedColor")

    NColorChoice {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.occupied-color-label")
      description: I18n.tr("bar.workspace.occupied-color-description")
      currentKey: occupiedColorRow.field.value
      onSelected: key => occupiedColorRow.field.set(key)
    }
  }

  NPluginSettingsField {
    id: emptyColorRow
    field: root.pluginApi.field("emptyColor")

    NColorChoice {
      Layout.fillWidth: true
      label: I18n.tr("bar.workspace.empty-color-label")
      description: I18n.tr("bar.workspace.empty-color-description")
      currentKey: emptyColorRow.field.value
      onSelected: key => emptyColorRow.field.set(key)
    }
  }
}

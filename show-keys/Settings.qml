pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var captureEnabledField: pluginApi?.field("captureEnabled") ?? null
  readonly property var evtestDeviceField: pluginApi?.field("evtestDevice") ?? null
  readonly property var useCustomColorsField: pluginApi?.field("useCustomColors") ?? null
  readonly property var pillColorField: pluginApi?.field("pillColor") ?? null
  readonly property var pillBgField: pluginApi?.field("pillBg") ?? null
  readonly property var positionField: pluginApi?.field("position") ?? null
  readonly property var marginPxField: pluginApi?.field("marginPx") ?? null
  readonly property var hideDelaySecField: pluginApi?.field("hideDelaySec") ?? null
  readonly property var disabledScreensField: pluginApi?.field("disabledScreens") ?? null

  property var def: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  // ── Local edit state ─────────────────────────────────
  readonly property bool editCapture: root.captureEnabledField?.value ?? true
  readonly property string editDevice: root.evtestDeviceField?.value || "/dev/input/event3"
  readonly property bool editUseCustomColors: root.useCustomColorsField?.value ?? false
  readonly property string editPillColor: root.pillColorField?.value ? root.pillColorField?.value : (def.pillColor ? def.pillColor : root.theme.mPrimary.toString())
  readonly property string editPillBg: root.pillBgField?.value ? root.pillBgField?.value : (def.pillBg ? def.pillBg : root.theme.mSurface.toString())
  readonly property string editPosition: root.positionField?.value || "bottom"
  readonly property int editMargin: root.marginPxField?.value ?? 60
  readonly property int editDelay: root.hideDelaySecField?.value ?? 2
  readonly property var editDisabledScreens: root.disabledScreensField?.value ? root.disabledScreensField?.value.slice() : (def.disabledScreens ? def.disabledScreens.slice() : [])

  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  spacing: root.theme.marginL

  // ── Capture Toggle ───────────────────────────────────
  NPluginSettingsField {
    field: root.captureEnabledField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.capture.label")
      description: pluginApi?.tr("settings.capture.description")
      checked: root.editCapture
      onToggled: checked => root.captureEnabledField.set(checked)
    }
  }

  // ── IPC Information ──────────────────────────────────
  Rectangle {
    Layout.fillWidth: true
    Layout.preferredHeight: infoCol.implicitHeight + root.theme.marginM * 2
    color: root.theme.mSurfaceVariant
    radius: root.theme.radiusM

    ColumnLayout {
      id: infoCol
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginS

      RowLayout {
        spacing: root.theme.marginS

        AtmoIcon {
          icon: "info-circle"
          pointSize: root.theme.fontSizeS
          color: root.theme.mPrimary
        }

        NText {
          text: pluginApi?.tr("settings.ipc.title")
          pointSize: root.theme.fontSizeS
          font.weight: Font.Medium
          color: root.theme.mOnSurface
        }
      }

      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("settings.ipc.toggleCommand")
        pointSize: root.theme.fontSizeXS
        font.family: Settings.data.ui.fontFixed
        color: root.theme.mOnSurfaceVariant
        wrapMode: Text.WrapAnywhere
      }
    }
  }

  // ── Security Notice ─────────────────────────────────
  Rectangle {
    Layout.fillWidth: true
    Layout.preferredHeight: securityCol.implicitHeight + root.theme.marginM * 2
    color: Qt.alpha(root.theme.mError, 0.12)
    border.color: Qt.alpha(root.theme.mError, 0.32)
    border.width: 1
    radius: root.theme.radiusM

    ColumnLayout {
      id: securityCol
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginS

      RowLayout {
        spacing: root.theme.marginS

        AtmoIcon {
          icon: "exclamation-circle"
          pointSize: root.theme.fontSizeS
          color: root.theme.mError
        }

        NText {
          text: pluginApi?.tr("settings.security.title")
          pointSize: root.theme.fontSizeS
          font.weight: Font.Medium
          color: root.theme.mError
        }
      }

      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("settings.security.message")
        pointSize: root.theme.fontSizeXS
        color: root.theme.mOnSurfaceVariant
        wrapMode: Text.Wrap
        lineHeight: 1.2
      }

      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("settings.security.disclaimer")
        pointSize: root.theme.fontSizeXS
        font.weight: Font.Medium
        color: root.theme.mError
        wrapMode: Text.Wrap
        lineHeight: 1.2
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    Layout.bottomMargin: root.theme.marginS
  }

  // ── Device Path Input  ──────────────────
  NPluginSettingsField {
    field: root.evtestDeviceField
    NTextInput {
      tooltipApi: root.pluginApi
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.device.label")
      description: pluginApi?.tr("settings.device.description")
      placeholderText: pluginApi?.tr("settings.device.placeholder")
      text: root.editDevice
      onEditCommitted: root.evtestDeviceField.set(text)
    }
  }

  // ── Setup Guide  ───────────────────────
  Rectangle {
    Layout.fillWidth: true
    Layout.preferredHeight: guideCol.implicitHeight + root.theme.marginM * 2
    color: root.theme.mSurfaceVariant
    radius: root.theme.radiusM

    ColumnLayout {
      id: guideCol
      anchors {
        fill: parent
        margins: root.theme.marginM
      }
      spacing: root.theme.marginS

      RowLayout {
        spacing: root.theme.marginS

        AtmoIcon {
          icon: "terminal"
          pointSize: root.theme.fontSizeS
          color: root.theme.mPrimary
        }

        NText {
          text: pluginApi?.tr("settings.guide.title")
          pointSize: root.theme.fontSizeS
          font.weight: Font.Medium
          color: root.theme.mOnSurface
        }
      }

      NText {
        Layout.fillWidth: true
        text: pluginApi?.tr("settings.guide.steps")
        pointSize: root.theme.fontSizeXS
        font.family: Settings.data.ui.fontFixed
        color: root.theme.mOnSurfaceVariant
        wrapMode: Text.WrapAnywhere
        lineHeight: 1.2
      }
    }
  }

  // ── Monitors ─────────────────────────────────────────
  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.monitors.label")
      description: pluginApi?.tr("settings.monitors.description")
    }

    NPluginSettingsField {
      field: root.disabledScreensField
      Repeater {
        model: Quickshell.screens
        NToggle {
          required property var modelData
          Layout.fillWidth: true
          label: modelData.name

          // Checked if NOT in the disabled array
          checked: root.editDisabledScreens.indexOf(modelData.name) === -1

          onToggled: function (isChecked) {
            var arr = root.editDisabledScreens.slice();
            var idx = arr.indexOf(modelData.name);

            if (isChecked) {
              // Remove from disabled list
              if (idx !== -1)
                arr.splice(idx, 1);
            } else {
              // Add to disabled list
              if (idx === -1)
                arr.push(modelData.name);
            }
            root.disabledScreensField.set(arr);
          }
        }
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    Layout.bottomMargin: root.theme.marginS
  }

  // ── Position ─────────────────────────────────────────
  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.position.label")
      description: pluginApi?.tr("settings.position.description")
    }

    NPluginSettingsField {
      field: root.positionField
      NComboBox {
        Layout.fillWidth: true
        model: [
          {
            key: "bottom",
            name: pluginApi?.tr("settings.position.bottom")
          },
          {
            key: "top",
            name: pluginApi?.tr("settings.position.top")
          }
        ]
        currentKey: root.editPosition
        onSelected: key => root.positionField.set(key)
      }
    }
  }

  // ── Margin ───────────────────────────────────────────
  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.margin.label")
      description: pluginApi?.tr("settings.margin.description", {
                                   value: root.editMargin
                                 })
    }

    NPluginSettingsField {
      field: root.marginPxField
      NSlider {
        id: rangeEditMargin
        objectName: "settings-range-editMargin"
        Layout.fillWidth: true
        from: 20
        to: 300
        stepSize: 10
        value: root.editMargin
        onMoved: root.marginPxField.set(value)
      }
    }
  }

  // ── Auto-hide Delay ──────────────────────────────────
  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS

    NLabel {
      label: pluginApi?.tr("settings.delay.label")
      description: pluginApi?.tr("settings.delay.description", {
                                   value: root.editDelay
                                 })
    }

    NPluginSettingsField {
      field: root.hideDelaySecField
      NSlider {
        id: rangeEditDelay
        objectName: "settings-range-editDelay"
        Layout.fillWidth: true
        from: 1
        to: 10
        stepSize: 1
        value: root.editDelay
        onMoved: root.hideDelaySecField.set(value)
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    Layout.bottomMargin: root.theme.marginS
  }

  // ── Colors ───────────────────────────────────────────
  NPluginSettingsField {
    field: root.useCustomColorsField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.useCustomColors.label")
      description: pluginApi?.tr("settings.useCustomColors.description")
      checked: root.editUseCustomColors
      onToggled: checked => root.useCustomColorsField.set(checked)
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS
    visible: root.editUseCustomColors

    NLabel {
      label: pluginApi?.tr("settings.pillColor.label")
      description: pluginApi?.tr("settings.pillColor.description")
    }

    NPluginSettingsField {
      field: root.pillColorField
      NColorPicker {
        Layout.preferredWidth: root.theme.sliderWidth
        Layout.preferredHeight: root.theme.baseWidgetSize
        selectedColor: root.editPillColor
        onColorSelected: function (color) {
          root.pillColorField.set(color.toString());
        }
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: root.theme.marginS
    visible: root.editUseCustomColors

    NLabel {
      label: pluginApi?.tr("settings.pillBg.label")
      description: pluginApi?.tr("settings.pillBg.description")
    }

    NPluginSettingsField {
      field: root.pillBgField
      NColorPicker {
        Layout.preferredWidth: root.theme.sliderWidth
        Layout.preferredHeight: root.theme.baseWidgetSize
        selectedColor: root.editPillBg
        onColorSelected: function (color) {
          root.pillBgField.set(color.toString());
        }
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    Layout.bottomMargin: root.theme.marginS
  }

  // ── Preview ──────────────────────────────────────────
  NLabel {
    label: pluginApi?.tr("settings.preview.label")
  }

  Row {
    Layout.alignment: Qt.AlignHCenter
    spacing: 6

    Repeater {
      model: ["󰴈 +a", "CTRL+c", "H", "e", "l", "l", "o"]

      Rectangle {
        required property var modelData
        width: previewText.implicitWidth + 20
        height: 36
        radius: 8
        readonly property color previewBg: root.editUseCustomColors ? root.editPillBg : root.theme.mSurface
        readonly property color previewFg: root.editUseCustomColors ? root.editPillColor : root.theme.mPrimary

        color: Qt.alpha(previewBg, 0.8)
        border.color: Qt.alpha(previewFg, 0.27)
        border.width: 1

        Text {
          id: previewText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: modelData
          color: parent.previewFg
          font.pixelSize: 16
          font.family: "monospace"
          font.bold: true
        }
      }
    }
  }

  // ── Save ─────────────────────────────────────────────
  function saveSettings() {
    if (!pluginApi)
      return;

    pluginApi.saveSettings();
  }
}

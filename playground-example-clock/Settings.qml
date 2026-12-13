// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets
import "ClockFormat.js" as ClockFormat

ColumnLayout {
  id: root
  spacing: theme.marginM
  width: 700

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  readonly property var widgetMetadata: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property var clockColorField: pluginApi.field("clockColor")
  readonly property var useCustomFontField: pluginApi.field("useCustomFont")
  readonly property var customFontField: pluginApi.field("customFont")
  readonly property string valueClockColor: clockColorField?.value ?? widgetMetadata.clockColor
  readonly property bool valueUseCustomFont: useCustomFontField?.value ?? widgetMetadata.useCustomFont
  readonly property string valueCustomFont: customFontField?.value ?? widgetMetadata.customFont
  readonly property string valueFormatHorizontal: inputHoriz.text
  readonly property string valueFormatVertical: inputVert.text
  readonly property color textColor: theme.resolveColorKey(valueClockColor)

  // Keep the last focused editor when a token button takes focus.
  property FormatInput focusedInput: null

  readonly property var now: Time.now

  component FormatInput: NTextInput {
    id: editor
    required property var field
    readonly property string fieldValue: field?.value ?? defaultValue
    readonly property bool resetting: field?.pendingIntent === "reset"
    signal editingFocused

    function reloadFormat(force) {
      // Keep raw typing (including trailing spaces) when the field echoes our trimmed edit.
      if (force || text.trim() !== fieldValue)
        text = fieldValue;
    }

    function stageFormat() {
      field?.set(text.trim());
    }

    function insertToken(token) {
      const edit = ClockFormat.insertToken(text, inputItem.cursorPosition, token);
      text = edit.text;
      stageFormat();
      inputItem.cursorPosition = edit.cursor;
      inputItem.forceActiveFocus();
    }

    onFieldValueChanged: reloadFormat(false)
    onResettingChanged: if (resetting) reloadFormat(true)
    onTextEdited: stageFormat()
    Component.onCompleted: reloadFormat(true)

    Connections {
      target: editor.inputItem
      function onActiveFocusChanged() {
        if (editor.inputItem.activeFocus)
          editor.editingFocused();
      }
    }
  }

  function insertToken(token) {
    (focusedInput ?? inputHoriz).insertToken(token);
  }

  NColorChoice {
    readonly property string fieldValue: root.valueClockColor

    function reloadColor() {
      currentKey = fieldValue;
    }

    onFieldValueChanged: reloadColor()
    Component.onCompleted: reloadColor()
    onSelected: key => {
      root.clockColorField?.set(key);
      reloadColor();
    }
    defaultValue: widgetMetadata.clockColor
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("bar.clock.use-custom-font-label")
    description: I18n.tr("bar.clock.use-custom-font-description")
    checked: valueUseCustomFont
    onToggled: checked => root.useCustomFontField?.set(checked)
    defaultValue: widgetMetadata.useCustomFont
  }

  NSearchableComboBox {
    Layout.fillWidth: true
    visible: valueUseCustomFont
    label: I18n.tr("bar.clock.custom-font-label")
    description: I18n.tr("bar.clock.custom-font-description")
    model: FontService.availableFonts
    currentKey: valueCustomFont
    placeholder: I18n.tr("bar.clock.custom-font-placeholder")
    searchPlaceholder: I18n.tr("bar.clock.custom-font-search-placeholder")
    popupHeight: 420
    minimumWidth: 300
    onSelected: key => root.customFontField?.set(key)
    defaultValue: Settings.data.ui.fontDefault
  }

  NDivider {
    Layout.fillWidth: true
  }

  NHeader {
    label: I18n.tr("bar.clock.clock-display-label")
    description: I18n.tr("bar.clock.clock-display-description")
  }

  RowLayout {
    id: main

    spacing: root.theme.marginL
    Layout.fillWidth: true
    Layout.alignment: Qt.AlignHCenter | Qt.AlignTop

    ColumnLayout {
      spacing: root.theme.marginM

      Layout.fillWidth: true
      Layout.preferredWidth: 1 // Equal sizing hint
      Layout.alignment: Qt.AlignHCenter | Qt.AlignTop

      FormatInput {
        id: inputHoriz
        Layout.fillWidth: true
        label: I18n.tr("bar.clock.horizontal-bar-label")
        description: I18n.tr("bar.clock.horizontal-bar-description")
        placeholderText: "HH:mm ddd, MMM dd"
        field: root.pluginApi.field("formatHorizontal")
        onEditingFocused: root.focusedInput = inputHoriz
        defaultValue: root.widgetMetadata.formatHorizontal
      }

      Item {
        Layout.fillHeight: true
      }

      FormatInput {
        id: inputVert
        Layout.fillWidth: true
        label: I18n.tr("bar.clock.vertical-bar-label")
        description: I18n.tr("bar.clock.vertical-bar-description")
        // Tokens are Qt format tokens and must not be localized
        placeholderText: "HH mm dd MM"
        field: root.pluginApi.field("formatVertical")
        onEditingFocused: root.focusedInput = inputVert
        defaultValue: root.widgetMetadata.formatVertical
      }

      FormatInput {
        id: inputTooltip
        Layout.fillWidth: true
        label: I18n.tr("bar.clock.tooltip-format-label")
        description: I18n.tr("bar.clock.tooltip-format-description")
        placeholderText: "HH:mm, ddd MMM dd"
        field: root.pluginApi.field("tooltipFormat")
        onEditingFocused: root.focusedInput = inputTooltip
        defaultValue: root.widgetMetadata.tooltipFormat
      }
    }

    // --------------
    // Preview
    ColumnLayout {
      Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
      Layout.fillWidth: false

      NLabel {
        label: I18n.tr("bar.clock.preview")
        Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
      }

      Rectangle {
        Layout.preferredWidth: 320
        Layout.preferredHeight: 160 // Fixed height instead of fillHeight

        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusM
        border.color: root.theme.mSecondary
        border.width: root.theme.borderS

        Behavior on border.color {
          ColorAnimation {
            duration: root.theme.animationFast
          }
        }

        ColumnLayout {
          spacing: root.theme.marginM
          anchors.centerIn: parent

          ColumnLayout {
            spacing: -2
            Layout.alignment: Qt.AlignHCenter

            // Horizontal
            Repeater {
              Layout.topMargin: root.theme.marginM
              model: I18n.locale.toString(now, valueFormatHorizontal.trim()).split("\\n")
              delegate: NText {
                visible: text !== ""
                text: modelData
                family: valueUseCustomFont && valueCustomFont ? valueCustomFont : Settings.data.ui.fontDefault
                pointSize: root.theme.fontSizeM
                font.weight: root.theme.fontWeightBold
                color: textColor
                wrapMode: Text.WordWrap
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter

                Behavior on color {
                  ColorAnimation {
                    duration: root.theme.animationFast
                  }
                }
              }
            }
          }

          NDivider {
            Layout.fillWidth: true
          }

          // Vertical
          ColumnLayout {
            spacing: -2
            Layout.alignment: Qt.AlignHCenter

            Repeater {
              Layout.topMargin: root.theme.marginM
              model: I18n.locale.toString(now, valueFormatVertical.trim()).split(" ")
              delegate: NText {
                visible: text !== ""
                text: modelData
                family: valueUseCustomFont && valueCustomFont ? valueCustomFont : Settings.data.ui.fontDefault
                pointSize: root.theme.fontSizeM
                font.weight: root.theme.fontWeightBold
                color: textColor
                wrapMode: Text.WordWrap
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter

                Behavior on color {
                  ColorAnimation {
                    duration: root.theme.animationFast
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  NDivider {
    Layout.topMargin: root.theme.marginM
    Layout.bottomMargin: root.theme.marginM
  }

  NDateTimeTokens {
    Layout.fillWidth: true
    Layout.preferredHeight: 300

    // Connect to token clicked signal if NDateTimeTokens provides it
    onTokenClicked: token => root.insertToken(token)
  }
}

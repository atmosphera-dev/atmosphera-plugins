pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  spacing: root.theme.marginL

  property var pluginApi: null
  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    Layout.fillWidth: true
    wrapMode: Text.WordWrap
    color: root.theme.mOnSurfaceVariant
    text: root.pluginApi?.tr("settings.shared-effect") ?? ""
  }
  readonly property var inputDevicesField: pluginApi?.field("inputDevices") ?? null
  readonly property var catColorField: pluginApi?.field("catColor") ?? null
  readonly property var catSizeField: pluginApi?.field("catSize") ?? null
  readonly property var catOffsetYField: pluginApi?.field("catOffsetY") ?? null
  readonly property var raveModeField: pluginApi?.field("raveMode") ?? null
  readonly property var tappyModeField: pluginApi?.field("tappyMode") ?? null
  readonly property var useMprisFilterField: pluginApi?.field("useMprisFilter") ?? null

  // Requirement check states
  property bool evtestInstalled: false
  property bool inInputGroup: false
  property string currentUser: ""

  // Editable settings properties
  readonly property string editCatColor: {
    let saved = root.catColorField?.value;
    if (saved && saved.length > 0)
      return saved;
    return "none";
  }
  readonly property real editCatSize: {
    let saved = root.catSizeField?.value;
    if (saved !== undefined && saved !== null)
      return saved;
    return 1.0;
  }
  readonly property real editCatOffsetY: {
    let saved = root.catOffsetYField?.value;
    if (saved !== undefined && saved !== null)
      return saved;
    return 0.11;
  }
  readonly property var editInputDevices: {
    let saved = root.inputDevicesField?.value;
    if (saved && saved.length > 0)
      return saved;
    let legacy = pluginApi?.pluginSettings?.inputDevice ?? pluginApi?.manifest?.metadata?.defaultSettings?.inputDevice;
    return legacy ? [legacy] : [];
  }
  readonly property bool editRaveMode: {
    let saved = root.raveModeField?.value;
    if (saved !== undefined && saved !== null)
      return saved;
    return false;
  }
  readonly property bool editTappyMode: {
    let saved = root.tappyModeField?.value;
    if (saved !== undefined && saved !== null)
      return saved;
    return false;
  }
  readonly property bool editUseMprisFilter: {
    let saved = root.useMprisFilterField?.value;
    if (saved !== undefined && saved !== null)
      return saved;
    return false;
  }

  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  // Status colors (with fallback for theme compatibility)
  readonly property color statusSuccessColor: root.theme.mPrimary
  readonly property color statusErrorColor: root.theme.mError ?? "#c00202"

  property var inputDevices: []

  function isSelected(key) {
    return root.editInputDevices.indexOf(key) >= 0;
  }

  function toggleDevice(key) {
    let list = root.editInputDevices.slice();
    let idx = list.indexOf(key);
    if (idx >= 0)
      list.splice(idx, 1);
    else
      list.push(key);
    root.inputDevicesField.set(list);
  }

  Component.onCompleted: {
    evtestCheck.running = true;
    userCheck.running = true;
    byIdListProcess.running = true;
  }

  Process {
    id: evtestCheck
    command: ["which", "evtest"]
    stdout: StdioCollector {}
    stderr: StdioCollector {}
    onExited: function (exitCode, exitStatus) {
      root.evtestInstalled = (exitCode == 0);
    }
  }

  Process {
    id: userCheck
    command: ["id", "-un"]
    stdout: SplitParser {
      onRead: data => {
        root.currentUser = data.trim();
      }
    }
    stderr: StdioCollector {}
    onExited: function (exitCode, exitStatus) {
      if (exitCode == 0 && root.currentUser.length > 0)
        groupCheck.running = true;
    }
  }

  Process {
    id: groupCheck
    command: ["sh", "-c", "id -nG '" + root.currentUser + "' | tr ' ' '\\n' | grep -qx input"]
    stdout: StdioCollector {}
    stderr: StdioCollector {}
    onExited: function (exitCode, exitStatus) {
      root.inInputGroup = (exitCode == 0);
    }
  }

  // Try by-id first
  Process {
    id: byIdListProcess
    command: ["sh", "-c", "[ -d /dev/input/by-id ] && for f in /dev/input/by-id/*-event-*; do [ -e \"$f\" ] && echo \"$(basename \"$f\")|$(readlink -f \"$f\")\"; done || true"]

    stdout: SplitParser {
      onRead: data => {
        const line = data.trim();
        if (line.length === 0)
          return;
        const parts = line.split("|");
        if (parts.length !== 2)
          return;
        const name = parts[0];
        const resolved = parts[1];
        if (!resolved.startsWith("/dev/input/event"))
          return;
        const eventNum = resolved.replace(/.*\//, "");
        let friendly = name.replace(/^usb-/, "").replace(/-event-\w+$/, "").replace(/-if\d+$/, "").replace(/_/g, " ");

        root.inputDevices = root.inputDevices.concat([
                                                       {
                                                         key: resolved,
                                                         name: friendly,
                                                         eventDev: eventNum
                                                       }
                                                     ]);
      }
    }

    stderr: StdioCollector {}

    onExited: function (exitCode, exitStatus) {
      // Always try to get names from sysfs
      sysfsListProcess.running = true;
    }
  }

  // Get device names from sysfs
  Process {
    id: sysfsListProcess
    command: ["sh", "-c", "for f in /dev/input/event*; do [ -c \"$f\" ] && echo \"$f|$(cat /sys/class/input/$(basename $f)/device/name 2>/dev/null || basename $f)\"; done"]
    running: false

    stdout: SplitParser {
      onRead: data => {
        const line = data.trim();
        if (line.length === 0)
          return;
        const parts = line.split("|");
        if (parts.length !== 2)
          return;
        const device = parts[0];
        const name = parts[1];
        const eventNum = device.replace(/.*\//, "");

        // Filter out non-keyboardy devices
        const nameLower = name.toLowerCase();
        const excludePatterns = [/power button/i, /sleep button/i, /lid switch/i, /video bus/i, /audio/i, /hdmi/i, /speaker/i, /headphone/i, /mic\b/i];

        const shouldExclude = excludePatterns.some(pattern => pattern.test(name));
        if (shouldExclude)
          return;

        // Check if we already have this device from by-id
        const exists = root.inputDevices.some(d => d.key === device);
        if (!exists) {
          root.inputDevices = root.inputDevices.concat([
                                                         {
                                                           key: device,
                                                           name: name,
                                                           eventDev: eventNum
                                                         }
                                                       ]);
        }
      }
    }

    stderr: StdioCollector {}
  }

  // Requirements Section
  Text {
    textFormat: Text.PlainText
    text: pluginApi?.tr("settings.requirements")
    color: root.theme.mOnSurface
    font.pointSize: root.theme.fontSizeM
    font.weight: Font.DemiBold
  }

  NBox {
    Layout.fillWidth: true
    implicitHeight: reqContent.implicitHeight + root.theme.marginM * 2

    ColumnLayout {
      id: reqContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: root.theme.marginM
      spacing: root.theme.marginS

      RowLayout {
        spacing: root.theme.marginS
        AtmoIcon {
          icon: root.evtestInstalled ? "circle-check-filled" : "circle-x-filled"
          color: root.evtestInstalled ? root.statusSuccessColor : root.statusErrorColor
          pointSize: root.theme.fontSizeM
        }
        Text {
          textFormat: Text.PlainText
          text: root.evtestInstalled ? pluginApi?.tr("settings.evtest-installed") : pluginApi?.tr("settings.evtest-not-installed")
          color: root.evtestInstalled ? root.statusSuccessColor : root.statusErrorColor
          font.pointSize: root.theme.fontSizeM
        }
      }

      RowLayout {
        spacing: root.theme.marginS
        AtmoIcon {
          icon: root.inInputGroup ? "circle-check-filled" : "circle-x-filled"
          color: root.inInputGroup ? root.statusSuccessColor : root.statusErrorColor
          pointSize: root.theme.fontSizeM
        }
        Text {
          textFormat: Text.PlainText
          text: root.inInputGroup ? pluginApi?.tr("settings.in-input-group") : pluginApi?.tr("settings.not-in-input-group")
          color: root.inInputGroup ? root.statusSuccessColor : root.statusErrorColor
          font.pointSize: root.theme.fontSizeM
        }
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
  }

  // Widget Color
  NPluginSettingsField {
    field: root.catColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.colours")
      currentKey: root.editCatColor
      onSelected: key => {
        root.catColorField.set(key);
      }
    }
  }

  // Cat Size Section
  NPluginSettingsField {
    field: root.catSizeField
    NValueSlider {
      id: rangeEditCatSize
      tooltipApi: root.pluginApi
      objectName: "settings-range-editCatSize"
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.cat-size")
      value: root.editCatSize
      from: 0.5
      to: 1.5
      stepSize: 0.01
      defaultValue: 1.0
      showReset: true
      text: Math.round(root.editCatSize * 100) + "%"
      onMoved: value => root.catSizeField.set(value)
    }
  }

  // Vertical Position Section
  NPluginSettingsField {
    field: root.catOffsetYField
    NValueSlider {
      id: rangeEditCatOffsetY
      tooltipApi: root.pluginApi
      objectName: "settings-range-editCatOffsetY"
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.vertical-position")
      value: root.editCatOffsetY
      from: -0.39
      to: 0.61
      stepSize: 0.01
      defaultValue: 0.11
      showReset: true
      text: {
        let v = Math.round(-(root.editCatOffsetY - 0.11) * 100) / 100;
        return (v > 0 ? "+" : "") + v.toFixed(2);
      }
      onMoved: value => root.catOffsetYField.set(value)
    }
  }

  // Rave Mode
  NPluginSettingsField {
    field: root.raveModeField
    NToggle {
      label: pluginApi?.tr("settings.rave-mode")
      description: pluginApi?.tr("settings.rave-mode-desc")
      checked: root.editRaveMode
      onToggled: checked => root.raveModeField.set(checked)
      defaultValue: pluginApi?.manifest?.metadata?.defaultSettings?.raveMode ?? false
    }
  }

  // Tappy Mode
  NPluginSettingsField {
    field: root.tappyModeField
    NToggle {
      label: pluginApi?.tr("settings.tappy-mode")
      description: pluginApi?.tr("settings.tappy-mode-desc")
      checked: root.editTappyMode
      onToggled: checked => root.tappyModeField.set(checked)
      defaultValue: pluginApi?.manifest?.metadata?.defaultSettings?.tappyMode ?? false
    }
  }

  // MPRIS Filtering
  NPluginSettingsField {
    field: root.useMprisFilterField
    NToggle {
      label: pluginApi?.tr("settings.mpris-filter")
      description: pluginApi?.tr("settings.mpris-filter-desc")
      checked: root.editUseMprisFilter
      onToggled: checked => root.useMprisFilterField.set(checked)
      defaultValue: pluginApi?.manifest?.metadata?.defaultSettings?.useMprisFilter ?? false
    }
  }

  NDivider {
    Layout.fillWidth: true
  }

  // Input Devices Section
  Text {
    textFormat: Text.PlainText
    text: pluginApi?.tr("settings.input-devices") || "Input Devices"
    color: root.theme.mOnSurface
    font.pointSize: root.theme.fontSizeM
    font.weight: Font.DemiBold
  }
  NPluginSettingsField {
    field: root.inputDevicesField

    NBox {
      Layout.fillWidth: true
      implicitHeight: devContent.implicitHeight + root.theme.marginM * 2

      ColumnLayout {
        id: devContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginS

        Repeater {
          model: root.inputDevices

          Rectangle {
            id: deviceDelegate
            required property var modelData

            property bool isChecked: root.isSelected(modelData.key)
            property bool isHovered: mouseArea.containsMouse

            Layout.fillWidth: true
            implicitHeight: rowContent.implicitHeight + root.theme.marginS * 2
            radius: root.theme.iRadiusXS
            color: isHovered ? root.theme.mSurfaceVariant : "transparent"

            Behavior on color {
              ColorAnimation {
                duration: root.theme.animationFast
              }
            }

            MouseArea {
              id: mouseArea
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              hoverEnabled: true
              onClicked: root.toggleDevice(modelData.key)
            }

            RowLayout {
              id: rowContent
              anchors.fill: parent
              anchors.leftMargin: root.theme.marginS
              anchors.rightMargin: root.theme.marginS
              spacing: root.theme.marginM

              Rectangle {
                id: checkBox
                implicitWidth: Math.round(root.theme.baseWidgetSize * 0.7)
                implicitHeight: Math.round(root.theme.baseWidgetSize * 0.7)
                radius: root.theme.iRadiusXS
                color: deviceDelegate.isChecked ? root.theme.mPrimary : root.theme.mSurface
                border.color: deviceDelegate.isHovered ? root.theme.mPrimary : root.theme.mOutline
                border.width: root.theme.borderS

                Behavior on color {
                  ColorAnimation {
                    duration: root.theme.animationFast
                  }
                }
                Behavior on border.color {
                  ColorAnimation {
                    duration: root.theme.animationFast
                  }
                }

                AtmoIcon {
                  visible: deviceDelegate.isChecked
                  anchors.centerIn: parent
                  anchors.horizontalCenterOffset: -1
                  icon: "check"
                  color: root.theme.mOnPrimary
                  pointSize: Math.max(root.theme.fontSizeXS, checkBox.implicitWidth * 0.5)
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                  textFormat: Text.PlainText
                  text: deviceDelegate.modelData.name
                  color: root.theme.mOnSurface
                  font.pointSize: root.theme.fontSizeM
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }

                Text {
                  textFormat: Text.PlainText
                  text: deviceDelegate.modelData.eventDev
                  color: root.theme.mOnSurfaceVariant
                  font.pointSize: root.theme.fontSizeS
                  visible: text !== ""
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }
              }
            }
          }
        }
      }
    }
  }

  function saveSettings() {
    if (!pluginApi) {
      Logger.e("Slow Bongo", "Cannot save settings: pluginApi is null");
      return;
    }
    pluginApi.saveSettings(function (result) {
      if (result && (result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        Logger.i("Slow Bongo", "Settings saved successfully");
    });
  }
}

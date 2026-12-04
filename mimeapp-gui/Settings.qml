import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var iconColorField: pluginApi?.field("iconColor") ?? null

  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  readonly property string valueIconColor: root.iconColorField?.value ?? defaults.iconColor

  spacing: root.theme.marginM

  NPluginSettingsField {
    field: root.iconColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.iconColor.label")
      description: pluginApi?.tr("settings.iconColor.desc")
      currentKey: root.valueIconColor
      onSelected: key => root.iconColorField.set(key)
    }
  }

  NDivider {
    Layout.fillWidth: true
    Layout.topMargin: root.theme.marginS
    Layout.bottomMargin: root.theme.marginS
  }

  ColumnLayout {
    Layout.fillWidth: true

    NLabel {
      label: pluginApi?.tr("settings.ipcCommands.label")
      description: pluginApi?.tr("settings.ipcCommands.desc")
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: commandText.implicitHeight + root.theme.marginM * 2
      color: root.theme.mSurfaceVariant
      radius: root.theme.radiusM

      TextEdit {
        id: commandText
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        text: "qs -c noctalia-shell ipc call plugin:mimeapp-gui openPanel"
        font.pointSize: root.theme.fontSizeS
        font.family: Settings.data.ui.fontFixed
        color: root.theme.mPrimary
        wrapMode: TextEdit.WrapAnywhere
        readOnly: true
        selectByMouse: true
        selectionColor: root.theme.mPrimary
        selectedTextColor: root.theme.mOnPrimary
      }
    }
  }

  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  function saveSettings() {
    if (!pluginApi) {
      Logger.e("MimeApp GUI", "Cannot save settings: pluginApi is null");
      return;
    }

    pluginApi.saveSettings(function (result) {
      if (result && (result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        Logger.d("MimeApp GUI", "Settings saved");
    });
  }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var pluginApi: null
  readonly property var displayModeField: pluginApi?.field("displayMode") ?? null
  readonly property var connectedColorField: pluginApi?.field("connectedColor") ?? null
  readonly property var disconnectedColorField: pluginApi?.field("disconnectedColor") ?? null
  readonly property var disableToastNotificationsField: pluginApi?.field("disableToastNotifications") ?? null
  readonly property var pluginSettings: pluginApi?.pluginSettings ?? pluginApi?.manifest?.metadata?.defaultSettings ?? ({})

  readonly property var main: pluginApi?.mainInstance ?? null
  readonly property var vpnList: main ? main.vpnList : []
  // Local state
  readonly property string editDisplayMode: root.displayModeField?.value ?? ""
  readonly property string editConnectedColor: root.connectedColorField?.value ?? ""
  readonly property string editDisconnectedColor: root.disconnectedColorField?.value ?? ""
  readonly property bool disableToastNotifications: root.disableToastNotificationsField?.value ?? false

  property string pendingDeleteUuid: ""
  property string pendingDeleteName: ""
  property bool deleteBusy: false
  onPendingDeleteUuidChanged: deleteBusy = false

  function confirmRemoval() {
    const api = pluginApi;
    const result = main?.removeConnection(pendingDeleteUuid, api?.runtimeContext, request => api?.showToast?.(root, request));
    deleteBusy = result === "busy";
    if (result !== "accepted") return;
    pendingDeleteUuid = "";
    pendingDeleteName = "";
  }

  readonly property var displayModeModel: [
    {
      "key": "onhover",
      "name": I18n.tr("display-modes.on-hover")
    },
    {
      "key": "alwaysShow",
      "name": I18n.tr("display-modes.always-show")
    },
    {
      "key": "alwaysHide",
      "name": I18n.tr("display-modes.always-hide")
    }
  ]

  // Explicit field intents only; the selected session owns Apply/Reset.
  readonly property bool settingsDirty: false

  NText {
    visible: root.pluginApi?.scopeKind === "instance"
    text: root.pluginApi?.tr("settings.shared-effect")
    Layout.fillWidth: true
    wrapMode: Text.WordWrap
    color: AtmoColor.mOnSurface
    pointSize: Style.fontSizeS
  }

  function saveSettings() {
    pluginApi.saveSettings(function (result) {
      if (result && (result.status === "saved" || result.status === "nothing_to_save") && result.refreshState === "current")
        Logger.i("NetworkManagerVpn", "Settings saved successfully");
    });
  }

  NPluginSettingsField {
    field: root.displayModeField
    NComboBox {
      label: I18n.tr("common.display-mode")
      description: I18n.tr("bar.volume.display-mode-description")
      minimumWidth: 200
      model: root.displayModeModel
      currentKey: root.editDisplayMode
      onSelected: key => {
        root.displayModeField.set(key);
      }
    }
  }

  NPluginSettingsField {
    field: root.connectedColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.connectedColor")
      description: pluginApi?.tr("settings.connectedColorDescription")
      currentKey: root.editConnectedColor
      onSelected: key => {
        root.connectedColorField.set(key);
      }
    }
  }

  NPluginSettingsField {
    field: root.disconnectedColorField
    NColorChoice {
      tooltipApi: root.pluginApi
      label: pluginApi?.tr("settings.disconnectedColor")
      description: pluginApi?.tr("settings.disconnectedColorDescription")
      currentKey: root.editDisconnectedColor
      onSelected: key => {
        root.disconnectedColorField.set(key);
      }
    }
  }

  NPluginSettingsField {
    field: root.disableToastNotificationsField
    NToggle {
      Layout.fillWidth: true
      label: pluginApi?.tr("settings.disableToastNotifications")
      description: pluginApi?.tr("settings.disableToastNotificationsDescription")
      checked: root.disableToastNotifications
      onToggled: checked => {
        root.disableToastNotificationsField.set(checked);
      }
    }
  }

  NBox {
    Layout.fillWidth: true
    Layout.topMargin: Style.marginM
    Layout.preferredHeight: Math.round(vpnSection.implicitHeight + Style.marginL * 2)

    ColumnLayout {
      id: vpnSection

      anchors.fill: parent
      anchors.margins: Style.marginM
      spacing: Style.marginM

      NLabel {
        label: pluginApi?.tr("settings.vpnConnections")
        Layout.fillWidth: true
      }

      NText {
        visible: root.vpnList.length === 0
        text: pluginApi?.tr("settings.noVpnConnections")
        pointSize: Style.fontSizeS
        color: AtmoColor.mOnSurfaceVariant
        Layout.leftMargin: Style.marginXS
      }

      NText {
        Layout.fillWidth: true
        visible: root.deleteBusy
        text: root.pluginApi?.tr("common.actionBusy") ?? ""
        wrapMode: Text.WordWrap
        color: AtmoColor.mOnSurfaceVariant
      }

      Repeater {
        model: root.vpnList

        NBox {
          id: vpnRow
          required property var modelData

          readonly property bool confirmingDelete: root.pendingDeleteUuid === modelData.uuid

          Layout.fillWidth: true
          Layout.leftMargin: Style.marginXS
          Layout.rightMargin: Style.marginXS
          implicitHeight: Math.round(rowContent.implicitHeight + Style.marginL)
          color: vpnRow.confirmingDelete ? Qt.alpha(AtmoColor.mError, 0.12) : AtmoColor.mSurface

          ColumnLayout {
            id: rowContent

            anchors.fill: parent
            anchors.leftMargin: Style.marginM
            anchors.rightMargin: Style.marginM
            anchors.topMargin: Style.marginS
            anchors.bottomMargin: Style.marginS
            spacing: Style.marginS

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              AtmoIcon {
                icon: "router"
                pointSize: Style.fontSizeXXL
                color: modelData.connected ? AtmoColor.mPrimary : AtmoColor.mOnSurfaceVariant
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                NText {
                  text: modelData.name
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightMedium
                  color: AtmoColor.mOnSurface
                  elide: Text.ElideRight
                  Layout.fillWidth: true
                }

                NText {
                  text: modelData.type || "vpn"
                  pointSize: Style.fontSizeXXS
                  color: AtmoColor.mOnSurfaceVariant
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                visible: !vpnRow.confirmingDelete
                icon: "edit"
                tooltipText: pluginApi?.tr("common.edit")
                baseSize: Style.baseWidgetSize * 0.75
                onClicked: {
                  main.editConnection(modelData.uuid);
                  close();
                }
              }

              AtmoIconButton {
                tooltipApi: root.pluginApi
                visible: !vpnRow.confirmingDelete
                icon: "trash-x"
                tooltipText: pluginApi?.tr("common.delete")
                baseSize: Style.baseWidgetSize * 0.75
                onClicked: {
                  root.pendingDeleteUuid = modelData.uuid;
                  root.pendingDeleteName = modelData.name;
                }
              }

              NButton {
                visible: vpnRow.confirmingDelete
                text: pluginApi?.tr("common.delete")
                fontSize: Style.fontSizeXS
                backgroundColor: AtmoColor.mError
                outlined: false
                onClicked: root.confirmRemoval()
              }

              NButton {
                visible: vpnRow.confirmingDelete
                text: pluginApi?.tr("common.cancel")
                fontSize: Style.fontSizeXS
                outlined: true
                onClicked: {
                  root.pendingDeleteUuid = "";
                  root.pendingDeleteName = "";
                }
              }
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Style.marginXS
        spacing: Style.marginS

        Item {
          Layout.fillWidth: true
        }

        NButton {
          text: pluginApi?.tr("settings.addVpn")
          icon: "add"
          fontSize: Style.fontSizeS
          outlined: true
          onClicked: {
            main.addConnection("vpn");
            close();
          }
        }

        NButton {
          text: pluginApi?.tr("settings.addWireguard")
          icon: "add"
          fontSize: Style.fontSizeS
          outlined: true
          onClicked: {
            main.addConnection("wireguard");
            close();
          }
        }
      }
    }
  }
}

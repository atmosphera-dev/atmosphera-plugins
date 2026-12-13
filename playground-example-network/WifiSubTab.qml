// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Settings/Tabs/Connections/WifiSubTab.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell

import qs.Commons
import qs.Portals
import qs.Services.Networking
import qs.Services.System
import qs.Services.UI
import qs.Widgets

Item {
  property var theme
  id: root

  property var feedback: null
  Layout.fillWidth: true
  implicitHeight: mainLayout.implicitHeight

  // Configuration for shared use (e.g. by NetworkPanel)
  readonly property bool showOnlyLists: true

  // State properties
  property string passwordSsid: ""
  property string identity: ""
  property string enterpriseEap: "peap"
  property string enterprisePhase2: "mschapv2"
  property string enterpriseAnonIdentity: ""
  property string enterpriseCaCert: ""
  property string expandedSsid: ""
  property string infoSsid: ""
  property int ipVersion: 4
  property bool detailsGrid: (Settings.data && Settings.data.network && Settings.data.network.wifiDetailsViewMode === "grid")

  // Freezing models for password entry
  property var cachedNetworks: ({})

  onPasswordSsidChanged: {
    if (passwordSsid && passwordSsid.length > 0) {
      try {
        cachedNetworks = JSON.parse(JSON.stringify(NetworkService.networks));
      } catch (e) {
        cachedNetworks = Object.assign({}, NetworkService.networks);
      }
    } else {
      cachedNetworks = ({});
    }
  }

  readonly property var activeNetworks: (passwordSsid && passwordSsid.length > 0) ? Object.values(cachedNetworks) : Object.values(NetworkService.networks)

  readonly property var connectedNetworks: {
    if (!NetworkService.wifiEnabled) {
      return [];
    }
    return activeNetworks.filter(n => n.connected).sort((a, b) => b.signal - a.signal);
  }

  readonly property var savedNetworks: {
    if (!NetworkService.wifiEnabled) {
      return [];
    }
    return activeNetworks.filter(n => !n.connected && n.existing).sort((a, b) => b.signal - a.signal);
  }

  readonly property var availableNetworks: {
    if (!NetworkService.wifiEnabled) {
      return [];
    }
    return activeNetworks.filter(n => !n.connected && !n.existing).sort((a, b) => b.signal - a.signal);
  }

  // Combined visibility check: tab must be visible AND the window must be visible
  readonly property bool effectivelyVisible: root.visible && Window.window && Window.window.visible

  readonly property string samplingId: "playground-network-list:" + String(root)

  onEffectivelyVisibleChanged: {
    if (effectivelyVisible) {
      SystemStatService.registerComponent(samplingId);
      if (NetworkService.wifiEnabled && !NetworkService.scanningActive && !showOnlyLists) {
        NetworkService.scan();
        NetworkService.refreshActiveWifiDetails();
      }
    } else {
      SystemStatService.unregisterComponent(samplingId);
    }
  }

  Component.onDestruction: {
    SystemStatService.unregisterComponent(samplingId);
  }

  // Actions
  function requestPassword(ssid) {
    passwordSsid = ssid;
    identity = "";
    enterpriseEap = "peap";
    enterprisePhase2 = "mschapv2";
    enterpriseAnonIdentity = "";
    enterpriseCaCert = "";
    expandedSsid = "";
  }
  function submitPassword(ssid, password, identity = "") {
    NetworkService.connect(ssid, password, false, identity, {
                             eap: enterpriseEap,
                             phase2: enterprisePhase2,
                             anonIdentity: enterpriseAnonIdentity,
                             caCert: enterpriseCaCert
                           });
    passwordSsid = "";
  }
  function cancelPassword() {
    passwordSsid = "";
  }
  function requestForget(ssid) {
    expandedSsid = (expandedSsid === ssid) ? "" : ssid;
  }
  function confirmForget(ssid) {
    NetworkService.forget(ssid);
    expandedSsid = "";
  }
  function cancelForget() {
    expandedSsid = "";
  }

  ColumnLayout {
    id: mainLayout
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: root.showOnlyLists ? root.theme.marginM : root.theme.marginL

    // Master Control Section
    NBox {
      visible: !root.showOnlyLists
      Layout.fillWidth: true
      Layout.preferredHeight: masterControlCol.implicitHeight + root.theme.margin2L
      color: root.theme.mSurface

      ColumnLayout {
        id: masterControlCol
        anchors.fill: parent
        anchors.margins: root.theme.marginL
        spacing: root.theme.marginM

        RowLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginM

          NToggle {
            label: I18n.tr("common.wifi")
            icon: NetworkService.wifiEnabled ? "wifi" : "wifi-off"
            checked: NetworkService.wifiEnabled
            enabled: !NetworkService.airplaneModeEnabled && NetworkService.wifiAvailable
            onToggled: checked => NetworkService.setWifiEnabled(checked)
            Layout.alignment: Qt.AlignVCenter
          }
        }

        NDivider {
          Layout.fillWidth: true
          visible: NetworkService.wifiEnabled
        }

        NText {
          visible: !root.showOnlyLists && NetworkService.wifiEnabled
          Layout.fillWidth: true
          text: I18n.tr("panels.connections.wifi-header-text")
          color: root.theme.mOnSurfaceVariant
          richTextEnabled: true
          wrapMode: Text.WordWrap
          horizontalAlignment: Text.AlignHCenter
        }
      }
    }

    Item {
      visible: !showOnlyLists
      Layout.fillWidth: true
    }

    // Network List [1] (Connected)
    NBox {
      id: connectedBox
      visible: root.connectedNetworks.length > 0 && NetworkService.wifiEnabled
      Layout.fillWidth: true
      Layout.preferredHeight: connectedCol.implicitHeight + root.theme.margin2M
      border.color: showOnlyLists ? root.theme.boxBorderColor : "transparent"
      color: showOnlyLists ? root.theme.mSurfaceVariant : "transparent"

      ColumnLayout {
        id: connectedCol
        anchors.fill: parent
        anchors.topMargin: root.theme.marginM
        anchors.bottomMargin: root.theme.marginM
        anchors.leftMargin: showOnlyLists ? root.theme.marginL : 0
        anchors.rightMargin: showOnlyLists ? root.theme.marginL : 0
        spacing: root.theme.marginM

        NLabel {
          label: I18n.tr("common.connected")
          Layout.fillWidth: true
          Layout.leftMargin: root.theme.marginS
        }

        Repeater {
          model: root.connectedNetworks
          delegate: nboxDelegate
        }
      }
    }

    // Network List [2] (Saved)
    NBox {
      id: savedBox
      visible: root.savedNetworks.length > 0 && NetworkService.wifiEnabled
      Layout.fillWidth: true
      Layout.preferredHeight: savedCol.implicitHeight + root.theme.margin2M
      border.color: showOnlyLists ? root.theme.boxBorderColor : "transparent"
      color: showOnlyLists ? root.theme.mSurfaceVariant : "transparent"

      ColumnLayout {
        id: savedCol
        anchors.fill: parent
        anchors.topMargin: root.theme.marginM
        anchors.bottomMargin: root.theme.marginM
        anchors.leftMargin: showOnlyLists ? root.theme.marginL : 0
        anchors.rightMargin: showOnlyLists ? root.theme.marginL : 0
        spacing: root.theme.marginM

        NLabel {
          label: I18n.tr("wifi.panel.known-networks")
          Layout.fillWidth: true
          Layout.leftMargin: root.theme.marginS
        }

        Repeater {
          model: root.savedNetworks
          delegate: nboxDelegate
        }
      }
    }

    // Network List [3] (Available)
    NBox {
      id: availableBox
      visible: root.availableNetworks.length > 0 && NetworkService.wifiEnabled
      Layout.fillWidth: true
      Layout.preferredHeight: availableCol.implicitHeight + root.theme.margin2M
      border.color: showOnlyLists ? root.theme.boxBorderColor : "transparent"
      color: showOnlyLists ? root.theme.mSurfaceVariant : "transparent"

      ColumnLayout {
        id: availableCol
        anchors.fill: parent
        anchors.topMargin: root.theme.marginM
        anchors.bottomMargin: root.theme.marginM
        anchors.leftMargin: showOnlyLists ? root.theme.marginL : 0
        anchors.rightMargin: showOnlyLists ? root.theme.marginL : 0
        spacing: root.theme.marginM

        RowLayout {
          Layout.fillWidth: true
          Layout.leftMargin: root.theme.marginS
          spacing: root.theme.marginS

          NLabel {
            label: I18n.tr("wifi.panel.available-networks")
            Layout.fillWidth: true
          }
        }

        Repeater {
          model: root.availableNetworks
          delegate: nboxDelegate
        }

        // Add hidden network button
        NBox {
          visible: !root.showOnlyLists
          Layout.fillWidth: true
          Layout.preferredHeight: addHiddenContent.implicitHeight + root.theme.margin2M
          color: addHiddenMouseArea.containsMouse ? root.theme.mSurfaceVariant : root.theme.mSurface
          radius: root.theme.radiusM

          RowLayout {
            id: addHiddenContent
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            AtmoIcon {
              icon: Icon.add
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mOnSurfaceVariant
            }

            NText {
              text: I18n.tr("wifi.panel.add-network")
              pointSize: root.theme.fontSizeM
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }
          }

          MouseArea {
            id: addHiddenMouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              addNetworkPopup.customSsid = "";
              addNetworkPopup.customPassword = "";
              addNetworkPopup.customSecurityKey = "wpa2-psk";
              addNetworkPopup.open();
            }
          }
        }
      }
    }

    Item {
      visible: !showOnlyLists && NetworkService.wifiEnabled
      Layout.fillWidth: true
    }

    // Airplane Mode
    NBox {
      id: miscSettingsBox
      visible: !root.showOnlyLists && NetworkService.wifiAvailable && BluetoothService.bluetoothAvailable
      Layout.fillWidth: true
      Layout.preferredHeight: miscSettingsCol.implicitHeight + root.theme.margin2XL
      color: root.theme.mSurface

      ColumnLayout {
        id: miscSettingsCol
        anchors.fill: parent
        anchors.margins: root.theme.marginXL
        spacing: root.theme.marginM

        NToggle {
          visible: NetworkService.wifiAvailable && BluetoothService.bluetoothAvailable
          label: I18n.tr("toast.airplane-mode.title")
          description: I18n.tr("toast.airplane-mode.description")
          icon: NetworkService.airplaneModeEnabled ? "plane" : "plane-off"
          checked: NetworkService.airplaneModeEnabled
          onToggled: checked => NetworkService.setAirplaneMode(checked)
        }
      }
    }
  }

  // Add Hidden Network Popup
  Popup {
    id: addNetworkPopup
    visible: false
    anchors.centerIn: parent
    width: Math.min(parent.width * 0.9, 400 * root.theme.uiScaleRatio)
    height: addNetworkContent.implicitHeight + root.theme.margin2L
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    property string customSsid: ""
    property string customPassword: ""
    property string customIdentity: ""
    property string customSecurityKey: "wpa2-psk"
    property string customEnterpriseEap: "peap"
    property string customEnterprisePhase2: "mschapv2"
    property string customEnterpriseAnonIdentity: ""
    property string customEnterpriseCaCert: ""
    property bool customShowPassword: false
    property bool customIsHidden: false

    onOpened: {
      customSsidInput.inputItem.forceActiveFocus();
    }

    // Make background transparent so we can use NDropShadow
    background: Item {}

    // Shadow effect (behind background)
    NDropShadow {
      anchors.fill: customPopupBg
      source: customPopupBg
      autoPaddingEnabled: true
      z: -1
    }

    Rectangle {
      id: customPopupBg
      anchors.fill: parent
      radius: root.theme.radiusL
      color: Qt.alpha(root.theme.mSurface, 0.95)
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    ColumnLayout {
      id: addNetworkContent
      anchors.centerIn: parent
      width: parent.width - (root.theme.marginL * 2)
      spacing: root.theme.marginM

      // Header with Icon
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NImageRounded {
          tooltipApi: root.feedback
          Layout.preferredWidth: root.theme.fontSizeXXL * 2
          Layout.preferredHeight: root.theme.fontSizeXXL * 2
          fallbackIcon: "wifi"
          borderWidth: 0
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: root.theme.marginXS

          NText {
            text: I18n.tr("wifi.panel.add-network")
            pointSize: root.theme.fontSizeL
            font.weight: root.theme.fontWeightBold
            color: root.theme.mOnSurface
            wrapMode: Text.Wrap
            Layout.fillWidth: true
          }
        }
      }

      // Input Fields
      NTextInput {
        id: customSsidInput
        Layout.fillWidth: true
        inputIconName: "wifi"
        placeholderText: I18n.tr("wifi.panel.network-name-ssid")
        label: I18n.tr("wifi.panel.network-name-ssid")
        text: addNetworkPopup.customSsid
        onTextChanged: addNetworkPopup.customSsid = text
        onEditingFinished: {
          if (addNetworkPopup.customSsid.length > 0 && (addNetworkPopup.customSecurityKey === "open" || addNetworkPopup.customPassword.length > 0)) {
            NetworkService.connect(addNetworkPopup.customSsid, addNetworkPopup.customPassword, addNetworkPopup.customIsHidden, addNetworkPopup.customSecurityKey, addNetworkPopup.customIdentity, {
                                     eap: addNetworkPopup.customEnterpriseEap,
                                     phase2: addNetworkPopup.customEnterprisePhase2,
                                     anonIdentity: addNetworkPopup.customEnterpriseAnonIdentity,
                                     caCert: addNetworkPopup.customEnterpriseCaCert
                                   });
            addNetworkPopup.close();
          }
        }
      }

      NComboBox {
        Layout.fillWidth: true
        model: NetworkService.supportedSecurityTypes
        currentKey: addNetworkPopup.customSecurityKey
        onSelected: key => {
          addNetworkPopup.customSecurityKey = key;
        }
      }

      ColumnLayout {
        visible: addNetworkPopup.customSecurityKey.indexOf("-eap") !== -1
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("wifi.enterprise.eap-method")
          model: [
            {
              key: "peap",
              name: "PEAP"
            },
            {
              key: "ttls",
              name: "TTLS"
            }
          ]
          currentKey: addNetworkPopup.customEnterpriseEap
          onSelected: key => addNetworkPopup.customEnterpriseEap = key
        }

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("wifi.enterprise.phase2-auth")
          model: [
            {
              key: "mschapv2",
              name: "MSCHAPv2"
            },
            {
              key: "pap",
              name: "PAP"
            },
            {
              key: "mschap",
              name: "MSCHAP"
            },
            {
              key: "chap",
              name: "CHAP"
            }
          ]
          currentKey: addNetworkPopup.customEnterprisePhase2
          onSelected: key => addNetworkPopup.customEnterprisePhase2 = key
        }
      }

      NTextInput {
        id: customAnonIdentityInput
        Layout.fillWidth: true
        inputIconName: "user-question"
        visible: addNetworkPopup.customSecurityKey.indexOf("-eap") !== -1
        placeholderText: I18n.tr("wifi.enterprise.anonymous-identity")
        label: I18n.tr("wifi.enterprise.anonymous-identity")
        text: addNetworkPopup.customEnterpriseAnonIdentity
        onTextChanged: addNetworkPopup.customEnterpriseAnonIdentity = text
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM
        visible: addNetworkPopup.customSecurityKey.indexOf("-eap") !== -1

        NTextInput {
          id: customCaCertInput
          Layout.fillWidth: true
          inputIconName: "certificate"
          placeholderText: I18n.tr("wifi.enterprise.ca-cert")
          label: I18n.tr("wifi.enterprise.ca-cert")
          text: addNetworkPopup.customEnterpriseCaCert
          onTextChanged: addNetworkPopup.customEnterpriseCaCert = text
        }

        AtmoIconButton {
          icon: Icon.folderOpen
          Layout.alignment: Qt.AlignBottom
          onClicked: caCertPicker.openForAddNetwork()
        }
      }

      NTextInput {
        id: customIdentityInput
        Layout.fillWidth: true
        inputIconName: "user"
        visible: addNetworkPopup.customSecurityKey.indexOf("-eap") !== -1
        placeholderText: I18n.tr("wifi.enterprise.username")
        label: I18n.tr("wifi.enterprise.username")
        text: addNetworkPopup.customIdentity
        onTextChanged: addNetworkPopup.customIdentity = text
      }

      NTextInput {
        id: customPasswordInput
        Layout.fillWidth: true
        inputIconName: "key"
        visible: addNetworkPopup.customSecurityKey !== "open"
        placeholderText: I18n.tr("common.password")
        label: I18n.tr("common.password")
        text: addNetworkPopup.customPassword
        onTextChanged: addNetworkPopup.customPassword = text
        inputItem.echoMode: addNetworkPopup.customShowPassword ? TextInput.Normal : TextInput.Password
        onEditingFinished: {
          if (addNetworkPopup.customSsid.length > 0 && addNetworkPopup.customPassword.length > 0) {
            NetworkService.connect(addNetworkPopup.customSsid, addNetworkPopup.customPassword, addNetworkPopup.customIsHidden, addNetworkPopup.customSecurityKey, addNetworkPopup.customIdentity, {
                                     eap: addNetworkPopup.customEnterpriseEap,
                                     phase2: addNetworkPopup.customEnterprisePhase2,
                                     anonIdentity: addNetworkPopup.customEnterpriseAnonIdentity,
                                     caCert: addNetworkPopup.customEnterpriseCaCert
                                   });
            addNetworkPopup.close();
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NCheckbox {
          Layout.fillWidth: true
          label: I18n.tr("wifi.panel.show-password")
          checked: addNetworkPopup.customShowPassword
          onToggled: checked => addNetworkPopup.customShowPassword = checked
          visible: addNetworkPopup.customSecurityKey !== "open"
        }

        NCheckbox {
          Layout.fillWidth: true
          label: I18n.tr("wifi.panel.hidden-network")
          checked: addNetworkPopup.customIsHidden
          onToggled: checked => addNetworkPopup.customIsHidden = checked
        }
      }

      // Actions
      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: root.theme.marginS
        spacing: root.theme.marginM

        Item {
          Layout.fillWidth: true
        } // Spacer

        NButton {
          text: I18n.tr("common.cancel")
          backgroundColor: root.theme.mSurfaceVariant
          textColor: root.theme.mOnSurfaceVariant
          outlined: false
          onClicked: addNetworkPopup.close()
        }

        NButton {
          text: I18n.tr("common.connect")
          backgroundColor: root.theme.mPrimary
          textColor: root.theme.mOnPrimary
          enabled: addNetworkPopup.customSsid.length > 0 && (addNetworkPopup.customSecurityKey === "open" || addNetworkPopup.customPassword.length > 0) && (addNetworkPopup.customSecurityKey.indexOf("-eap") === -1 || addNetworkPopup.customIdentity.length > 0)
          onClicked: {
            NetworkService.connect(addNetworkPopup.customSsid, addNetworkPopup.customPassword, addNetworkPopup.customIsHidden, addNetworkPopup.customSecurityKey, addNetworkPopup.customIdentity, {
                                     eap: addNetworkPopup.customEnterpriseEap,
                                     phase2: addNetworkPopup.customEnterprisePhase2,
                                     anonIdentity: addNetworkPopup.customEnterpriseAnonIdentity,
                                     caCert: addNetworkPopup.customEnterpriseCaCert
                                   });
            addNetworkPopup.close();
          }
        }
      }
    }
  }

  // Shared Delegate
  Component {
    id: nboxDelegate
    NBox {
      id: networkItem
      required property var modelData

      readonly property bool isBusy: NetworkService.connectingTo === modelData.ssid || NetworkService.disconnectingFrom === modelData.ssid || NetworkService.forgettingNetwork === modelData.ssid
      readonly property bool isExpanded: root.infoSsid === modelData.ssid
      readonly property bool isEnterprise: NetworkService.isEnterprise(modelData.security)

      function getContentColors(defaultColors = [root.theme.mSurface, root.theme.mOnSurface]) {
        if (root.passwordSsid === modelData.ssid || NetworkService.connectingTo === modelData.ssid) {
          return [root.theme.mPrimary, root.theme.mOnPrimary];
        }
        if (modelData.connected && NetworkService.internetConnectivity && NetworkService.disconnectingFrom !== modelData.ssid) {
          return [root.theme.mPrimary, root.theme.mOnPrimary];
        }
        if (NetworkService.disconnectingFrom === modelData.ssid || NetworkService.forgettingNetwork === modelData.ssid) {
          return [root.theme.mError, root.theme.mOnError];
        }
        if (modelData.connected && !NetworkService.internetConnectivity) {
          return [root.theme.mError, root.theme.mOnError];
        }
        return defaultColors;
      }

      Layout.fillWidth: true
      Layout.preferredHeight: deviceColumn.implicitHeight + (root.theme.marginXL)
      radius: root.theme.radiusM
      clip: true
      forceOpaque: true
      color: networkItem.getContentColors()[0]

      ColumnLayout {
        id: deviceColumn
        anchors.fill: parent
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginS

        RowLayout {
          id: deviceLayout
          Layout.fillWidth: true
          spacing: root.theme.marginM
          Layout.alignment: Qt.AlignVCenter

          AtmoIcon {
            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            icon: NetworkService.getSignalInfo(modelData.signal, modelData.connected).icon
            pointSize: root.theme.fontSizeXXL
            color: networkItem.getContentColors()[1]

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              onEntered: root.feedback?.showTooltip(parent, NetworkService.getSignalInfo(modelData.signal, modelData.connected).label + " (" + modelData.signal + "%)")
              onExited: root.feedback?.hideTooltip(parent)
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginXXS

            NText {
              text: modelData.ssid
              pointSize: root.theme.fontSizeM
              font.weight: modelData.connected ? root.theme.fontWeightBold : root.theme.fontWeightMedium
              elide: Text.ElideRight
              color: networkItem.getContentColors()[1]
              Layout.fillWidth: true
            }

            RowLayout {
              spacing: root.theme.marginXS

              AtmoIcon {
                icon: NetworkService.isSecured(modelData.security) ? "lock" : "lock-open"
                pointSize: root.theme.fontSizeXXS
                color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
                visible: !modelData.connected && NetworkService.disconnectingFrom !== modelData.ssid && NetworkService.forgettingNetwork !== modelData.ssid
              }

              NText {
                text: {
                  if (NetworkService.disconnectingFrom === modelData.ssid) {
                    return I18n.tr("wifi.panel.disconnecting");
                  }
                  if (NetworkService.forgettingNetwork === modelData.ssid) {
                    return I18n.tr("wifi.panel.forgetting");
                  }
                  if (modelData.connected) {
                    switch (NetworkService.networkConnectivity) {
                    case "full":
                      return I18n.tr("common.connected");
                    case "limited":
                      return I18n.tr("wifi.panel.internet-limited");
                    case "portal":
                      return I18n.tr("wifi.panel.action-required");
                    default:
                      return NetworkService.networkConnectivity;
                    }
                  }
                  return NetworkService.isSecured(modelData.security) ? modelData.security : I18n.tr("wifi.panel.security-open");
                }
                pointSize: root.theme.fontSizeXXS
                color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
              }

              // Network speed indicators (visible when connected and speed > 0)
              RowLayout {
                visible: (modelData.connected && NetworkService.networkConnectivity === "full") && (SystemStatService.rxSpeed > 0 || SystemStatService.txSpeed > 0)
                spacing: 2
                Layout.leftMargin: root.theme.marginXS
                Layout.fillWidth: false

                AtmoIcon {
                  visible: SystemStatService.rxSpeed > 0
                  icon: Icon.networkDownload
                  pointSize: root.theme.fontSizeXXS
                  color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
                }

                NText {
                  visible: SystemStatService.rxSpeed > 0
                  text: SystemStatService.formatSpeed(SystemStatService.rxSpeed)
                  pointSize: root.theme.fontSizeXXS
                  color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
                  elide: Text.ElideNone
                }

                Item {
                  visible: SystemStatService.rxSpeed > 0 && SystemStatService.txSpeed > 0
                  width: root.theme.marginXS
                  height: 1
                }

                AtmoIcon {
                  visible: SystemStatService.txSpeed > 0
                  icon: Icon.networkUpload
                  pointSize: root.theme.fontSizeXXS
                  color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
                }

                NText {
                  visible: SystemStatService.txSpeed > 0
                  text: SystemStatService.formatSpeed(SystemStatService.txSpeed)
                  pointSize: root.theme.fontSizeXXS
                  color: Qt.alpha(networkItem.getContentColors()[1], root.theme.opacityHeavy)
                  elide: Text.ElideNone
                }
              }
            }
          }

          Item {
            Layout.fillWidth: true
          }

          RowLayout {
            spacing: root.theme.marginS

            NBusyIndicator {
              visible: networkItem.isBusy
              running: visible && root.effectivelyVisible
              color: networkItem.getContentColors()[1]
              size: root.theme.baseWidgetSize * 0.5
            }

            AtmoIconButton {
              tooltipApi: root.feedback
              visible: modelData.connected && NetworkService.disconnectingFrom !== modelData.ssid
              icon: Icon.info
              tooltipText: I18n.tr("common.info")
              baseSize: root.theme.baseWidgetSize * 0.75
              colorBg: root.theme.mSurfaceVariant
              colorFg: root.theme.mOnSurface
              colorBorder: "transparent"
              colorBorderHover: "transparent"
              onClicked: {
                if (root.infoSsid === modelData.ssid) {
                  root.infoSsid = "";
                } else {
                  root.infoSsid = modelData.ssid;
                  NetworkService.refreshActiveWifiDetails();
                }
              }
            }

            AtmoIconButton {
              tooltipApi: root.feedback
              visible: !root.showOnlyLists && modelData.existing && !modelData.connected && !networkItem.isBusy
              icon: Icon.trash
              tooltipText: I18n.tr("tooltips.forget-network")
              baseSize: root.theme.baseWidgetSize * 0.75
              colorBg: root.theme.mPrimary
              colorFg: root.theme.mOnPrimary
              colorBorder: "transparent"
              colorBorderHover: "transparent"
              onClicked: root.requestForget(modelData.ssid)
            }

            NButton {
              id: button
              visible: !modelData.connected && NetworkService.connectingTo !== modelData.ssid && root.passwordSsid !== modelData.ssid
              enabled: !NetworkService.connecting && !networkItem.isBusy
              fontSize: root.theme.fontSizeS
              backgroundColor: root.theme.mPrimary
              textColor: root.theme.mOnPrimary
              text: I18n.tr("common.connect")
              onClicked: {
                if (modelData.existing || !NetworkService.isSecured(modelData.security)) {
                  NetworkService.connect(modelData.ssid);
                } else {
                  root.requestPassword(modelData.ssid);
                }
              }
            }

            NButton {
              id: disconnectButton
              visible: modelData.connected && NetworkService.disconnectingFrom !== modelData.ssid
              text: I18n.tr("common.disconnect")
              fontSize: root.theme.fontSizeS
              backgroundColor: root.theme.mSurfaceVariant
              textColor: root.theme.mOnSurface
              onClicked: NetworkService.disconnect(modelData.ssid)
            }
          }
        }

        // Connection info details
        Rectangle {
          visible: networkItem.isExpanded
          Layout.fillWidth: true
          implicitHeight: infoColumn.implicitHeight + root.theme.margin2S
          radius: root.theme.radiusXS
          color: root.theme.mSurfaceVariant
          border.width: root.theme.borderS
          border.color: root.theme.boxBorderColor
          clip: true

          onVisibleChanged: {
            if (visible && infoColumn && infoColumn.forceLayout) {
              Qt.callLater(function () {
                infoColumn.forceLayout();
              });
            }
          }

          AtmoIconButton {
            tooltipApi: root.feedback
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: root.theme.marginS
            icon: root.detailsGrid ? "layout-list" : "layout-grid"
            tooltipText: root.detailsGrid ? I18n.tr("tooltips.list-view") : I18n.tr("tooltips.grid-view")
            baseSize: root.theme.baseWidgetSize * 0.65
            onClicked: {
              root.detailsGrid = !root.detailsGrid;
              Settings.data.network.wifiDetailsViewMode = root.detailsGrid ? "grid" : "list";
            }
            z: 1
          }

          GridLayout {
            id: infoColumn
            anchors.fill: parent
            anchors.margins: root.theme.marginS
            flow: root.detailsGrid ? GridLayout.TopToBottom : GridLayout.LeftToRight
            rows: root.detailsGrid ? 3 : 6
            columns: root.detailsGrid ? 2 : 1
            columnSpacing: root.theme.marginM
            rowSpacing: root.theme.marginXS
            onColumnsChanged: {
              if (infoColumn.forceLayout) {
                Qt.callLater(function () {
                  infoColumn.forceLayout();
                });
              }
            }

            // --- Item 1: Interface ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.network
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("wifi.panel.interface"))
                  onExited: root.feedback?.hideTooltip(parent)
                }
              }
              NText {
                text: NetworkService.activeWifiIf || "-"
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                Layout.fillWidth: true
                wrapMode: root.detailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                elide: root.detailsGrid ? Text.ElideRight : Text.ElideNone
                maximumLineCount: root.detailsGrid ? 1 : 6
                clip: true

                MouseArea {
                  anchors.fill: parent
                  enabled: (NetworkService.activeWifiIf && NetworkService.activeWifiIf.length > 0)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    const value = NetworkService.activeWifiIf || "";
                    if (value.length > 0) {
                      Quickshell.execDetached(["wl-copy", value]);
                      root.feedback?.showToast(root, {
                                                 kind: "notice",
                                                 title: I18n.tr("common.wifi"),
                                                 description: I18n.tr("common.copied-to-clipboard"),
                                                 icon: "wifi"
                                               });
                    }
                  }
                }
              }
            }
            // --- Item 2: Band & Channel & Width of channel ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.router
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("common.frequency"))
                  onExited: root.feedback?.hideTooltip(parent)
                }
              }
              NText {
                text: NetworkService.activeWifiDetails.band || "-"
                pointSize: root.theme.fontSizeXS
                Layout.fillWidth: true
              }
            }
            // --- Item 3: Link Speed ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.gauge
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("wifi.panel.link-speed"))
                  onExited: root.feedback?.hideTooltip(parent)
                }
              }
              NText {
                text: (NetworkService.activeWifiDetails.rateShort && NetworkService.activeWifiDetails.rateShort.length > 0) ? NetworkService.activeWifiDetails.rateShort : ((NetworkService.activeWifiDetails.rate && NetworkService.activeWifiDetails.rate.length > 0) ? NetworkService.activeWifiDetails.rate : "-")
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                Layout.fillWidth: true
              }
            }
            // --- Item 4: IPv4 || IPv6 ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.network
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.ipv4") : I18n.tr("wifi.panel.ipv6"))
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                    root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.ipv4") : I18n.tr("wifi.panel.ipv6"));
                  }
                }
              }
              NText {
                text: root.ipVersion === 4 ? (NetworkService.activeWifiDetails.ipv4 || "-") : ((NetworkService.activeWifiDetails.ipv6 || []).join(", ") || "-")
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                Layout.fillWidth: true

                MouseArea {
                  anchors.fill: parent
                  enabled: root.ipVersion === 4 ? !!(NetworkService.activeWifiDetails.ipv4 && NetworkService.activeWifiDetails.ipv4.length > 0) : !!(NetworkService.activeWifiDetails.ipv6 && NetworkService.activeWifiDetails.ipv6.length > 0)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    const value = root.ipVersion === 4 ? (NetworkService.activeWifiDetails.ipv4 || "") : ((NetworkService.activeWifiDetails.ipv6 || []).join(", ") || "");
                    if (value.length > 0) {
                      Quickshell.execDetached(["wl-copy", value]);
                      root.feedback?.showToast(root, {
                                                 kind: "notice",
                                                 title: I18n.tr("common.wifi"),
                                                 description: I18n.tr("common.copied-to-clipboard"),
                                                 icon: "wifi"
                                               });
                    }
                  }
                }
              }
            }
            // --- Item 5: DNS ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.world
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv6") + ")")
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                    root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv6") + ")");
                  }
                }
              }
              NText {
                text: root.ipVersion === 4 ? ((NetworkService.activeWifiDetails.dns4 || []).join(", ") || "-") : ((NetworkService.activeWifiDetails.dns6 || []).join(", ") || "-")
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                Layout.fillWidth: true

                MouseArea {
                  anchors.fill: parent
                  enabled: root.ipVersion === 4 ? !!(NetworkService.activeWifiDetails.dns4 && NetworkService.activeWifiDetails.dns4.length > 0) : !!(NetworkService.activeWifiDetails.dns6 && NetworkService.activeWifiDetails.dns6.length > 0)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    const value = root.ipVersion === 4 ? ((NetworkService.activeWifiDetails.dns4 || []).join(", ") || "") : ((NetworkService.activeWifiDetails.dns6 || []).join(", ") || "");
                    if (value.length > 0) {
                      Quickshell.execDetached(["wl-copy", value]);
                      root.feedback?.showToast(root, {
                                                 kind: "notice",
                                                 title: I18n.tr("common.wifi"),
                                                 description: I18n.tr("common.copied-to-clipboard"),
                                                 icon: "wifi"
                                               });
                    }
                  }
                }
              }
            }
            // --- Item 6: Gateway ---
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              spacing: root.theme.marginXS
              AtmoIcon {
                icon: Icon.router
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv6") + ")")
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                    root.feedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv6") + ")");
                  }
                }
              }
              NText {
                text: root.ipVersion === 4 ? (NetworkService.activeWifiDetails.gateway4 || "-") : ((NetworkService.activeWifiDetails.gateway6 || []).join(", ") || "-")
                pointSize: root.theme.fontSizeXS
                color: root.theme.mOnSurface
                Layout.fillWidth: true

                MouseArea {
                  anchors.fill: parent
                  enabled: root.ipVersion === 4 ? !!(NetworkService.activeWifiDetails.gateway4 && NetworkService.activeWifiDetails.gateway4.length > 0) : !!(NetworkService.activeWifiDetails.gateway6 && NetworkService.activeWifiDetails.gateway6.length > 0)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.feedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                  onExited: root.feedback?.hideTooltip(parent)
                  onClicked: {
                    const value = root.ipVersion === 4 ? (NetworkService.activeWifiDetails.gateway4 || "") : ((NetworkService.activeWifiDetails.gateway6 || []).join(", ") || "");
                    if (value.length > 0) {
                      Quickshell.execDetached(["wl-copy", value]);
                      root.feedback?.showToast(root, {
                                                 kind: "notice",
                                                 title: I18n.tr("common.wifi"),
                                                 description: I18n.tr("common.copied-to-clipboard"),
                                                 icon: "wifi"
                                               });
                    }
                  }
                }
              }
            }
          }
        }

        // Password input overlay-style within card
        Rectangle {
          visible: root.passwordSsid === modelData.ssid && !networkItem.isBusy
          Layout.fillWidth: true
          height: passwordLayout.implicitHeight + root.theme.margin2S
          color: root.theme.mSurfaceVariant
          border.color: root.theme.mOutline
          border.width: root.theme.borderS
          radius: root.theme.iRadiusXS

          ColumnLayout {
            id: passwordLayout
            anchors.fill: parent
            anchors.margins: root.theme.marginS
            spacing: root.theme.marginS

            // Inputs Container
            ColumnLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              // Enterprise Configuration
              ColumnLayout {
                visible: networkItem.isEnterprise
                Layout.fillWidth: true
                spacing: root.theme.marginS

                NComboBox {
                  Layout.fillWidth: true
                  label: I18n.tr("wifi.enterprise.eap-method")
                  model: [
                    {
                      key: "peap",
                      name: "PEAP"
                    },
                    {
                      key: "ttls",
                      name: "TTLS"
                    }
                  ]
                  currentKey: root.enterpriseEap
                  onSelected: key => root.enterpriseEap = key
                }

                NComboBox {
                  Layout.fillWidth: true
                  label: I18n.tr("wifi.enterprise.phase2-auth")
                  model: [
                    {
                      key: "mschapv2",
                      name: "MSCHAPv2"
                    },
                    {
                      key: "pap",
                      name: "PAP"
                    },
                    {
                      key: "mschap",
                      name: "MSCHAP"
                    },
                    {
                      key: "chap",
                      name: "CHAP"
                    }
                  ]
                  currentKey: root.enterprisePhase2
                  onSelected: key => root.enterprisePhase2 = key
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginS

                  Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.theme.baseWidgetSize * 0.9
                    radius: root.theme.iRadiusXS
                    color: root.theme.mSurface
                    border.color: caCertInput.activeFocus ? root.theme.mSecondary : root.theme.mOutline
                    border.width: root.theme.borderS

                    TextInput {
                      id: caCertInput
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      anchors.margins: root.theme.marginS
                      font.family: Settings.data.ui.fontFixed
                      font.pointSize: root.theme.fontSizeS
                      color: root.theme.mOnSurface
                      selectByMouse: true
                      text: root.enterpriseCaCert
                      onTextChanged: root.enterpriseCaCert = text

                      NText {
                        visible: parent.text.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("wifi.enterprise.ca-cert")
                        color: root.theme.mOnSurfaceVariant
                        pointSize: root.theme.fontSizeS
                      }
                    }
                  }

                  AtmoIconButton {
                    icon: Icon.folderOpen
                    baseSize: root.theme.baseWidgetSize * 0.75
                    onClicked: caCertPicker.openForInline()
                  }
                }
              }

              // Anonymous Identity field (Enterprise only)
              Rectangle {
                visible: networkItem.isEnterprise
                Layout.fillWidth: true
                Layout.preferredHeight: root.theme.baseWidgetSize * 0.9
                radius: root.theme.iRadiusXS
                color: root.theme.mSurface
                border.color: anonIdentityInput.activeFocus ? root.theme.mSecondary : root.theme.mOutline
                border.width: root.theme.borderS

                TextInput {
                  id: anonIdentityInput
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: root.theme.marginS
                  font.family: Settings.data.ui.fontFixed
                  font.pointSize: root.theme.fontSizeS
                  color: root.theme.mOnSurface
                  selectByMouse: true
                  text: root.enterpriseAnonIdentity
                  onTextChanged: root.enterpriseAnonIdentity = text
                  onEditingFinished: identityInput.forceActiveFocus()

                  NText {
                    visible: parent.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("wifi.enterprise.anonymous-identity")
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeS
                  }
                }
              }

              // Identity field (Enterprise only)
              Rectangle {
                visible: networkItem.isEnterprise
                Layout.fillWidth: true
                Layout.preferredHeight: root.theme.baseWidgetSize * 0.9
                radius: root.theme.iRadiusXS
                color: root.theme.mSurface
                border.color: identityInput.activeFocus ? root.theme.mSecondary : root.theme.mOutline
                border.width: root.theme.borderS

                TextInput {
                  id: identityInput
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: root.theme.marginS
                  font.family: Settings.data.ui.fontFixed
                  font.pointSize: root.theme.fontSizeS
                  color: root.theme.mOnSurface
                  selectByMouse: true
                  onVisibleChanged: {
                    if (visible) {
                      forceActiveFocus();
                    }
                  }
                  onEditingFinished: pwdInput.forceActiveFocus()

                  NText {
                    visible: parent.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("wifi.enterprise.username")
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeS
                  }
                }
              }

              // Password field
              Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.theme.baseWidgetSize * 0.9
                radius: root.theme.iRadiusXS
                color: root.theme.mSurface
                border.color: pwdInput.activeFocus ? root.theme.mSecondary : root.theme.mOutline
                border.width: root.theme.borderS

                TextInput {
                  id: pwdInput
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: root.theme.marginS
                  font.family: Settings.data.ui.fontFixed
                  font.pointSize: root.theme.fontSizeS
                  color: root.theme.mOnSurface
                  echoMode: TextInput.Password
                  selectByMouse: true
                  passwordCharacter: "●"
                  onVisibleChanged: {
                    if (visible && !networkItem.isEnterprise) {
                      forceActiveFocus();
                    }
                  }
                  onEditingFinished: {
                    if (text && !NetworkService.connecting) {
                      if (!networkItem.isEnterprise || identityInput.text.length > 0) {
                        root.submitPassword(modelData.ssid, text, identityInput.text);
                      }
                    }
                  }

                  NText {
                    visible: parent.text.length === 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: networkItem.isEnterprise ? I18n.tr("wifi.enterprise.password") : I18n.tr("wifi.panel.enter-password")
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeS
                  }
                }
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: root.theme.marginS

              Item {
                Layout.fillWidth: true
              }

              NButton {
                text: I18n.tr("common.connect")
                fontSize: root.theme.fontSizeS
                enabled: pwdInput.text.length > 0 && (!networkItem.isEnterprise || identityInput.text.length > 0) && !NetworkService.connecting
                outlined: true
                onClicked: root.submitPassword(modelData.ssid, pwdInput.text, identityInput.text)
              }

              AtmoIconButton {
                icon: Icon.close
                baseSize: root.theme.baseWidgetSize * 0.75
                onClicked: root.cancelPassword()
              }
            }
          }
        }

        // Forget network confirmation within card
        Rectangle {
          visible: root.expandedSsid === modelData.ssid && !networkItem.isBusy
          Layout.fillWidth: true
          height: forgetRow.implicitHeight + root.theme.margin2S
          color: root.theme.mSurfaceVariant
          radius: root.theme.radiusS
          border.width: root.theme.borderS
          border.color: root.theme.mOutline

          RowLayout {
            id: forgetRow
            anchors.fill: parent
            anchors.margins: root.theme.marginS
            spacing: root.theme.marginM

            RowLayout {
              AtmoIcon {
                icon: Icon.trash
                pointSize: root.theme.fontSizeL
                color: root.theme.mError
              }

              NText {
                text: I18n.tr("wifi.panel.forget-network")
                pointSize: root.theme.fontSizeS
                color: root.theme.mError
                Layout.fillWidth: true
              }
            }

            NButton {
              id: forgetButton
              text: I18n.tr("wifi.panel.forget")
              fontSize: root.theme.fontSizeXXS
              backgroundColor: root.theme.mError
              outlined: !forgetButton.hovered
              onClicked: root.confirmForget(modelData.ssid)
            }

            AtmoIconButton {
              icon: Icon.close
              baseSize: root.theme.baseWidgetSize * 0.75
              onClicked: root.cancelForget()
            }
          }
        }
      }
    }
  }

  PortalFilePicker {
    id: caCertPicker
    title: I18n.tr("wifi.enterprise.ca-cert")
    nameFilters: ["*.pem", "*.crt", "*.cer", "*.der", "*"]

    property bool isForAddNetwork: false

    function openForInline() {
      isForAddNetwork = false;
      openFilePicker();
    }

    function openForAddNetwork() {
      isForAddNetwork = true;
      openFilePicker();
    }

    onAccepted: paths => {
      if (paths.length > 0) {
        if (isForAddNetwork) {
          addNetworkPopup.customEnterpriseCaCert = paths[0];
        } else {
          root.enterpriseCaCert = paths[0];
        }
      }
    }
  }
}

// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Network/NetworkPanel.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Networking
import qs.Services.System
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var panelFeedback: pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  implicitWidth: contentPreferredWidth
  implicitHeight: contentPreferredHeight
  readonly property real contentPreferredHeight: panelContent.contentPreferredHeight

  readonly property real contentPreferredWidth: Math.round(440 * root.theme.uiScaleRatio)
  readonly property real maxContentHeight: Math.round(500 * root.theme.uiScaleRatio)

  // Info panel collapsed by default, view mode persisted in settings
  // Ethernet details UI state (mirrors Wi‑Fi info behavior)
  property bool ethernetInfoExpanded: false
  property bool ethernetDetailsGrid: (Settings.data.network.wifiDetailsViewMode === "grid")
  property int ipVersion: 4

  // Unified panel view mode: "wifi" | "ethernet" (persisted)
  property string panelViewMode: "wifi"
  property bool panelViewPersistEnabled: false

  onPanelViewModeChanged: {
    // Persist last view (only after restored the initial value)
    if (panelViewPersistEnabled) {
      Settings.data.network.networkPanelView = panelViewMode;
    }
    if (panelViewMode === "wifi") {
      ethernetInfoExpanded = false;
      if (NetworkService.wifiEnabled && !NetworkService.scanningActive) {
        NetworkService.scan();
        NetworkService.refreshActiveWifiDetails();
      }
    } else {
      if (NetworkService.ethernetConnected) {
        NetworkService.refreshActiveEthernetDetails();
      }
    }
  }

  // Effectively visible tracking
  readonly property bool effectivelyVisible: root.visible && Window.window && Window.window.visible

  // The native panel and each copied panel can overlap during a transition.
  readonly property string samplingId: "playground-network-panel:" + String(root)

  Component.onDestruction: SystemStatService.unregisterComponent(samplingId)

  onEffectivelyVisibleChanged: {
    if (effectivelyVisible) {
      SystemStatService.registerComponent(samplingId);
      if (NetworkService.wifiEnabled && !NetworkService.scanningActive) {
        NetworkService.scan();
        NetworkService.refreshActiveWifiDetails();
      }
      if (NetworkService.ethernetConnected) {
        NetworkService.refreshActiveEthernetDetails();
      }
    } else {
      SystemStatService.unregisterComponent(samplingId);
    }
  }

  Component.onCompleted: {
    // Restore last view if valid, otherwise choose what's available (prefer Wi‑Fi when both exist)
    if (Settings.data.network.networkPanelView) {
      const last = Settings.data.network.networkPanelView;
      if (last === "ethernet" && NetworkService.ethernetAvailable) {
        panelViewMode = "ethernet";
      } else {
        panelViewMode = "wifi";
      }
    } else {
      if (!NetworkService.wifiEnabled && NetworkService.ethernetAvailable) {
        panelViewMode = "ethernet";
      } else {
        panelViewMode = "wifi";
      }
    }
    panelViewPersistEnabled = true;
  }

  Rectangle {
    id: panelContent
    anchors.fill: parent
    color: "transparent"

    property real contentPreferredHeight: Math.min(root.maxContentHeight, mainColumn.implicitHeight + root.theme.margin2L)

    ColumnLayout {
      id: mainColumn
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Header
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: header.implicitHeight + root.theme.margin2M

        ColumnLayout {
          id: header
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
            AtmoIcon {
              id: modeIcon
              icon: panelViewMode === "wifi" ? (NetworkService.wifiEnabled ? "wifi" : "wifi-off") : (NetworkService.ethernetAvailable ? (NetworkService.ethernetConnected ? "ethernet" : "ethernet") : "ethernet-off")
              pointSize: root.theme.fontSizeXXL
              color: {
                if (panelViewMode === "wifi") {
                  return NetworkService.wifiEnabled ? root.theme.mPrimary : root.theme.mOnSurfaceVariant;
                } else {
                  return NetworkService.ethernetConnected ? root.theme.mPrimary : root.theme.mOnSurfaceVariant;
                }
              }
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                  if (panelViewMode === "wifi") {
                    if (NetworkService.ethernetAvailable) {
                      panelViewMode = "ethernet";
                    } else {
                      root.panelFeedback?.showTooltip(parent, I18n.tr("wifi.panel.no-ethernet-devices"));
                    }
                  } else {
                    panelViewMode = "wifi";
                  }
                }
                onEntered: root.panelFeedback?.showTooltip(parent, panelViewMode === "wifi" ? I18n.tr("common.wifi") : I18n.tr("common.ethernet"))
                onExited: root.panelFeedback?.hideTooltip(parent)
              }
            }

            NLabel {
              label: panelViewMode === "wifi" ? I18n.tr("common.wifi") : I18n.tr("common.ethernet")
              Layout.fillWidth: true
            }

            NToggle {
              id: wifiSwitch
              visible: panelViewMode === "wifi"
              checked: NetworkService.wifiEnabled
              enabled: !NetworkService.airplaneModeEnabled && NetworkService.wifiAvailable
              onToggled: checked => NetworkService.setWifiEnabled(checked)
              baseSize: root.theme.baseWidgetSize * 0.7 // Slightly smaller
            }

            AtmoIconButton {
              tooltipApi: root.panelFeedback
              icon: Icon.settings
              tooltipText: I18n.tr("tooltips.open-settings")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: SettingsPanelService.openToTab(15, 0, screen)
            }

            AtmoIconButton {
              tooltipApi: root.panelFeedback
              icon: Icon.close
              tooltipText: I18n.tr("common.close")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: root.pluginApi.closePanel(root.screen)
            }
          }

          // Mode switch (Wi‑Fi / Ethernet)
          NTabBar {
            id: modeTabBar
            visible: NetworkService.ethernetAvailable && NetworkService.wifiAvailable
            margins: root.theme.marginS
            Layout.fillWidth: true
            spacing: root.theme.marginM
            distributeEvenly: true
            currentIndex: root.panelViewMode === "wifi" ? 0 : 1
            onCurrentIndexChanged: {
              root.panelViewMode = (currentIndex === 0) ? "wifi" : "ethernet";
            }

            NTabButton {
              text: I18n.tr("common.wifi")
              tabIndex: 0
              checked: modeTabBar.currentIndex === 0
            }

            NTabButton {
              text: I18n.tr("common.ethernet")
              tabIndex: 1
              checked: modeTabBar.currentIndex === 1
            }
          }
        }
      }

      // Unified scrollable content (Wi‑Fi or Ethernet view)
      ColumnLayout {
        id: wifiSectionContainer
        visible: true
        Layout.fillWidth: true
        spacing: root.theme.marginM

        // Error message
        Rectangle {
          visible: panelViewMode === "wifi" && NetworkService.lastError.length > 0
          Layout.fillWidth: true
          Layout.preferredHeight: errorRow.implicitHeight + root.theme.margin2M
          color: Qt.alpha(root.theme.mError, 0.1)
          radius: root.theme.radiusS
          border.width: root.theme.borderS
          border.color: root.theme.mError

          RowLayout {
            id: errorRow
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginS

            AtmoIcon {
              icon: Icon.warning
              pointSize: root.theme.fontSizeL
              color: root.theme.mError
            }

            NText {
              text: NetworkService.lastError
              color: root.theme.mError
              pointSize: root.theme.fontSizeS
              wrapMode: Text.Wrap
              Layout.fillWidth: true
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: Icon.close
              baseSize: root.theme.baseWidgetSize * 0.6
              onClicked: NetworkService.lastError = ""
            }
          }
        }

        // Unified scrollable content
        NScrollView {
          id: contentScroll
          Layout.fillWidth: true
          Layout.fillHeight: true
          horizontalPolicy: ScrollBar.AlwaysOff
          verticalPolicy: ScrollBar.AsNeeded
          reserveScrollbarSpace: false
          gradientColor: root.theme.mSurface

          ColumnLayout {
            id: contentColumn
            width: contentScroll.availableWidth
            spacing: root.theme.marginM

            // Wi‑Fi disabled state
            NBox {
              id: disabledBox
              visible: panelViewMode === "wifi" && !NetworkService.wifiEnabled
              Layout.fillWidth: true
              Layout.preferredHeight: disabledColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: disabledColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginL

                Item {
                  Layout.fillHeight: true
                }

                AtmoIcon {
                  icon: Icon.wifiOff
                  pointSize: 48
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: I18n.tr("wifi.panel.disabled")
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: I18n.tr("wifi.panel.enable-message")
                  pointSize: root.theme.fontSizeS
                  color: root.theme.mOnSurfaceVariant
                  horizontalAlignment: Text.AlignHCenter
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                }

                Item {
                  Layout.fillHeight: true
                }
              }
            }

            // Scanning state (show when no networks and we haven't had any yet)
            NBox {
              id: scanningBox
              visible: panelViewMode === "wifi" && NetworkService.wifiEnabled && Object.keys(NetworkService.networks).length === 0 && NetworkService.scanningActive
              Layout.fillWidth: true
              Layout.preferredHeight: scanningColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: scanningColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginL

                Item {
                  Layout.fillHeight: true
                }

                NBusyIndicator {
                  running: visible && root.effectivelyVisible
                  color: root.theme.mPrimary
                  size: root.theme.baseWidgetSize
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: I18n.tr("wifi.panel.searching")
                  pointSize: root.theme.fontSizeM
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                Item {
                  Layout.fillHeight: true
                }
              }
            }

            // Empty state when no networks (only show after we've had networks before, meaning a real empty result)
            NBox {
              id: emptyBox
              visible: panelViewMode === "wifi" && NetworkService.wifiEnabled && Object.keys(NetworkService.networks).length === 0 && !NetworkService.scanningActive
              Layout.fillWidth: true
              Layout.preferredHeight: emptyColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: emptyColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginL

                Item {
                  Layout.fillHeight: true
                }

                AtmoIcon {
                  icon: Icon.wifiQuestion
                  pointSize: 48
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: I18n.tr("wifi.panel.no-networks")
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                Item {
                  Layout.fillHeight: true
                }
              }
            }

            // Networks list container (Wi‑Fi)
            ColumnLayout {
              id: networksList
              visible: panelViewMode === "wifi" && NetworkService.wifiEnabled && Object.keys(NetworkService.networks).length > 0
              width: parent.width
              spacing: root.theme.marginM

              WifiSubTab {
                theme: root.theme
                feedback: root.panelFeedback
              }
            }

            // Ethernet view
            NBox {
              id: ethernetSection
              visible: panelViewMode === "ethernet"
              Layout.fillWidth: true
              Layout.preferredHeight: ethernetColumn.implicitHeight + root.theme.margin2M

              ColumnLayout {
                id: ethernetColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                // Section label
                NLabel {
                  label: I18n.tr("wifi.panel.available-interfaces")
                  visible: (NetworkService.ethernetInterfaces && NetworkService.ethernetInterfaces.length > 0)
                }

                // Empty state when no Ethernet devices
                ColumnLayout {
                  id: emptyEthColumn

                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                  Layout.preferredHeight: emptyEthColumn.implicitHeight + root.theme.margin2M
                  visible: !(NetworkService.ethernetInterfaces && NetworkService.ethernetInterfaces.length > 0)
                  spacing: root.theme.marginL

                  Item {
                    Layout.fillHeight: true
                  }

                  AtmoIcon {
                    icon: Icon.ethernetOff
                    pointSize: 48
                    color: root.theme.mOnSurfaceVariant
                    Layout.alignment: Qt.AlignHCenter
                  }

                  NText {
                    text: I18n.tr("wifi.panel.no-ethernet-devices")
                    pointSize: root.theme.fontSizeL
                    color: root.theme.mOnSurfaceVariant
                    Layout.alignment: Qt.AlignHCenter
                  }

                  Item {
                    Layout.fillHeight: true
                  }
                }

                // Interfaces list
                ColumnLayout {
                  id: ethIfacesList
                  visible: NetworkService.ethernetInterfaces && NetworkService.ethernetInterfaces.length > 0
                  width: parent.width
                  spacing: root.theme.marginXS

                  Repeater {
                    model: NetworkService.ethernetInterfaces || []
                    delegate: NBox {
                      id: ethItem
                      required property var modelData

                      function getContentColors(defaultColors = [root.theme.mSurface, root.theme.mOnSurface]) {
                        if (modelData.connected) {
                          return [root.theme.mPrimary, root.theme.mOnPrimary];
                        }
                        return defaultColors;
                      }

                      Layout.fillWidth: true
                      Layout.leftMargin: root.theme.marginXS
                      Layout.rightMargin: root.theme.marginXS
                      implicitHeight: ethItemColumn.implicitHeight + root.theme.margin2M
                      radius: root.theme.radiusM
                      forceOpaque: true
                      color: ethItem.getContentColors()[0]

                      ColumnLayout {
                        id: ethItemColumn
                        width: parent.width - root.theme.margin2M
                        x: root.theme.marginM
                        y: root.theme.marginM
                        spacing: root.theme.marginS

                        // Main row matching Wi‑Fi card style
                        // Click handling for the whole header row is provided by a sibling MouseArea
                        // anchored to this row (defined right after this RowLayout).
                        RowLayout {
                          id: ethHeaderRow
                          Layout.fillWidth: true
                          spacing: root.theme.marginS

                          AtmoIcon {
                            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                            horizontalAlignment: Text.AlignLeft
                            icon: NetworkService.getIcon(true)
                            pointSize: root.theme.fontSizeXXL
                            color: ethItem.getContentColors()[1]
                          }

                          ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            NText {
                              text: modelData.connectionName || modelData.ifname
                              pointSize: root.theme.fontSizeM
                              font.weight: modelData.connected ? root.theme.fontWeightBold : root.theme.fontWeightMedium
                              color: ethItem.getContentColors()[1]
                              elide: Text.ElideRight
                              Layout.fillWidth: true
                            }

                            RowLayout {
                              spacing: root.theme.marginXS

                              NText {
                                text: {
                                  if (modelData.connected) {
                                    switch (NetworkService.networkConnectivity) {
                                    case "full":
                                      return I18n.tr("common.connected");
                                    case "limited":
                                    case "unknown":
                                      return I18n.tr("wifi.panel.internet-limited");
                                    case "portal":
                                      return I18n.tr("wifi.panel.action-required");
                                    default:
                                      return NetworkService.networkConnectivity;
                                    }
                                  }
                                  return I18n.tr("common.disconnected");
                                }
                                pointSize: root.theme.fontSizeXXS
                                color: Qt.alpha(ethItem.getContentColors()[1], root.theme.opacityHeavy)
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
                                  color: Qt.alpha(ethItem.getContentColors()[1], root.theme.opacityHeavy)
                                }

                                NText {
                                  visible: SystemStatService.rxSpeed > 0
                                  text: SystemStatService.formatSpeed(SystemStatService.rxSpeed)
                                  pointSize: root.theme.fontSizeXXS
                                  color: Qt.alpha(ethItem.getContentColors()[1], root.theme.opacityHeavy)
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
                                  color: Qt.alpha(ethItem.getContentColors()[1], root.theme.opacityHeavy)
                                }

                                NText {
                                  visible: SystemStatService.txSpeed > 0
                                  text: SystemStatService.formatSpeed(SystemStatService.txSpeed)
                                  pointSize: root.theme.fontSizeXXS
                                  color: Qt.alpha(ethItem.getContentColors()[1], root.theme.opacityHeavy)
                                  elide: Text.ElideNone
                                }
                              }
                            }
                          }

                          // Info button on the right
                          AtmoIconButton {
                            tooltipApi: root.panelFeedback
                            icon: Icon.info
                            tooltipText: I18n.tr("common.info")
                            baseSize: root.theme.baseWidgetSize * 0.75
                            colorBg: root.theme.mSurfaceVariant
                            colorFg: root.theme.mOnSurface
                            colorBorder: "transparent"
                            colorBorderHover: "transparent"
                            enabled: true
                            visible: NetworkService.ethernetConnected
                            onClicked: {
                              if (NetworkService.activeEthernetIf === modelData.ifname && ethernetInfoExpanded) {
                                ethernetInfoExpanded = false;
                                return;
                              }
                              if (NetworkService.activeEthernetIf !== modelData.ifname) {
                                NetworkService.activeEthernetIf = modelData.ifname;
                                NetworkService.activeEthernetDetailsTimestamp = 0;
                              }
                              ethernetInfoExpanded = true;
                              NetworkService.refreshActiveEthernetDetails();
                            }
                          }
                        }

                        // Click handling without anchors in a Layout-managed item
                        TapHandler {
                          target: ethHeaderRow
                          onTapped: {
                            if (NetworkService.activeEthernetIf === modelData.ifname && ethernetInfoExpanded) {
                              ethernetInfoExpanded = false;
                              return;
                            }
                            if (NetworkService.activeEthernetIf !== modelData.ifname) {
                              NetworkService.activeEthernetIf = modelData.ifname;
                              NetworkService.activeEthernetDetailsTimestamp = 0;
                            }
                            ethernetInfoExpanded = true;
                            NetworkService.refreshActiveEthernetDetails();
                          }
                        }

                        // Inline Ethernet details
                        Rectangle {
                          id: ethInfoInline
                          visible: ethernetInfoExpanded && NetworkService.activeEthernetIf === modelData.ifname
                          Layout.fillWidth: true
                          color: root.theme.mSurfaceVariant
                          radius: root.theme.radiusXS
                          border.width: root.theme.borderS
                          border.color: root.theme.boxBorderColor
                          implicitHeight: ethInfoGrid.implicitHeight + root.theme.margin2S
                          clip: true
                          Layout.topMargin: root.theme.marginXS

                          // Grid/List toggle
                          AtmoIconButton {
                            tooltipApi: root.panelFeedback
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: root.theme.marginS
                            icon: ethernetDetailsGrid ? "layout-list" : "layout-grid"
                            tooltipText: ethernetDetailsGrid ? I18n.tr("tooltips.list-view") : I18n.tr("tooltips.grid-view")
                            baseSize: root.theme.baseWidgetSize * 0.65
                            onClicked: {
                              ethernetDetailsGrid = !ethernetDetailsGrid;
                              Settings.data.network.wifiDetailsViewMode = ethernetDetailsGrid ? "grid" : "list";
                            }
                            z: 1
                          }

                          GridLayout {
                            id: ethInfoGrid
                            anchors.fill: parent
                            anchors.margins: root.theme.marginS
                            anchors.rightMargin: root.theme.baseWidgetSize
                            flow: ethernetDetailsGrid ? GridLayout.TopToBottom : GridLayout.LeftToRight
                            rows: ethernetDetailsGrid ? 3 : 6
                            columns: ethernetDetailsGrid ? 2 : 1
                            columnSpacing: root.theme.marginM
                            rowSpacing: root.theme.marginXS
                            onColumnsChanged: {
                              if (ethInfoGrid.forceLayout) {
                                Qt.callLater(function () {
                                  ethInfoGrid.forceLayout();
                                });
                              }
                            }

                            // --- Item 1: Interface ---
                            RowLayout {
                              Layout.fillWidth: true
                              Layout.preferredWidth: 1
                              spacing: root.theme.marginXS
                              AtmoIcon {
                                icon: Icon.ethernet
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("wifi.panel.interface"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                }
                              }
                              NText {
                                text: (NetworkService.activeEthernetDetails.ifname && NetworkService.activeEthernetDetails.ifname.length > 0) ? NetworkService.activeEthernetDetails.ifname : (NetworkService.activeEthernetIf || "-")
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true

                                // Click-to-copy Ethernet interface name
                                MouseArea {
                                  anchors.fill: parent
                                  // Guard against undefined by normalizing to empty strings
                                  enabled: ((NetworkService.activeEthernetDetails.ifname || "").length > 0) || ((NetworkService.activeEthernetIf || "").length > 0)
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    const value = (NetworkService.activeEthernetDetails.ifname && NetworkService.activeEthernetDetails.ifname.length > 0) ? NetworkService.activeEthernetDetails.ifname : (NetworkService.activeEthernetIf || "");
                                    if (value.length > 0) {
                                      Quickshell.execDetached(["wl-copy", value]);
                                      root.panelFeedback?.showToast(mainColumn, {
                                                                      kind: "notice",
                                                                      title: I18n.tr("common.ethernet"),
                                                                      description: I18n.tr("common.copied-to-clipboard"),
                                                                      icon: "ethernet"
                                                                    });
                                    }
                                  }
                                }
                              }
                            }

                            // --- Item 2: Hardware Address ---
                            RowLayout {
                              Layout.fillWidth: true
                              Layout.preferredWidth: 1
                              spacing: root.theme.marginXS
                              AtmoIcon {
                                icon: Icon.deviceAddress
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("bluetooth.panel.device-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                }
                              }
                              NText {
                                text: NetworkService.activeEthernetDetails.hwAddr || "-"
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true

                                MouseArea {
                                  anchors.fill: parent
                                  enabled: (NetworkService.activeEthernetDetails.hwAddr || "").length > 0
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    const value = NetworkService.activeEthernetDetails.hwAddr || "";
                                    if (value.length > 0) {
                                      Quickshell.execDetached(["wl-copy", value]);
                                      root.panelFeedback?.showToast(mainColumn, {
                                                                      kind: "notice",
                                                                      title: I18n.tr("common.ethernet"),
                                                                      description: I18n.tr("common.copied-to-clipboard"),
                                                                      icon: "ethernet"
                                                                    });
                                    }
                                  }
                                }
                              }
                            }

                            // --- Item 3: Link speed ---
                            RowLayout {
                              Layout.fillWidth: true
                              Layout.preferredWidth: 1
                              spacing: root.theme.marginXS
                              AtmoIcon {
                                icon: Icon.gauge
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("wifi.panel.link-speed"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                }
                              }
                              NText {
                                text: (NetworkService.activeEthernetDetails.speed && NetworkService.activeEthernetDetails.speed.length > 0) ? NetworkService.activeEthernetDetails.speed : "-"
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true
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
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.ipv4") : I18n.tr("wifi.panel.ipv6"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                                    root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.ipv4") : I18n.tr("wifi.panel.ipv6"));
                                  }
                                }
                              }
                              NText {
                                text: root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.ipv4 || "-") : ((NetworkService.activeEthernetDetails.ipv6 || []).join(", ") || "-")
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true

                                // Click-to-copy Ethernet IP address
                                MouseArea {
                                  anchors.fill: parent
                                  enabled: root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.ipv4 || "").length > 0 : (NetworkService.activeEthernetDetails.ipv6 || []).length > 0
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    const value = root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.ipv4 || "") : ((NetworkService.activeEthernetDetails.ipv6 || []).join(", ") || "");
                                    if (value.length > 0) {
                                      Quickshell.execDetached(["wl-copy", value]);
                                      root.panelFeedback?.showToast(mainColumn, {
                                                                      kind: "notice",
                                                                      title: I18n.tr("common.ethernet"),
                                                                      description: I18n.tr("common.copied-to-clipboard"),
                                                                      icon: "ethernet"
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
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv6") + ")")
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                                    root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("wifi.panel.dns") + " (" + I18n.tr("wifi.panel.ipv6") + ")");
                                  }
                                }
                              }
                              NText {
                                text: root.ipVersion === 4 ? ((NetworkService.activeEthernetDetails.dns4 || []).join(", ") || "-") : ((NetworkService.activeEthernetDetails.dns6 || []).join(", ") || "-")
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true

                                // Click-to-copy Ethernet DNS
                                MouseArea {
                                  anchors.fill: parent
                                  enabled: root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.dns4 || []).length > 0 : (NetworkService.activeEthernetDetails.dns6 || []).length > 0
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    const value = root.ipVersion === 4 ? ((NetworkService.activeEthernetDetails.dns4 || []).join(", ") || "") : ((NetworkService.activeEthernetDetails.dns6 || []).join(", ") || "");
                                    if (value.length > 0) {
                                      Quickshell.execDetached(["wl-copy", value]);
                                      root.panelFeedback?.showToast(mainColumn, {
                                                                      kind: "notice",
                                                                      title: I18n.tr("common.ethernet"),
                                                                      description: I18n.tr("common.copied-to-clipboard"),
                                                                      icon: "ethernet"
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
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  onEntered: root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv6") + ")")
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    root.ipVersion = root.ipVersion === 4 ? 6 : 4;
                                    root.panelFeedback?.showTooltip(parent, root.ipVersion === 4 ? I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv4") + ")" : I18n.tr("common.gateway") + " (" + I18n.tr("wifi.panel.ipv6") + ")");
                                  }
                                }
                              }
                              NText {
                                text: root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.gateway4 || "-") : ((NetworkService.activeEthernetDetails.gateway6 || []).join(", ") || "-")
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurface
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                wrapMode: ethernetDetailsGrid ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                                elide: ethernetDetailsGrid ? Text.ElideRight : Text.ElideNone
                                maximumLineCount: ethernetDetailsGrid ? 1 : 6
                                clip: true

                                // Click-to-copy Ethernet Gateway
                                MouseArea {
                                  anchors.fill: parent
                                  enabled: root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.gateway4 || "").length > 0 : (NetworkService.activeEthernetDetails.gateway6 || []).length > 0
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onEntered: root.panelFeedback?.showTooltip(parent, I18n.tr("tooltips.copy-address"))
                                  onExited: root.panelFeedback?.hideTooltip(parent)
                                  onClicked: {
                                    const value = root.ipVersion === 4 ? (NetworkService.activeEthernetDetails.gateway4 || "") : ((NetworkService.activeEthernetDetails.gateway6 || []).join(", ") || "");
                                    if (value.length > 0) {
                                      Quickshell.execDetached(["wl-copy", value]);
                                      root.panelFeedback?.showToast(mainColumn, {
                                                                      kind: "notice",
                                                                      title: I18n.tr("common.ethernet"),
                                                                      description: I18n.tr("common.copied-to-clipboard"),
                                                                      icon: "ethernet"
                                                                    });
                                    }
                                  }
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property ShellScreen screen
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true
  readonly property var main: pluginApi?.mainInstance ?? null
  readonly property var vpnList: main?.vpnList ?? []
  readonly property var activeList: vpnList.filter(v => v.connected || v.isLoading)
  readonly property var inactiveList: vpnList.filter(v => !v.connected && !v.isLoading)
  property real contentPreferredWidth: Math.round(500 * root.theme.uiScaleRatio)
  property real contentPreferredHeight: Math.min(500, mainColumn.implicitHeight + root.theme.marginL * 2)
  property bool actionBusy: false

  function requestConnection(uuid, connect) {
    const api = pluginApi;
    const context = api?.settingsContext;
    const notify = request => api?.showToast?.(root, request);
    const result = connect ? main?.connectTo(uuid, context, notify) : main?.disconnectFrom(uuid, context, notify);
    actionBusy = result === "busy";
  }

  Component.onCompleted: {
    if (main)
      main.refresh();
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: mainColumn
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      NText {
        Layout.fillWidth: true
        visible: root.actionBusy
        text: root.pluginApi?.tr("common.actionBusy") ?? ""
        wrapMode: Text.WordWrap
        color: root.theme.mOnSurfaceVariant
      }

      // HEADER
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(header.implicitHeight + root.theme.marginM * 2 + 1)

        ColumnLayout {
          id: header
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
            AtmoIcon {
              icon: "shield"
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mPrimary
            }

            NLabel {
              label: pluginApi?.tr("common.vpn")
            }

            NBox {
              Layout.fillWidth: true
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "refresh"
              tooltipText: pluginApi?.tr("common.refresh")
              baseSize: root.theme.baseWidgetSize * 0.8
              enabled: true
              onClicked: {
                if (main) {
                  main.refresh();
                }
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "close"
              tooltipText: pluginApi?.tr("common.close")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: pluginApi.closePanel(pluginApi.panelOpenScreen)
            }
          }
        }
      }

      NScrollView {
        id: scrollView
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        reserveScrollbarSpace: false

        ColumnLayout {
          anchors.fill: parent
          spacing: root.theme.marginM

          // CONNECTED
          NBox {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(networksListActive.implicitHeight + root.theme.marginXL)
            visible: activeList.length > 0

            ColumnLayout {
              id: networksListActive
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginM

              RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: root.theme.marginS
                spacing: root.theme.marginS

                NLabel {
                  label: pluginApi?.tr("common.connected")
                  Layout.fillWidth: true
                }
              }

              Repeater {
                model: activeList

                VpnListItem {
                  required property var modelData
                  theme: root.theme
                  name: modelData.name
                  type: modelData.type
                  isConnected: true
                  isLoading: modelData.isLoading
                  onButtonClicked: root.requestConnection(modelData.uuid, false)
                }
              }
            }
          }

          // DISCONNECTED
          NBox {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(networksListInactive.implicitHeight + root.theme.marginXL)
            visible: inactiveList.length > 0

            ColumnLayout {
              id: networksListInactive
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginM

              RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: root.theme.marginS
                spacing: root.theme.marginS

                NLabel {
                  label: pluginApi?.tr("common.disconnected")
                  Layout.fillWidth: true
                }
              }

              Repeater {
                model: inactiveList

                VpnListItem {
                  required property var modelData
                  theme: root.theme
                  name: modelData.name
                  type: modelData.type
                  isConnected: false
                  isLoading: modelData.isLoading
                  onButtonClicked: root.requestConnection(modelData.uuid, true)
                }
              }
            }
          }

          // EMPTY
          NBox {
            id: emptyBox
            visible: vpnList.length < 1
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(emptyColumn.implicitHeight + root.theme.marginM * 2 + 1)

            ColumnLayout {
              id: emptyColumn
              anchors.fill: parent
              anchors.margins: root.theme.marginM
              spacing: root.theme.marginL

              Item {
                Layout.fillHeight: true
              }

              AtmoIcon {
                icon: "search"
                pointSize: 48
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: pluginApi?.tr("panel.emptyTitle")
                pointSize: root.theme.fontSizeL
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: pluginApi?.tr("panel.emptyDescription")
                pointSize: root.theme.fontSizeS
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NButton {
                text: pluginApi?.tr("common.refresh")
                icon: "refresh"
                Layout.alignment: Qt.AlignHCenter
                onClicked: {
                  if (main) {
                    main.refresh();
                  }
                }
              }

              Item {
                Layout.fillHeight: true
              }
            }
          }
        }
      }
    }
  }
}

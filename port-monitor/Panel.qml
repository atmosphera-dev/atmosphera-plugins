pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 380 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 400 * root.theme.uiScaleRatio

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext)
  readonly property int portCount: mainInstance?.portCount ?? 0

  // Kill confirmation state
  property string pendingKillPid: ""
  property string pendingKillPort: ""
  property string pendingKillProto: ""
  property bool pendingKillIsSystem: false

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginXL
      }
      spacing: root.theme.marginL

      // Header
      NText {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: root.theme.marginM
        text: root.portCount === 0 ? pluginApi?.tr("panel.noPorts") : pluginApi?.trp("bar.ports", root.portCount)
        pointSize: root.theme.fontSizeL
        font.weight: Font.DemiBold
        color: root.portCount > 0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
      }

      // Confirmation bar
      NBox {
        id: confirmBar
        visible: root.pendingKillPort !== ""
        Layout.fillWidth: true
        Layout.preferredHeight: confirmRow.implicitHeight + root.theme.marginM * 2

        RowLayout {
          id: confirmRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          NText {
            Layout.fillWidth: true
            text: root.pendingKillIsSystem
              ? pluginApi?.tr("panel.confirmKillSystem", { port: root.pendingKillPort })
              : pluginApi?.tr("panel.confirmKill", { port: root.pendingKillPort })
            pointSize: root.theme.fontSizeS
            color: root.theme.mError
            wrapMode: Text.WordWrap
          }

          NButton {
            text: pluginApi?.tr("panel.confirm")
            onClicked: {
              if (root.pendingKillIsSystem) {
                root.mainInstance?.killPortElevated(root.pendingKillPort, root.pendingKillProto)
              } else {
                root.mainInstance?.killProcess(root.pendingKillPid)
              }
              root.pendingKillPort = ""
              root.pendingKillPid = ""
              root.pendingKillProto = ""
              root.pendingKillIsSystem = false
            }
          }

          NButton {
            text: pluginApi?.tr("panel.cancel")
            onClicked: {
              root.pendingKillPort = ""
              root.pendingKillPid = ""
              root.pendingKillProto = ""
              root.pendingKillIsSystem = false
            }
          }
        }
      }

      // Scrollable port list
      NScrollView {
        id: portScrollView
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth

        ColumnLayout {
          id: portColumn
          width: portScrollView.availableWidth
          spacing: root.theme.marginS

          Repeater {
            model: root.mainInstance?.sortedPorts ?? []

            delegate: NBox {
              required property var modelData
              Layout.fillWidth: true
              Layout.preferredHeight: portRow.implicitHeight + root.theme.marginM * 2

              readonly property bool hasProcess: (modelData.pid ?? "") !== ""

              RowLayout {
                id: portRow
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                // Port number
                NText {
                  text: pluginApi?.tr("panel.portNumber", { port: modelData.port })
                  pointSize: root.theme.fontSizeM
                  font.weight: Font.Bold
                  font.family: Settings.data.ui.fontFixed
                  color: modelData.proto === "TCP" ? root.theme.mPrimary : root.theme.mTertiary
                  Layout.preferredWidth: 60 * root.theme.uiScaleRatio
                }

                // Protocol badge
                NText {
                  text: modelData.proto
                  pointSize: root.theme.fontSizeXS
                  color: root.theme.mOnSurfaceVariant
                  Layout.preferredWidth: 30 * root.theme.uiScaleRatio
                }

                // Address + process info
                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NText {
                    text: modelData.address
                    pointSize: root.theme.fontSizeS
                    font.family: Settings.data.ui.fontFixed
                    color: root.theme.mOnSurface
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }

                  NText {
                    text: modelData.processName ? pluginApi?.tr("panel.processInfo", { name: modelData.processName, pid: modelData.pid }) : pluginApi?.tr("panel.unknownProcess")
                    pointSize: root.theme.fontSizeS
                    color: modelData.processName ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }
                }

                // Kill button with confirmation
                AtmoIcon {
                  icon: hasProcess ? "x" : "shield-x"
                  pointSize: root.theme.fontSizeM
                  color: killArea.containsMouse ? root.theme.mError : root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignVCenter

                  MouseArea {
                    id: killArea
                    anchors.fill: parent
                    anchors.margins: -root.theme.marginS
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.pendingKillPort = modelData.port.toString()
                      root.pendingKillProto = modelData.proto
                      root.pendingKillPid = modelData.pid ?? ""
                      root.pendingKillIsSystem = !hasProcess
                    }
                  }
                }
              }
            }
          }

          // Spacer when empty
          Item {
            visible: root.portCount === 0
          }
        }
      }

      // Footer
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.refresh")
          onClicked: root.mainInstance?.refresh()
        }

        AtmoIconButton {
          icon: "settings"
          onClicked: pluginApi?.openSettings(root, {closeSource: true})
        }
      }
    }
  }
}

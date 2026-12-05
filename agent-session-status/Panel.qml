pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true
  readonly property var mainInstance: pluginApi?.mainInstance
  readonly property var settingsConsumer: mainInstance?.settingsConsumerFor(pluginApi.settingsContext)

  property real contentPreferredWidth: 420 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 520 * root.theme.uiScaleRatio

  anchors.fill: parent

  function statusIcon(status) {
    if (status === "running") return "loader"
    if (status === "blocked") return "alert-triangle"
    return "circle-check"
  }

  function statusColor(status) {
    if (status === "running") return root.theme.mPrimary
    if (status === "blocked") return root.theme.mError
    return root.theme.mSecondary
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginL
      }
      spacing: root.theme.marginM

      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + root.theme.marginM * 2

        RowLayout {
          id: headerRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          AtmoIcon {
            icon: "bot"
            color: root.theme.mPrimary
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginXXS

            NText {
              text: pluginApi?.tr("panel.title")
              pointSize: root.theme.fontSizeM
              font.weight: Font.DemiBold
              color: root.theme.mOnSurface
            }

            NText {
              Layout.fillWidth: true
              text: pluginApi?.tr("panel.subtitle", {
                count: root.mainInstance?.runningCount ?? 0,
                url: root.mainInstance?.serverUrl ?? ""
              })
              pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
              elide: Text.ElideRight
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "reload"
            tooltipText: pluginApi?.tr("panel.restart")
            onClicked: root.mainInstance?.restartService(pluginApi.settingsContext)
          }
        }
      }

      NBox {
        visible: !!(root.mainInstance?.serviceError)
        Layout.fillWidth: true
        Layout.preferredHeight: visible ? errorText.implicitHeight + root.theme.marginM * 2 : 0

        NText {
          id: errorText
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          text: root.mainInstance?.serviceError ?? ""
          pointSize: root.theme.fontSizeS
          color: root.theme.mError
          wrapMode: Text.WordWrap
        }
      }

      NScrollView {
        id: sessionScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth

        ColumnLayout {
          width: sessionScroll.availableWidth
          spacing: root.theme.marginM

          Repeater {
            model: root.mainInstance?.agents ?? []

            delegate: NBox {
              required property var modelData
              Layout.fillWidth: true
              Layout.preferredHeight: agentColumn.implicitHeight + root.theme.marginM * 2

              ColumnLayout {
                id: agentColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginS

                RowLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginS

                  AtmoIcon {
                    icon: "terminal"
                    color: root.theme.mPrimary
                  }

                  NText {
                    Layout.fillWidth: true
                    text: modelData.agent
                    pointSize: root.theme.fontSizeM
                    font.weight: Font.DemiBold
                    color: root.theme.mOnSurface
                    elide: Text.ElideRight
                  }

                  NText {
                    text: pluginApi?.tr("panel.agentRunning", { count: modelData.runningCount ?? 0 })
                    pointSize: root.theme.fontSizeXS
                    color: root.theme.mOnSurfaceVariant
                  }
                }

                Repeater {
                  model: modelData.sessions ?? []

                  delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: root.theme.marginS

                    AtmoIcon {
                      icon: root.statusIcon(modelData.status)
                      color: root.statusColor(modelData.status)
                    }

                    ColumnLayout {
                      Layout.fillWidth: true
                      spacing: root.theme.marginXXS

                      NText {
                        Layout.fillWidth: true
                        text: modelData.title
                        pointSize: root.theme.fontSizeS
                        color: root.theme.mOnSurface
                        elide: Text.ElideRight
                      }

                      NText {
                        Layout.fillWidth: true
                        text: pluginApi?.tr("panel.sessionMeta", {
                          id: modelData.id,
                          status: pluginApi?.tr("status." + modelData.status)
                        })
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        elide: Text.ElideMiddle
                      }
                    }
                  }
                }
              }
            }
          }

          Item {
            visible: (root.mainInstance?.agents ?? []).length === 0
            width: sessionScroll.availableWidth
            Layout.fillWidth: true
            Layout.preferredHeight: emptyColumn.implicitHeight + root.theme.marginXL * 2

            ColumnLayout {
              id: emptyColumn
              width: parent.width
              anchors.verticalCenter: parent.verticalCenter
              spacing: root.theme.marginS

              AtmoIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: "bot-off"
                color: root.theme.mOnSurfaceVariant
                pointSize: root.theme.fontSizeXXL
              }

              NText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                text: pluginApi?.tr("panel.empty")
                pointSize: root.theme.fontSizeM
                color: root.theme.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
              }
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.refresh")
          icon: "refresh"
          onClicked: root.mainInstance?.refreshAndPrune(pluginApi.settingsContext)
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "settings"
          tooltipText: pluginApi?.tr("menu.settings")
          onClicked: {
            root.pluginApi?.openSettings(root)
          }
        }
      }
    }
  }
}

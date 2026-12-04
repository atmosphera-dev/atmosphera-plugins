pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 440 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 500 * root.theme.uiScaleRatio
  readonly property bool allowAttach: true
  anchors.fill: parent
  
  // Shorthand for accessing Main singleton
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var main: settingsConsumer

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: mainColumn
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Header
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: header.implicitHeight + root.theme.marginXL

        ColumnLayout {
          id: header
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          RowLayout {
            Text {
              text: "📰"
              font.family: "Noto Color Emoji, sans-serif"
              font.pointSize: root.theme.fontSizeXXL
              color: root.theme.mPrimary
            }

            NText {
              text: "News Headlines"
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "refresh"
              tooltipText: "Refresh news"
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: {
                if (main) {
                  main.requestRefresh();
                }
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "x"
              tooltipText: "Close"
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: {
                if (pluginApi)
                  pluginApi.withCurrentScreen(s => pluginApi.closePanel(s));
              }
            }
          }
        }
      }

      // Content area
      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: root.theme.marginM

        // Error message
        Rectangle {
          visible: main && main.errorMessage && main.errorMessage.length > 0
          Layout.fillWidth: true
          Layout.preferredHeight: errorRow.implicitHeight + (root.theme.marginXL)
          color: Qt.alpha(root.theme.mError, 0.1)
          radius: root.theme.radiusS
          border.width: root.theme.borderS
          border.color: root.theme.mError

          RowLayout {
            id: errorRow
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginS

            Text {
              text: "⚠️"
              font.pointSize: root.theme.fontSizeL
              color: root.theme.mError
            }

            NText {
              text: main ? main.errorMessage : ""
              color: root.theme.mError
              pointSize: root.theme.fontSizeS
              wrapMode: Text.Wrap
              Layout.fillWidth: true
            }
          }
        }

        // Scrollable news list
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

            // Loading state
            NBox {
              visible: main && main.isLoading
              Layout.fillWidth: true
              Layout.preferredHeight: loadingColumn.implicitHeight + root.theme.marginXL

              ColumnLayout {
                id: loadingColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginL

                Item {
                  Layout.fillHeight: true
                }

                NBusyIndicator {
                  running: true
                  color: root.theme.mPrimary
                  size: root.theme.baseWidgetSize
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: "Loading news..."
                  pointSize: root.theme.fontSizeM
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                Item {
                  Layout.fillHeight: true
                }
              }
            }

            // Empty state
            NBox {
              visible: main && !main.isLoading && (!main.newsData || main.newsData.length === 0) && (!main.errorMessage || main.errorMessage.length === 0)
              Layout.fillWidth: true
              Layout.preferredHeight: emptyColumn.implicitHeight + root.theme.marginXL

              ColumnLayout {
                id: emptyColumn
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginL

                Item {
                  Layout.fillHeight: true
                }

                Text {
                  text: "📰"
                  font.pointSize: 48
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                NText {
                  text: "No news available"
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignHCenter
                }

                Item {
                  Layout.fillHeight: true
                }
              }
            }

            // News list
            ColumnLayout {
              visible: main && !main.isLoading && main.newsData && main.newsData.length > 0
              width: parent.width
              spacing: root.theme.marginS

              NText {
                text: main && main.newsData ? "Headlines (" + main.newsData.length + ")" : "Headlines"
                pointSize: root.theme.fontSizeS
                color: root.theme.mSecondary
                font.weight: root.theme.fontWeightBold
                Layout.leftMargin: root.theme.marginS
              }

              Repeater {
                model: main && main.newsData ? main.newsData : []

                NBox {
                  required property int index
                  required property var modelData
                  id: newsItem

                  Layout.fillWidth: true
                  Layout.leftMargin: root.theme.marginXS
                  Layout.rightMargin: root.theme.marginXS
                  implicitHeight: newsColumn.implicitHeight + (root.theme.marginL)

                  ColumnLayout {
                    id: newsColumn
                    width: parent.width - (root.theme.marginL)
                    x: root.theme.marginM
                    y: root.theme.marginM
                    spacing: root.theme.marginXS

                    RowLayout {
                      Layout.fillWidth: true
                      spacing: root.theme.marginS

                      // News number badge
                      Rectangle {
                        color: root.theme.mPrimary
                        radius: height * 0.5
                        width: Math.max(numberText.implicitWidth + (root.theme.marginS * 2), root.theme.baseWidgetSize * 0.6)
                        height: numberText.implicitHeight + (root.theme.marginXS * 2)

                        NText {
                          id: numberText
                          anchors.centerIn: parent
                          text: (index + 1).toString()
                          pointSize: root.theme.fontSizeXS
                          font.weight: root.theme.fontWeightBold
                          color: root.theme.mOnPrimary
                        }
                      }

                      ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginXXS

                        NText {
                          text: modelData.title || "No headline"
                          pointSize: root.theme.fontSizeM
                          font.weight: root.theme.fontWeightMedium
                          color: root.theme.mOnSurface
                          wrapMode: Text.Wrap
                          Layout.fillWidth: true
                        }

                        NText {
                          visible: modelData.description && modelData.description.length > 0
                          text: modelData.description || ""
                          pointSize: root.theme.fontSizeXS
                          color: root.theme.mOnSurfaceVariant
                          wrapMode: Text.Wrap
                          Layout.fillWidth: true
                          maximumLineCount: 2
                          elide: Text.ElideRight
                        }

                        NText {
                          visible: modelData.source && modelData.source.name
                          text: (modelData.source?.name || "") + (modelData.publishedAt ? " • " + formatRelativeTime(modelData.publishedAt) : "")
                          pointSize: root.theme.fontSizeXXS
                          color: root.theme.mSecondary
                          Layout.fillWidth: true
                        }
                      }
                    }

                    // Open link button
                    NButton {
                      visible: modelData.url && modelData.url.length > 0
                      text: "Open Article"
                      onClicked: {
                        Qt.openUrlExternally(modelData.url)
                      }
                    }
                  }

                  // Hover effect
                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    propagateComposedEvents: true
                    onEntered: parent.color = Qt.lighter(root.theme.mSurface, 1.05)
                    onExited: parent.color = root.theme.mSurface
                    onClicked: mouse.accepted = false
                    onPressed: mouse.accepted = false
                    onReleased: mouse.accepted = false
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  function formatRelativeTime(isoString) {
    if (!isoString) return ""
    
    try {
      var date = new Date(isoString)
      var now = new Date()
      var diffMs = now - date
      var diffMins = Math.floor(diffMs / 60000)
      var diffHours = Math.floor(diffMs / 3600000)
      var diffDays = Math.floor(diffMs / 86400000)
      
      if (diffMins < 1) return pluginApi?.tr("widget.timeNow", "now") || "now"
      if (diffMins < 60) return (pluginApi?.tr("widget.timeMinutes", "%1min ago") || "%1min ago").replace("%1", diffMins)
      if (diffHours < 24) return (pluginApi?.tr("widget.timeHours", "%1h ago") || "%1h ago").replace("%1", diffHours)
      if (diffDays < 7) return (pluginApi?.tr("widget.timeDays", "%1d ago") || "%1d ago").replace("%1", diffDays)
      
      return date.toLocaleDateString()
    } catch (e) {
      return ""
    }
  }
}

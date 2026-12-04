pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  
  property var pluginApi: null

  // Standard panel properties
  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 320 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 450 * root.theme.uiScaleRatio
  
  readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var mainInstance: settingsConsumer
  readonly property bool allowAttach: true

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginM
      spacing: root.theme.marginM

      // Header Box
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + root.theme.marginM * 2
        
        RowLayout {
           id: headerRow
           anchors.fill: parent
           anchors.margins: root.theme.marginM
           spacing: root.theme.marginS

           AtmoIcon {
             icon: "shield-check"
             color: root.theme.mPrimary
             pointSize: root.theme.fontSizeL
           }

           NText {
             Layout.fillWidth: true
             text: pluginApi?.tr("history.title")
             font.weight: root.theme.fontWeightBold
             pointSize: root.theme.fontSizeL
             color: root.theme.mOnSurface
           }
           
           AtmoIconButton {
               icon: "trash"
               baseSize: root.theme.baseWidgetSize * 0.8
               onClicked: {
                   if (mainInstance) mainInstance.clearHistory();
               }
           }
        }
      }

      
      Item {
          Layout.fillWidth: true
          Layout.fillHeight: true
          
          NScrollView {
            id: scrollView
            anchors.fill: parent
            horizontalPolicy: ScrollBar.AlwaysOff
            verticalPolicy: ScrollBar.AsNeeded
            
            ColumnLayout {
                width: scrollView.availableWidth
                spacing: root.theme.marginS
                
                Repeater {
                    model: mainInstance ? mainInstance.accessHistory : []
                    
                    delegate: Rectangle {
                      required property var modelData
                      Layout.fillWidth: true
                      implicitHeight: 56 * root.theme.uiScaleRatio
                      radius: root.theme.radiusM
                      color: root.theme.mSurfaceVariant
                      
                      RowLayout {
                        anchors.fill: parent
                        anchors.margins: root.theme.marginM
                        spacing: root.theme.marginM
                        
                        Rectangle {
                            width: 32 * root.theme.uiScaleRatio
                            height: 32 * root.theme.uiScaleRatio
                            radius: width/2
                            color: Qt.alpha(iconColor, 0.1)
                            
                            readonly property color iconColor: root.theme.resolveColorKey(modelData.colorKey || "primary")
                            
                            AtmoIcon {
                               anchors.centerIn: parent
                               icon: modelData.icon
                               color: parent.iconColor
                               pointSize: root.theme.fontSizeM
                            }
                        }
                        
                        ColumnLayout {
                          Layout.fillWidth: true
                          spacing: 0
                          
                          NText {
                            Layout.fillWidth: true
                            text: modelData.appName
                            elide: Text.ElideRight
                            font.weight: root.theme.fontWeightBold
                            pointSize: root.theme.fontSizeM
                          }
                          
                          RowLayout {
                              Layout.fillWidth: true
                              spacing: root.theme.marginS
                              
                              NText {
                                text: modelData.time
                                color: Qt.alpha(root.theme.mOnSurface, 0.7)
                                pointSize: root.theme.fontSizeS
                              }
                              
                              NText {
                                text: "•"
                                color: Qt.alpha(root.theme.mOnSurface, 0.3)
                                pointSize: root.theme.fontSizeS
                              }
                              
                              NText {
                                text: {
                                    const action = modelData.action || "started";
                                    return pluginApi?.tr("history.action." + action) || action;
                                }
                                color: (modelData.action || "started") === "stopped" ? root.theme.resolveColorKey("error") : root.theme.resolveColorKey("primary")
                                font.weight: root.theme.fontWeightBold
                                pointSize: root.theme.fontSizeS
                              }
                          }
                        }
                      }
                    }
                }
                
                // Empty state
                NText {
                    Layout.alignment: Qt.AlignHCenter
                    visible: (!mainInstance || mainInstance.accessHistory.length === 0)
                    text: pluginApi?.tr("history.empty")
                    color: Qt.alpha(root.theme.mOnSurface, 0.5)
                    pointSize: root.theme.fontSizeM
                    Layout.topMargin: root.theme.marginL
                }
                
                Item { Layout.fillHeight: true } // spacer
            }
          }
      }
    }
  }
}

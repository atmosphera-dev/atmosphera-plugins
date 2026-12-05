import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import qs.Services.UI

NBox {
    property var theme
    id: root

    property string name: ""
    property string type: ""
    property bool isConnected: false
    property bool isLoading: false

    signal buttonClicked

    Layout.fillWidth: true
    Layout.leftMargin: root.theme.marginXS
    Layout.rightMargin: root.theme.marginXS
    implicitHeight: Math.round(netColumn.implicitHeight + (root.theme.marginXL))

    color: root.isConnected ? Qt.alpha(root.theme.mPrimary, 0.15) : root.theme.mSurface

    ColumnLayout {
        id: netColumn
        width: parent.width - (root.theme.marginXL)
        x: root.theme.marginM
        y: root.theme.marginM
        spacing: root.theme.marginS

        // Main row
        RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            AtmoIcon {
                icon: "router"
                pointSize: root.theme.fontSizeXXL
                color: root.isConnected ? root.theme.mPrimary : root.theme.mOnSurface
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                NText {
                    text: root.name
                    pointSize: root.theme.fontSizeM
                    font.weight: root.theme.fontWeightMedium
                    color: root.theme.mOnSurface
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                RowLayout {
                    spacing: root.theme.marginXS

                    NText {
                        text: root.type
                        pointSize: root.theme.fontSizeXXS
                        color: root.theme.mOnSurfaceVariant
                    }

                    Item {
                        Layout.preferredWidth: root.theme.marginXXS
                    }

                    
                    Rectangle {
                        visible: root.isConnected
                        color: root.theme.mPrimary
                        radius: height * 0.5
                        width: Math.round(connectedText.implicitWidth + (root.theme.marginS * 2))
                        height: Math.round(connectedText.implicitHeight + (root.theme.marginXS))

                        NText {
                            id: connectedText
                            anchors.centerIn: parent
                            text: pluginApi?.tr("common.connected")
                            pointSize: root.theme.fontSizeXXS
                            color: root.theme.mOnPrimary
                        }
                    }
                }
            }

            // Action area
            RowLayout {
                spacing: root.theme.marginS

                NBusyIndicator {
                    visible: root.isLoading
                    running: visible
                    color: root.theme.mPrimary
                    size: root.theme.baseWidgetSize * 0.5
                }

                NButton {
                    visible: root.isConnected
                    text: pluginApi?.tr("common.disconnect")
                    outlined: !hovered
                    fontSize: root.theme.fontSizeS
                    backgroundColor: root.theme.mError
                    enabled: !root.isLoading
                    onClicked: {
                        root.buttonClicked()
                    }
                }

                NButton {
                    visible: !root.isConnected
                    text: pluginApi?.tr("common.connect")
                    outlined: !hovered
                    fontSize: root.theme.fontSizeS
                    enabled: !root.isLoading
                    onClicked: {
                        root.buttonClicked()
                    }
                }
            }
        }
    }
}
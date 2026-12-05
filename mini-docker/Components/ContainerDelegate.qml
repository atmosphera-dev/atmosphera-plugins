import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Widgets
import "../dockerUtils.js" as DockerUtils

Rectangle {
    property var theme
    id: containerDelegate
    required property var model
    property var containerData: model
    property bool expanded: false

    width: ListView.view.width - (ListView.view.ScrollBar.vertical ? 10 : 0)
    // Implicit height of layout + margins
    height: contentLayout.implicitHeight + (2 * containerDelegate.theme.marginM)
    
    color: containerDelegate.theme.mSurfaceVariant
    radius: containerDelegate.theme.radiusM

    signal requestStart(string id)
    signal requestStop(string id)
    signal requestRestart(string id)
    signal requestRemove(string id)

    ColumnLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.margins: containerDelegate.theme.marginM
        spacing: 0

        // Header Section
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: headerRow.implicitHeight

            MouseArea {
                anchors.fill: parent
                onClicked: containerDelegate.expanded = !containerDelegate.expanded
                cursorShape: Qt.PointingHandCursor
                z: 0 
            }

            RowLayout {
                id: headerRow
                anchors.fill: parent
                spacing: containerDelegate.theme.marginM

                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: DockerUtils.getStatusColor(model.state)
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        textFormat: Text.PlainText
                        text: "" + model.name
                        font.bold: true
                        color: containerDelegate.theme.mOnSurface
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: "" + model.image + " (" + model.status + ")"
                        color: containerDelegate.theme.mOnSurfaceVariant
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Row {
                    spacing: 5

                    NButton {
                        icon: model.state === "running" ? "player-stop" : "player-play"
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        onClicked: model.state === "running" ? requestStop(model.id) : requestStart(model.id)
                    }

                    NButton {
                        icon: "refresh"
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        visible: model.state === "running"
                        onClicked: requestRestart(model.id)
                    }

                    NButton {
                        icon: "trash"
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        visible: model.state !== "running"
                        onClicked: requestRemove(model.id)
                    }
                }
            }
        }

        // Details Section
        Item {
            id: detailsWrapper
            Layout.fillWidth: true
            Layout.preferredHeight: containerDelegate.expanded ? detailsLayout.implicitHeight : 0
            clip: true

            Behavior on Layout.preferredHeight {
                NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
            }

            ColumnLayout {
                id: detailsLayout
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                
                spacing: 5
                
                // Add top margin inside the layout so it animates nicely
                Item { height: 5; width: 1 }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: containerDelegate.theme.mOutline
                    opacity: 0.2
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 2
                    columnSpacing: 10

                    Text {
                        text: "Container ID:"
                        color: containerDelegate.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.id
                        color: containerDelegate.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: "Monospace"
                    }

                    Text {
                        text: "Image:"
                        color: containerDelegate.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.image
                        color: containerDelegate.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "Command:"
                        color: containerDelegate.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.command || "N/A"
                        color: containerDelegate.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: "Monospace"
                    }

                    Text {
                        text: "State:"
                        color: containerDelegate.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.state
                        color: containerDelegate.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}

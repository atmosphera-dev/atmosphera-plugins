import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Widgets

Rectangle {
    id: themeRoot
    required property var model
    property var theme
    property bool expanded: false

    width: ListView.view.width - (ListView.view.ScrollBar.vertical ? 10 : 0)
    height: contentLayout.implicitHeight + (2 * themeRoot.theme.marginM)
    color: themeRoot.theme.mSurfaceVariant
    radius: themeRoot.theme.radiusM

    signal requestRun(string repo, string tag)
    signal requestRemove(string id)

    ColumnLayout {
        id: contentLayout
        anchors.fill: parent
        anchors.margins: themeRoot.theme.marginM
        spacing: 0

        // Header Section
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: headerRow.implicitHeight

            MouseArea {
                anchors.fill: parent
                onClicked: expanded = !expanded
                cursorShape: Qt.PointingHandCursor
                z: 0
            }

            RowLayout {
                id: headerRow
                anchors.fill: parent
                spacing: themeRoot.theme.marginM

                AtmoIcon {
                    icon: "photo"
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    z: 1
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    z: 1

                    Text {
                        textFormat: Text.PlainText
                        text: "" + model.repository + ":" + model.tag
                        font.bold: true
                        color: themeRoot.theme.mOnSurface
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: "" + model.size + " • " + model.created
                        color: themeRoot.theme.mOnSurfaceVariant
                        font.pixelSize: 11
                        Layout.fillWidth: true
                    }
                }

                Row {
                    spacing: 5
                    z: 1

                    NButton {
                        text: "Run"
                        icon: "player-play"
                        Layout.preferredHeight: 32
                        onClicked: requestRun(model.repository, model.tag)
                    }

                    NButton {
                        icon: "trash"
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        visible: !model.isRunning
                        onClicked: requestRemove(model.id)
                    }
                }
            }
        }

        // Details Section
        Item {
            id: detailsWrapper
            Layout.fillWidth: true
            Layout.preferredHeight: expanded ? detailsLayout.implicitHeight : 0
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
                    color: themeRoot.theme.mOutline
                    opacity: 0.2
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 2
                    columnSpacing: 10

                    Text {
                        text: "Image ID:"
                        color: themeRoot.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.id
                        color: themeRoot.theme.mOnSurface
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.family: "Monospace"
                    }

                    Text {
                        text: "Size:"
                        color: themeRoot.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.size
                        color: themeRoot.theme.mOnSurface
                        Layout.fillWidth: true
                    }

                    Text {
                        text: "Created:"
                        color: themeRoot.theme.mOnSurfaceVariant
                        font.bold: true
                    }
                    Text {
                        textFormat: Text.PlainText
                        text: model.created
                        color: themeRoot.theme.mOnSurface
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}

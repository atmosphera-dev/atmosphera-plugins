import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 320 * root.theme.uiScaleRatio
    property real contentPreferredHeight: panelContent.implicitHeight + root.theme.marginL * 2
    readonly property bool allowAttach: true
    anchors.fill: parent

    BatteryPreservationService {
        id: service
        pluginApi: root.pluginApi
    }

    property string batteryModelName: ""

    FileView {
        id: modelNameView
        path: "/sys/class/power_supply/BAT0/model_name"
        printErrors: false

        onLoaded: {
            root.batteryModelName = text().trim()
        }
    }

    function writePreservation(value) {
        if (!service.isWritable)
            return
        service.setPreservation(value)
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            id: panelContent
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                NText {
                    text: "Battery Preservation"
                    pointSize: root.theme.fontSizeL
                    font.weight: Font.DemiBold
                    color: root.theme.mOnSurface
                }

                NText {
                    visible: !service.isAvailable
                             || root.batteryModelName !== ""
                    text: !service.isAvailable ? "Not available on this system" : root.batteryModelName
                    pointSize: root.theme.fontSizeM
                    color: root.theme.mOnSurfaceVariant
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: root.theme.mOutline
                opacity: 0.3
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS
                visible: service.isAvailable

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.theme.marginS

                    NText {
                        text: "Full Capacity"
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                    }

                    NToggle {
                        id: preservationToggle
                        Layout.fillWidth: true
                        enabled: service.isWritable
                        checked: service.currentPreservation !== 0
                        onToggled: root.writePreservation(checked ? 1 : 0)
                    }

                    NText {
                        text: "Battery Preservation"
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                    }
                }
            }
        }
    }
}

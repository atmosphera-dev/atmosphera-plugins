import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 320 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 460 * root.theme.uiScaleRatio
    readonly property bool allowAttach: true
    anchors.fill: parent

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property var devices: mainInstance?.devices ?? []
    readonly property int mountedCount: mainInstance?.mountedCount ?? 0

    Component.onCompleted: {
        mainInstance?.refreshDevices()
    }

    function copyToClipboard(text) {
        Quickshell.execDetached(["sh", "-c", "echo -n " + JSON.stringify(text) + " | wl-copy"])
        root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("notifications.path-copied"), description: text })
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors {
                fill: parent
                margins: root.theme.marginM
            }
            spacing: root.theme.marginL

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusL

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM

                    // Header
                    RowLayout {
                        spacing: root.theme.marginM

                        AtmoIcon {
                            icon: "usb"
                            pointSize: root.theme.fontSizeXL
                        }

                        NText {
                            text: pluginApi?.tr("panel.title")
                            font.pointSize: root.theme.fontSizeL
                            font.weight: Font.Medium
                            color: root.theme.mOnSurface
                            Layout.fillWidth: true
                        }

                        Item { Layout.fillWidth: true }

                        AtmoIconButton {
                            tooltipApi: root.pluginApi
                            icon: "refresh"
                            baseSize: root.theme.baseWidgetSize * 0.8
                            tooltipText: pluginApi?.tr("panel.refresh")
                            onClicked: mainInstance?.refreshDevices()

                            RotationAnimation on rotation {
                                running: mainInstance?.loading ?? false
                                from: 0; to: 360
                                duration: 1000
                                loops: Animation.Infinite
                            }
                        }
                    }

                    // Device list
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: root.theme.marginS

                        // Empty state
                        Item {
                            visible: devices.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: root.theme.marginS

                                AtmoIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    icon: "usb"
                                    pointSize: root.theme.fontSizeXXL
                                    color: root.theme.mOnSurfaceVariant
                                    opacity: 0.4
                                }

                                NText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: pluginApi?.tr("panel.empty")
                                    pointSize: root.theme.fontSizeM
                                    color: root.theme.mOnSurfaceVariant
                                }

                                NText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: pluginApi?.tr("panel.empty-hint")
                                    pointSize: root.theme.fontSizeS
                                    color: root.theme.mOnSurfaceVariant
                                    opacity: 0.7
                                }
                            }
                        }

                        // Device cards
                        ListView {
                            visible: devices.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: devices
                            spacing: root.theme.marginS
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: DeviceCard {
                                width: ListView.view.width
                                device: modelData
                                pluginApi: root.pluginApi
                                mainInstance: root.mainInstance

                                onMountRequested: (path, label) => mainInstance?.mountDevice(path, label, root.pluginApi?.settingsContext)
                                onUnmountRequested: (path, label) => mainInstance?.unmountDevice(path, label, root.pluginApi?.settingsContext)
                                onEjectRequested: (path, parentPath, label) => mainInstance?.ejectDevice(path, parentPath, label, root.pluginApi?.settingsContext)
                                onOpenRequested: mountpoint => mainInstance?.openInFileBrowser(mountpoint, root.pluginApi?.settingsContext)
                                onCopyPathRequested: mountpoint => root.copyToClipboard(mountpoint)
                            }
                        }
                    }

                    // Footer
                    ColumnLayout {
                        visible: devices.length > 0
                        Layout.fillWidth: true
                        spacing: root.theme.marginXS

                        Rectangle {
                            height: Math.max(1, root.theme.marginXXS)
                            color: root.theme.mOutline
                            opacity: 0.3
                            Layout.fillWidth: true
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.marginS

                            NButton {
                                Layout.fillWidth: true
                                text: pluginApi?.tr("panel.unmount-all")
                                icon: "plug-connected-x"
                                enabled: mountedCount > 0
                                onClicked: mainInstance?.unmountAll(root.pluginApi?.settingsContext)
                            }

                            NButton {
                                Layout.fillWidth: true
                                text: pluginApi?.tr("panel.eject-all")
                                icon: "player-eject"
                                enabled: devices.length > 0
                                onClicked: mainInstance?.ejectAll(root.pluginApi?.settingsContext)
                            }
                        }
                    }
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Rectangle {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // ===== PROPERTIES =====
    property var device: null
    property var pluginApi: null
    property var mainInstance: null

    // Signals
    signal mountRequested(string devicePath, string deviceLabel)
    signal unmountRequested(string devicePath, string deviceLabel)
    signal ejectRequested(string devicePath, string parentPath, string deviceLabel)
    signal openRequested(string mountpoint)
    signal copyPathRequested(string mountpoint)

    // ===== COMPUTED =====
    readonly property string displayLabel: {
        if (!device) return ""
        if (device.label && device.label !== device.name) return device.label
        if (device.model) return device.model
        return device.name
    }

    readonly property string displaySubtitle: {
        if (!device) return ""
        const parts = []
        if (device.size) parts.push(device.size)
        if (device.fstype) parts.push(device.fstype.toUpperCase())
        if (device.vendor && device.vendor !== device.model) parts.push(device.vendor)
        return parts.join(" · ")
    }

    // ===== APPEARANCE =====
    color: root.theme.mSurface
    radius: root.theme.radiusM
    implicitHeight: cardLayout.implicitHeight + root.theme.marginM * 2

    ColumnLayout {
        id: cardLayout
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: root.theme.marginM
        }
        spacing: root.theme.marginS

        // ── Header Row ──────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            // USB icon
            AtmoIcon {
                icon: "usb"
                pointSize: root.theme.fontSizeL
                color: device?.isMounted ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
            }

            // Label + subtitle
            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginXS

                NText {
                    Layout.fillWidth: true
                    text: root.displayLabel
                    pointSize: root.theme.fontSizeM
                    font.weight: Font.Medium
                    color: root.theme.mOnSurface
                    elide: Text.ElideRight
                }

                NText {
                    Layout.fillWidth: true
                    text: root.displaySubtitle
                    pointSize: root.theme.fontSizeXS
                    color: root.theme.mOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            // Mounted status badge
            Rectangle {
                visible: device?.isMounted ?? false
                width: statusLabel.implicitWidth + root.theme.marginS * 2
                height: statusLabel.implicitHeight + 4
                radius: height / 2
                color: Qt.tint(root.theme.mSurfaceVariant, Qt.alpha(root.theme.mPrimary, 0.16))

                NText {
                    id: statusLabel
                    anchors.centerIn: parent
                    text: pluginApi?.tr("device.mounted")
                    pointSize: root.theme.fontSizeXXS
                    color: root.theme.mOnSurface
                    font.weight: Font.Medium
                }
            }
        }

        // ── Mountpoint path ─────────────────────────────────────────────────
        NText {
            visible: device?.isMounted ?? false
            Layout.fillWidth: true
            text: device?.mountpoint || ""
            pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurfaceVariant
            elide: Text.ElideMiddle
            font.family: "monospace"
        }

        // ── Usage bar ────────────────────────────────────────────────────────
        ColumnLayout {
            visible: device?.isMounted ?? false
            Layout.fillWidth: true
            spacing: root.theme.marginXS

            // Bar
            Rectangle {
                Layout.fillWidth: true
                height: root.theme.marginXS
                radius: height / 2
                color: Qt.alpha(root.theme.mOutline, 0.3)

                Rectangle {
                    width: parent.width * Math.min((device?.usedPercent ?? 0) / 100, 1)
                    height: parent.height
                    radius: parent.radius
                    color: (device?.usedPercent ?? 0) > 90 ? root.theme.mError
                         : (device?.usedPercent ?? 0) > 75 ? root.theme.mTertiary
                         : root.theme.mPrimary

                    Behavior on width {
                        NumberAnimation { duration: root.theme.animationNormal }
                    }
                }
            }

            // Usage text
            RowLayout {
                Layout.fillWidth: true

                NText {
                    text: device?.usedSize ?? ""
                        ? pluginApi?.tr("device.used", { size: device?.usedSize ?? "" })
                        : pluginApi?.tr("device.loading")
                    pointSize: root.theme.fontSizeXXS
                    color: root.theme.mOnSurfaceVariant
                }

                Item { Layout.fillWidth: true }

                NText {
                    text: device?.freeSize ?? ""
                        ? pluginApi?.tr("device.free", { size: device?.freeSize ?? "" })
                        : ""
                    pointSize: root.theme.fontSizeXXS
                    color: root.theme.mOnSurfaceVariant
                }
            }
        }

        // ── Action Buttons ───────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginXS

            // Open in file browser (only when mounted)
            NButton {
                visible: device?.isMounted ?? false
                Layout.fillWidth: true
                text: pluginApi?.tr("device.action-open")
                icon: "folder-open"
                onClicked: root.openRequested(device.mountpoint)
            }

            // Copy path (only when mounted)
            AtmoIconButton {
                tooltipApi: root.pluginApi
                visible: device?.isMounted ?? false
                icon: "copy"
                tooltipText: pluginApi?.tr("device.action-copy-path")
                baseSize: root.theme.baseWidgetSize * 0.8
                colorBg: root.theme.mSurfaceVariant
                colorFg: root.theme.mOnSurfaceVariant
                colorBgHover: root.theme.mHover
                colorFgHover: root.theme.mOnHover
                colorBorder: "transparent"
                colorBorderHover: "transparent"
                onClicked: root.copyPathRequested(device.mountpoint)
            }

            // Mount (only when not mounted)
            NButton {
                visible: !(device?.isMounted ?? false)
                Layout.fillWidth: true
                text: pluginApi?.tr("device.action-mount")
                icon: "plug-connected"
                onClicked: root.mountRequested(device.path, root.displayLabel)
            }

            // Unmount
            AtmoIconButton {
                tooltipApi: root.pluginApi
                visible: device?.isMounted ?? false
                icon: "plug-connected-x"
                tooltipText: pluginApi?.tr("device.action-unmount")
                baseSize: root.theme.baseWidgetSize * 0.8
                colorBg: root.theme.mSurfaceVariant
                colorFg: root.theme.mOnSurfaceVariant
                colorBgHover: root.theme.mHover
                colorFgHover: root.theme.mOnHover
                colorBorder: "transparent"
                colorBorderHover: "transparent"
                onClicked: root.unmountRequested(device.path, root.displayLabel)
            }

            // Eject (safe remove)
            AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "player-eject"
                tooltipText: pluginApi?.tr("device.action-eject")
                baseSize: root.theme.baseWidgetSize * 0.8
                colorBg: root.theme.mSurfaceVariant
                colorFg: root.theme.mOnSurfaceVariant
                colorBgHover: root.theme.mError
                colorFgHover: root.theme.mOnError
                colorBorder: "transparent"
                colorBorderHover: "transparent"
                onClicked: root.ejectRequested(device.path, device.parentPath, root.displayLabel)
            }
        }
    }
}

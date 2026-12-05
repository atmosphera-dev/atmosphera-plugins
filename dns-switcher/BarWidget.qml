import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var mainInstance: pluginApi?.mainInstance

    readonly property real contentWidth: contentRow.implicitWidth + (root.theme.marginM * 2)
    readonly property real contentHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

    implicitWidth: contentWidth
    implicitHeight: contentHeight

    readonly property var providerIcons: ({
        "google": "brand-google",
        "cloudflare": "cloud",
        "opendns": "world",
        "adguard": "shield-check",
        "quad9": "lock"
    })

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        radius: height / 2
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        Behavior on color { ColorAnimation { duration: 150 } }

        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: root.theme.marginS

            AtmoIcon {
                icon: root.providerIcons[mainInstance?.activeProviderId || ""] || "globe"
                pointSize: root.theme.fontSizeS
                color: root.theme.mPrimary
            }

            NText {
                text: mainInstance?.currentDnsName || pluginApi?.tr("plugin.short_title") || "DNS"
                color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
                pointSize: root.layout?.barFontSize ?? root.theme.barFontSize
                font.weight: Font.Medium
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }
    }
}

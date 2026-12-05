import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    // Per-screen bar properties
    readonly property string screenName: screen?.name ?? ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

    readonly property string message:
        pluginApi?.pluginSettings?.message ||
        pluginApi?.manifest?.metadata?.defaultSettings?.message || ""

    readonly property real contentWidth: row.implicitWidth + root.theme.marginM * 2
    readonly property real contentHeight: capsuleHeight

    implicitWidth: contentWidth
    implicitHeight: contentHeight

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        radius: root.theme.radiusL
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: root.theme.marginS

            AtmoIcon {
                icon: "brand-spotify"
                color: root.theme.mOnSurface
            }
        }
    }

    SystemClock {
        id: clock
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            if (pluginApi) {
                if (clock.date.getTime() > pluginApi?.pluginSettings?.tokenExpiresAt) {
                    Logger.i("spotify-player", "Token expired, refreshing...")
                    pluginApi?.mainInstance.refreshAccessToken(pluginApi)
                }
                pluginApi?.openPanel(root.screen, root)
            }
        }
    }
}

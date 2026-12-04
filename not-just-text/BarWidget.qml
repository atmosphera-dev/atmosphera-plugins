import QtQuick
import Quickshell
import qs.Commons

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

    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property bool fortuneEnabled: cfg.fortuneEnabled ?? defaults.fortuneEnabled ?? false
    readonly property bool listEnabled: cfg.listEnabled ?? defaults.listEnabled ?? false
    readonly property var main: pluginApi?.settingsContext?.current() && pluginApi?.mainInstance
        ? pluginApi.mainInstance.settingsConsumerFor(pluginApi.settingsContext) : null
    property string displayText: fortuneEnabled
        ? (main?.fortuneText ?? "")
        : listEnabled
            ? (main?.listText ?? "")
            : (cfg.text ?? defaults.text ?? "")

    readonly property string screenName: screen?.name ?? ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

    readonly property real contentWidth: isVertical ? capsuleHeight : label.implicitWidth + root.theme.marginL * 2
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

        Text {
            id: label
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: root.displayText
            color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
            font.pointSize: root.layout?.barFontSize ?? root.theme.barFontSize
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                root.pluginApi?.openSettings(root);
            } else if (mouse.button === Qt.RightButton) {
                root.pluginApi?.showContextMenu(root, []);
            }
        }
    }
}

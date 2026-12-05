pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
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

    readonly property bool pillDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property bool isRunning: mainInstance?.running ?? false
    readonly property bool isEnabled: pluginApi?.pluginSettings?.enabled ?? true
    readonly property int maxVisible: pluginApi?.pluginSettings?.maxVisible ?? 4

    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

    readonly property real contentWidth: {
        if (isVertical) return root.capsuleHeight;
        return columnIndicator.implicitWidth + root.theme.marginM * 2;
    }
    readonly property real contentHeight: root.capsuleHeight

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

        Row {
            id: columnIndicator
            anchors.centerIn: parent
            spacing: root.theme.marginXXS
            opacity: isEnabled ? 1.0 : 0.35

            Repeater {
                model: root.maxVisible

                Rectangle {
                    width: Math.round(4 * root.theme.uiScaleRatio)
                    height: root.capsuleHeight * 0.5
                    radius: root.theme.radiusXXXS
                    color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
                }
            }
        }
    }

    // Status indicator dot
    Rectangle {
        anchors.bottom: visualCapsule.bottom
        anchors.horizontalCenter: visualCapsule.horizontalCenter
        anchors.bottomMargin: root.theme.marginXXXS
        width: Math.round(4 * root.theme.uiScaleRatio)
        height: Math.round(4 * root.theme.uiScaleRatio)
        radius: Math.round(2 * root.theme.uiScaleRatio)
        visible: isEnabled
        color: isRunning ? root.theme.mPrimary : root.theme.mSecondary
    }

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [{
            "label": isEnabled ? pluginApi?.tr("bar.disable") : pluginApi?.tr("bar.enable"),
            "id": "toggle",
            "icon": isEnabled ? "player-pause" : "player-play"
        }], action => {
            if (action === "toggle" && mainInstance) {
                if (!isEnabled) mainInstance.setMaxVisible(4, pluginApi);
                mainInstance.setEnabled(!isEnabled, pluginApi);
            }
        });
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                if (pluginApi) {
                    pluginApi.togglePanel(root.screen, root);
                }
            } else if (mouse.button === Qt.RightButton) {
                root.openWidgetMenu();
            }
        }
    }
}

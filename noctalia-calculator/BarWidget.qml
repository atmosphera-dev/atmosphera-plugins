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
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var mainInst: settingsConsumer
    readonly property bool isPanelOpen: pluginApi?.isPanelOpen ?? false
    readonly property bool isSelected: isPanelOpen

    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

    readonly property string badge: mainInst?.badgeText ?? ""
    readonly property color capsuleBgColor: {
        if (isSelected) {
            return mouseArea.containsMouse ? Qt.darker(root.theme.mPrimary, 1.08) : root.theme.mPrimary;
        }
        return mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor;
    }
    readonly property color contentColor: isSelected
        ? root.theme.mOnPrimary
        : (mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface)
    implicitWidth: visualCapsule.width
    implicitHeight: visualCapsule.height

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [{
            "label": pluginApi?.tr("bar.clear"),
            "id": "clear",
            "icon": "trash"
        }], action => {
            if (action === "clear") {
                mainInst?.clearAll();
            }
        });
    }

    Rectangle {
        id: visualCapsule
        anchors.centerIn: parent
        width: Math.max(root.capsuleHeight, iconRow.implicitWidth + root.theme.marginM * 2)
        height: root.capsuleHeight
        radius: root.theme.radiusL
        color: root.capsuleBgColor
        border.color: root.isSelected ? root.theme.mPrimary : root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing: badge !== "" ? root.theme.marginS : 0

            AtmoIcon {
                icon: "calculator"
                color: root.contentColor
            }

            NText {
                text: badge
                visible: text !== ""
                font.bold: true
                pointSize: root.theme.fontSizeS
                color: root.contentColor
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            root.pluginApi?.hideTooltip?.(root);
            if (mouse.button === Qt.RightButton) {
                root.openWidgetMenu();
            } else if (pluginApi) {
                pluginApi.togglePanel(root.screen, root);
            }
        }

        onEntered: {
            root.pluginApi?.showTooltip?.(root, pluginApi?.tr("bar.tooltip-title"));
        }

        onExited: root.pluginApi?.hideTooltip?.(root)
    }
}

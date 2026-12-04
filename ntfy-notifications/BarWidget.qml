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

    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var main: settingsConsumer
    readonly property int unreadCount: main ? main.unreadCount : 0

    // Track previous count for pulse animation
    property int previousUnreadCount: 0

    implicitWidth: isVertical ? capsuleHeight : contentRow.implicitWidth + root.theme.marginM * 2
    implicitHeight: isVertical ? capsuleHeight * 1.5 : capsuleHeight

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [
            { "label": pluginApi?.tr("menu.refresh"), "id": "refresh", "icon": "refresh" },
            { "label": pluginApi?.tr("menu.markAllRead"), "id": "markAllRead", "icon": "circle-check" }
        ], action => {
            if (action === "refresh" && main) {
                main.pollMessages();
            } else if (action === "markAllRead" && main) {
                main.markAllAsRead();
            }
        });
    }

    Rectangle {
        id: capsule
        anchors.centerIn: parent
        width: root.implicitWidth
        height: root.implicitHeight
        radius: root.theme.radiusM
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton

            onClicked: mouse => {
                if (mouse.button === Qt.LeftButton) {
                    if (pluginApi) pluginApi.togglePanel(root.screen, root);
                } else if (mouse.button === Qt.RightButton) {
                    root.openWidgetMenu();
                }
            }

            onEntered: {
                var text = unreadCount > 0
                    ? pluginApi?.tr("widget.tooltipWithCount", { count: unreadCount })
                    : pluginApi?.tr("widget.tooltip");
                root.pluginApi?.showTooltip?.(root, text);
            }

            onExited: {
                root.pluginApi?.hideTooltip?.(root);
            }
        }

        // Horizontal layout
        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: root.theme.marginXS
            visible: !isVertical

            AtmoIcon {
                icon: "bell"
                width: root.barFontSize * 1.4
                height: width
                color: unreadCount > 0 ? root.theme.mPrimary : (mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface)
            }

            // Badge
            Rectangle {
                visible: unreadCount > 0
                width: Math.max(badgeText.implicitWidth + root.theme.marginS * 2, height)
                height: root.barFontSize * 1.3
                radius: height / 2
                color: root.theme.mPrimary

                NText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: unreadCount > 99 ? "99+" : unreadCount.toString()
                    pointSize: root.barFontSize * 0.7
                    applyUiScale: false
                    color: root.theme.mOnPrimary
                    font.weight: root.theme.fontWeightBold
                }

                // Pulse animation on new messages
                SequentialAnimation {
                    id: pulseAnimation
                    loops: 2
                    PropertyAnimation {
                        target: capsule
                        property: "scale"
                        from: 1.0; to: 1.1
                        duration: 150
                        easing.type: Easing.OutQuad
                    }
                    PropertyAnimation {
                        target: capsule
                        property: "scale"
                        from: 1.1; to: 1.0
                        duration: 150
                        easing.type: Easing.InQuad
                    }
                }
            }
        }

        // Vertical layout
        ColumnLayout {
            anchors.centerIn: parent
            spacing: root.theme.marginXXS
            visible: isVertical

            AtmoIcon {
                icon: "bell"
                width: root.barFontSize * 1.4
                height: width
                color: unreadCount > 0 ? root.theme.mPrimary : (mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface)
                Layout.alignment: Qt.AlignHCenter
            }

            NText {
                visible: unreadCount > 0
                text: unreadCount > 99 ? "99+" : unreadCount.toString()
                pointSize: root.barFontSize * 0.6
                applyUiScale: false
                color: root.theme.mPrimary
                font.weight: root.theme.fontWeightBold
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    // Watch for unread count changes to trigger pulse
    onUnreadCountChanged: {
        if (unreadCount > previousUnreadCount && previousUnreadCount >= 0) {
            pulseAnimation.start();
        }
        previousUnreadCount = unreadCount;
    }
}

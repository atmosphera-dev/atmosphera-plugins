import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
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

    readonly property var mainInst: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property bool isPanelOpen: pluginApi?.isPanelOpen ?? false
    readonly property bool isSelected: isPanelOpen

    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)

    readonly property string badge: mainInst?.badgeText() ?? ""
    readonly property real textWidth: badgeText.implicitWidth
    readonly property string currentState: mainInst?.enabled ? (mainInst?.state ?? "unconfigured") : "disabled"
    readonly property color capsuleBgColor: {
        if (isSelected) {
            return mouseArea.containsMouse ? Qt.darker(root.theme.mPrimary, 1.08) : root.theme.mPrimary;
        }
        return mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor;
    }
    readonly property color iconColor: {
        if (isSelected) return root.theme.mOnPrimary;
        return mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface;
    }
    readonly property color badgeColor: isSelected
        ? root.theme.mOnPrimary
        : (mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface)
    readonly property color statusBadgeBg: mainInst ? mainInst.statusBadgeBackground(root.currentState) : root.theme.mOutline
    readonly property color statusBadgeFg: mainInst ? mainInst.statusBadgeForeground(root.currentState) : root.theme.mOnSurface
    readonly property string statusBadgeIcon: mainInst ? mainInst.statusBadgeIcon(root.currentState) : ""

    implicitWidth: visualCapsule.width
    implicitHeight: visualCapsule.height

    function tooltipText() {
        if (!mainInst) return "Syncthing";
        const stateCode = mainInst.enabled ? mainInst.state : "disabled";
        return pluginApi?.tr("bar.tooltip", {
            "state": mainInst.stateLabel(stateCode),
            "summary": mainInst.statusSummary()
        });
    }

    function openWidgetMenu() {
        root.pluginApi?.showContextMenu(root, () => [
            {
                "label": mainInst?.enabled ? pluginApi?.tr("bar.disable") : pluginApi?.tr("bar.enable"),
                "id": "toggle",
                "icon": mainInst?.enabled ? "player-pause" : "player-play"
            },
            {
                "label": pluginApi?.tr("bar.refresh"),
                "id": "refresh",
                "icon": "refresh"
            }
        ], action => {
            if (action === "toggle" && pluginApi?.pluginSettings) {
                pluginApi.pluginSettings.enabled = !(mainInst?.enabled ?? true);
                pluginApi.saveSettings();
            } else if (action === "refresh" && mainInst) {
                mainInst.requestPoll(true);
            }
        });
    }

    Rectangle {
        id: visualCapsule
        anchors.centerIn: parent
        width: Math.max(root.capsuleHeight, iconRow.implicitWidth + root.theme.marginM * 2)
        height: root.capsuleHeight
        color: root.capsuleBgColor
        radius: root.theme.radiusL
        border.color: isSelected ? root.theme.mPrimary : root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        Row {
            id: iconRow
            anchors.centerIn: parent
            spacing: badge ? root.theme.marginXS : 0

            Image {
                width: root.capsuleHeight * 0.55
                height: root.capsuleHeight * 0.55
                source: Qt.resolvedUrl("icon.svg")
                sourceSize: Qt.size(width, height)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                opacity: mainInst?.enabled ? 0.9 : 0.35
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.iconColor
                }
            }

            NText {
                id: badgeText
                text: root.badge
                visible: text !== ""
                font.bold: true
                pointSize: root.theme.fontSizeS
                color: root.badgeColor
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.bottomMargin: root.theme.marginXXS
            anchors.rightMargin: root.theme.marginXXS
            width: Math.round((root.statusBadgeIcon ? 14 : 8) * root.theme.uiScaleRatio)
            height: Math.round((root.statusBadgeIcon ? 14 : 8) * root.theme.uiScaleRatio)
            radius: width / 2
            color: root.statusBadgeBg

            AtmoIcon {
                anchors.centerIn: parent
                visible: root.statusBadgeIcon !== ""
                icon: root.statusBadgeIcon
                pointSize: root.theme.fontSizeXXS
                color: root.statusBadgeFg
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
            if (mouse.button === Qt.RightButton) {
                root.openWidgetMenu();
            } else if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }

        onEntered: {
            root.pluginApi?.showTooltip?.(root, root.tooltipText());
        }

        onExited: {
            root.pluginApi?.hideTooltip?.(root);
        }
    }
}

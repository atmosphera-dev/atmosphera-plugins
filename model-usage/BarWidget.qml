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
    readonly property var mainInstance: settingsConsumer
    property var activeProvider: mainInstance?.activeProvider

    readonly property string screenName: screen ? screen.name : ""
    readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
    readonly property bool isBarVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
    readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

    property string barMetric: mainInstance?.barMetric ?? "prompts"

    property string displayText: {
        if (!activeProvider)
            return "\u2014";
        if (barMetric === "usage") {
            const rl = activeProvider.rateLimitPercent ?? -1;
            const rl2 = activeProvider.secondaryRateLimitPercent ?? -1;
            if (!(rl >= 0)) {
                const status = String(activeProvider.usageStatusText ?? "");
                if (status !== "")
                    return status;
                return "\u2014";
            }
            let text = Math.round(rl * 100) + "%";
            if (rl2 >= 0) {
                text += "·" + Math.round(rl2 * 100) + "%";
            }
            return text;
        }
        if (barMetric === "tokens")
            return mainInstance?.formatTokenCount(activeProvider.todayTotalTokens) ?? "0";
        return String(activeProvider.todayPrompts);
    }

    property string tooltipText: {
        if (!activeProvider)
            return "Model Usage";
        const name = activeProvider.providerName;
        const prompts = activeProvider.todayPrompts;
        const sess = activeProvider.todaySessions;
        const tokens = mainInstance?.formatTokenCount(activeProvider.todayTotalTokens) ?? "0";
        let tip = name + " \u2014 Today: " + prompts + " prompts, " + sess + " sessions, " + tokens + " tokens";
        
        const rl = activeProvider.rateLimitPercent;
        const rl2 = activeProvider.secondaryRateLimitPercent;
        
        if (rl >= 0) {
            tip += " \u00b7 " + activeProvider.rateLimitLabel + ": " + Math.round(rl * 100) + "%";
            if (rl2 >= 0) {
                tip += " \u00b7 " + activeProvider.secondaryRateLimitLabel + ": " + Math.round(rl2 * 100) + "%";
            }
        } else if ((activeProvider.usageStatusText ?? "") !== "") {
            tip += " \u00b7 " + activeProvider.usageStatusText;
        }
        return tip;
    }

    readonly property real contentWidth: isBarVertical ? capsuleHeight : content.implicitWidth + root.theme.marginM * 2
    readonly property real contentHeight: isBarVertical ? content.implicitHeight + root.theme.marginM * 2 : capsuleHeight

    anchors.centerIn: parent
    implicitWidth: contentWidth
    implicitHeight: contentHeight

    function openWidgetMenu() {
        pluginApi?.showContextMenu(root, () => [
            {
                "label": "Refresh",
                "id": "refresh",
                "icon": "refresh"
            }
        ], action => {
            if (action === "refresh") {
                mainInstance?.refresh();
            }
        }, { kind: "content" });
    }

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        radius: root.theme.radiusL
        color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
        border.color: root.theme.capsuleBorderColor
        border.width: root.theme.capsuleBorderWidth

        Item {
            id: content
            anchors.centerIn: parent
            implicitWidth: rowLayout.visible ? rowLayout.implicitWidth : colLayout.implicitWidth
            implicitHeight: rowLayout.visible ? rowLayout.implicitHeight : colLayout.implicitHeight

            RowLayout {
                id: rowLayout
                visible: !root.isBarVertical
                spacing: root.theme.marginS

                AtmoIcon {
                    icon: root.activeProvider?.providerIcon ?? "ai"
                    pointSize: root.barFontSize
                    applyUiScale: false
                    color: root.theme.mPrimary
                    Layout.alignment: Qt.AlignVCenter
                }

                NText {
                    text: root.displayText
                    pointSize: root.barFontSize
                    applyUiScale: false
                    font.weight: root.theme.fontWeightSemiBold
                    color: root.theme.mOnSurface
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            ColumnLayout {
                id: colLayout
                visible: root.isBarVertical
                spacing: root.theme.marginXS

                AtmoIcon {
                    icon: root.activeProvider?.providerIcon ?? "ai"
                    pointSize: root.barFontSize
                    applyUiScale: false
                    color: root.theme.mPrimary
                    Layout.alignment: Qt.AlignHCenter
                }

                NText {
                    text: root.displayText
                    pointSize: root.barFontSize
                    applyUiScale: false
                    font.weight: root.theme.fontWeightSemiBold
                    color: root.theme.mOnSurface
                    Layout.alignment: Qt.AlignHCenter
                }
            }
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
                root.pluginApi?.hideTooltip?.(root);
                pluginApi?.togglePanel(root.screen, root);
            } else if (mouse.button === Qt.RightButton) {
                root.pluginApi?.hideTooltip?.(root);
                root.openWidgetMenu();
            }
        }

        onEntered: {
            root.pluginApi?.showTooltip?.(root, root.tooltipText);
        }

        onExited: {
            root.pluginApi?.hideTooltip?.(root);
        }
    }
}

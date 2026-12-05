pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var mainInstance: settingsConsumer
    readonly property color sectionBackgroundColor: root.theme.mSurfaceVariant
    readonly property color usageWarnColor: Qt.alpha(root.theme.mError, 0.72)

    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true
    property real contentPreferredWidth: 400 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 560 * root.theme.uiScaleRatio

    anchors.fill: parent

    property int selectedTabIndex: 0
    property var selectedProvider: {
        const ep = mainInstance?.enabledProviders ?? [];
        if (ep.length === 0)
            return null;
        return ep[Math.min(selectedTabIndex, ep.length - 1)];
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: 0

            NTabBar {
                id: tabBar
                Layout.fillWidth: true
                visible: (mainInstance?.enabledProviders ?? []).length > 1

                Repeater {
                    model: mainInstance?.enabledProviders ?? []

                    NTabButton {
                        required property var modelData
                        required property int index
                        readonly property int tabCount: (mainInstance?.enabledProviders ?? []).length
                        text: modelData.providerName
                        width: tabCount > 0 ? Math.floor(tabBar.width / tabCount) : implicitWidth
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        checked: index === root.selectedTabIndex
                        onClicked: root.selectedTabIndex = index
                    }
                }
            }

            Item {
                height: root.theme.marginM
                Layout.fillWidth: true
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: contentLayout.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: contentLayout
                    width: parent.width
                    spacing: root.theme.marginL

                    NText {
                        visible: !root.selectedProvider
                        text: "No providers enabled. Enable providers in Settings."
                        pointSize: root.theme.fontSizeM
                        color: root.theme.mOnSurfaceVariant
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        Layout.topMargin: root.theme.marginXL
                    }

                    NText {
                        visible: root.selectedProvider && !root.selectedProvider.ready
                        text: root.selectedProvider ? (root.selectedProvider.providerName + " — waiting for data...") : ""
                        pointSize: root.theme.fontSizeM
                        color: root.theme.mOnSurfaceVariant
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        Layout.topMargin: root.theme.marginXL
                    }

                    RowLayout {
                        visible: !!root.selectedProvider
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        AtmoIcon {
                            icon: root.selectedProvider?.providerIcon ?? "ai"
                            pointSize: root.theme.fontSizeXXXL
                            color: root.theme.mPrimary
                        }

                        NText {
                            text: (root.selectedProvider?.providerName ?? "") + " Usage"
                            pointSize: root.theme.fontSizeXL
                            font.weight: root.theme.fontWeightBold
                            color: root.theme.mOnSurface
                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: (root.selectedProvider?.tierLabel ?? "") !== ""
                            color: Qt.alpha(root.theme.mPrimary, 0.15)
                            radius: root.theme.radiusXS
                            implicitWidth: tierText.implicitWidth + root.theme.marginL
                            implicitHeight: tierText.implicitHeight + root.theme.marginS

                            NText {
                                id: tierText
                                anchors.centerIn: parent
                                text: root.selectedProvider?.tierLabel ?? ""
                                pointSize: root.theme.fontSizeS
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mPrimary
                            }
                        }
                    }

                    Rectangle {
                        visible: !!root.selectedProvider
                        Layout.fillWidth: true
                        height: 1
                        color: root.theme.mOutline
                    }

                    Rectangle {
                        visible: !!root.selectedProvider && (root.selectedProvider?.usageStatusText ?? "") !== ""
                        Layout.fillWidth: true
                        color: Qt.alpha(root.theme.mError, 0.12)
                        radius: root.theme.radiusS
                        implicitHeight: authStatusColumn.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: authStatusColumn
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: root.theme.marginL
                            }
                            spacing: root.theme.marginXS

                            NText {
                                text: root.selectedProvider?.usageStatusText ?? ""
                                pointSize: root.theme.fontSizeM
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mError
                            }

                            NText {
                                text: root.selectedProvider?.authHelpText ?? ""
                                pointSize: root.theme.fontSizeXS
                                color: root.theme.mOnSurfaceVariant
                            }
                        }
                    }

                    Rectangle {
                        visible: (root.selectedProvider?.rateLimitPercent ?? -1) >= 0
                        Layout.fillWidth: true
                        color: root.sectionBackgroundColor
                        radius: root.theme.radiusS
                        implicitHeight: rateLimitColumn.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: rateLimitColumn
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: root.theme.marginL
                            }
                            spacing: root.theme.marginM

                            NText {
                                text: "Rate Limit Usage"
                                pointSize: root.theme.fontSizeL
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mPrimary
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: root.theme.marginXS

                                RowLayout {
                                    Layout.fillWidth: true
                                    NText {
                                        text: root.selectedProvider?.rateLimitLabel ?? ""
                                        pointSize: root.theme.fontSizeS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                    Item {
                                        Layout.fillWidth: true
                                    }
                                    NText {
                                        text: {
                                            const u = root.selectedProvider?.rateLimitPercent ?? -1;
                                            if (u < 0)
                                                return "\u2014";
                                            return Math.round(u * 100) + "%";
                                        }
                                        pointSize: root.theme.fontSizeS
                                        font.weight: root.theme.fontWeightBold
                                        color: {
                                            const u = root.selectedProvider?.rateLimitPercent ?? 0;
                                            if (u >= 0.9)
                                                return root.theme.mError;
                                            if (u >= 0.7)
                                                return root.usageWarnColor;
                                            return root.theme.mOnSurface;
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 8
                                    color: Qt.alpha(root.theme.mOutline, 0.2)
                                    radius: root.theme.radiusXXS

                                    Rectangle {
                                        anchors {
                                            left: parent.left
                                            top: parent.top
                                            bottom: parent.bottom
                                        }
                                        radius: root.theme.radiusXXS
                                        color: {
                                            const u = root.selectedProvider?.rateLimitPercent ?? 0;
                                            if (u >= 0.9)
                                                return root.theme.mError;
                                            if (u >= 0.7)
                                                return root.usageWarnColor;
                                            return root.theme.mPrimary;
                                        }
                                        width: parent.width * Math.min(1.0, Math.max(0, root.selectedProvider?.rateLimitPercent ?? 0))

                                        Behavior on width {
                                            NumberAnimation {
                                                duration: root.theme.animationNormal
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                    }
                                }

                                NText {
                                    visible: (root.selectedProvider?.rateLimitResetAt ?? "") !== ""
                                    text: "Resets in " + (root.selectedProvider?.formatResetTime(root.selectedProvider?.rateLimitResetAt ?? "") ?? "")
                                    pointSize: root.theme.fontSizeXS
                                    color: root.theme.mOnSurfaceVariant
                                }
                            }

                            ColumnLayout {
                                visible: (root.selectedProvider?.secondaryRateLimitPercent ?? -1) >= 0
                                Layout.fillWidth: true
                                spacing: root.theme.marginXS

                                RowLayout {
                                    Layout.fillWidth: true
                                    NText {
                                        text: root.selectedProvider?.secondaryRateLimitLabel ?? ""
                                        pointSize: root.theme.fontSizeS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                    Item {
                                        Layout.fillWidth: true
                                    }
                                    NText {
                                        text: {
                                            const u = root.selectedProvider?.secondaryRateLimitPercent ?? -1;
                                            if (u < 0)
                                                return "\u2014";
                                            return Math.round(u * 100) + "%";
                                        }
                                        pointSize: root.theme.fontSizeS
                                        font.weight: root.theme.fontWeightBold
                                        color: {
                                            const u = root.selectedProvider?.secondaryRateLimitPercent ?? 0;
                                            if (u >= 0.9)
                                                return root.theme.mError;
                                            if (u >= 0.7)
                                                return root.usageWarnColor;
                                            return root.theme.mOnSurface;
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 8
                                    color: Qt.alpha(root.theme.mOutline, 0.2)
                                    radius: root.theme.radiusXXS

                                    Rectangle {
                                        anchors {
                                            left: parent.left
                                            top: parent.top
                                            bottom: parent.bottom
                                        }
                                        radius: root.theme.radiusXXS
                                        color: {
                                            const u = root.selectedProvider?.secondaryRateLimitPercent ?? 0;
                                            if (u >= 0.9)
                                                return root.theme.mError;
                                            if (u >= 0.7)
                                                return root.usageWarnColor;
                                            return root.theme.mPrimary;
                                        }
                                        width: parent.width * Math.min(1.0, Math.max(0, root.selectedProvider?.secondaryRateLimitPercent ?? 0))

                                        Behavior on width {
                                            NumberAnimation {
                                                duration: root.theme.animationNormal
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                    }
                                }

                                NText {
                                    visible: (root.selectedProvider?.secondaryRateLimitResetAt ?? "") !== ""
                                    text: "Resets in " + (root.selectedProvider?.formatResetTime(root.selectedProvider?.secondaryRateLimitResetAt ?? "") ?? "")
                                    pointSize: root.theme.fontSizeXS
                                    color: root.theme.mOnSurfaceVariant
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: (root.selectedProvider?.ready ?? false) && (root.selectedProvider?.hasLocalStats ?? false)
                        Layout.fillWidth: true
                        color: root.sectionBackgroundColor
                        radius: root.theme.radiusS
                        implicitHeight: todayColumn.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: todayColumn
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: root.theme.marginL
                            }
                            spacing: root.theme.marginM

                            NText {
                                text: "Today"
                                pointSize: root.theme.fontSizeL
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mPrimary
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.theme.marginXL

                                ColumnLayout {
                                    spacing: root.theme.marginXXS
                                    NText {
                                        text: String(root.selectedProvider?.todayPrompts ?? 0)
                                        pointSize: root.theme.fontSizeXXL
                                        font.weight: root.theme.fontWeightBold
                                        color: root.theme.mOnSurface
                                    }
                                    NText {
                                        text: "prompts"
                                        pointSize: root.theme.fontSizeXS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                }

                                ColumnLayout {
                                    spacing: root.theme.marginXXS
                                    NText {
                                        text: String(root.selectedProvider?.todaySessions ?? 0)
                                        pointSize: root.theme.fontSizeXXL
                                        font.weight: root.theme.fontWeightBold
                                        color: root.theme.mOnSurface
                                    }
                                    NText {
                                        text: "sessions"
                                        pointSize: root.theme.fontSizeXS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                }
                            }

                            Repeater {
                                model: {
                                    const toks = root.selectedProvider?.todayTokensByModel ?? {};
                                    const result = [];
                                    for (const k in toks)
                                        result.push({
                                            modelId: k,
                                            count: toks[k]
                                        });
                                    return result;
                                }

                                RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginS

                                    NText {
                                        text: mainInstance?.friendlyModelName(modelData.modelId) ?? modelData.modelId
                                        pointSize: root.theme.fontSizeS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                    Item {
                                        Layout.fillWidth: true
                                    }
                                    NText {
                                        text: (mainInstance?.formatTokenCount(modelData.count) ?? "0") + " tokens"
                                        pointSize: root.theme.fontSizeS
                                        font.weight: root.theme.fontWeightSemiBold
                                        color: root.theme.mOnSurface
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: (root.selectedProvider?.recentDays ?? []).length > 0
                        Layout.fillWidth: true
                        color: root.sectionBackgroundColor
                        radius: root.theme.radiusS
                        implicitHeight: weekColumn.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: weekColumn
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: root.theme.marginL
                            }
                            spacing: root.theme.marginS

                            NText {
                                text: "Last 7 Days"
                                pointSize: root.theme.fontSizeL
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mPrimary
                            }

                            Repeater {
                                model: root.selectedProvider?.recentDays ?? []

                                RowLayout {
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginS

                                    NText {
                                        text: {
                                            const d = modelData.date;
                                            if (!d)
                                                return "";
                                            const dt = new Date(d + "T00:00:00");
                                            const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
                                            return days[dt.getDay()] + " " + String(dt.getMonth() + 1).padStart(2, "0") + "/" + String(dt.getDate()).padStart(2, "0");
                                        }
                                        pointSize: root.theme.fontSizeXS
                                        color: root.theme.mOnSurfaceVariant
                                        Layout.preferredWidth: 55
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 12
                                        color: Qt.alpha(root.theme.mOutline, 0.2)
                                        radius: root.theme.radiusXXS

                                        Rectangle {
                                            anchors {
                                                left: parent.left
                                                top: parent.top
                                                bottom: parent.bottom
                                            }
                                            radius: root.theme.radiusXXS
                                            color: root.theme.mPrimary
                                            width: {
                                                const days = root.selectedProvider?.recentDays ?? [];
                                                let maxCount = 1;
                                                for (let i = 0; i < days.length; i++) {
                                                    if ((days[i]?.messageCount ?? 0) > maxCount)
                                                        maxCount = days[i].messageCount;
                                                }
                                                const count = modelData?.messageCount ?? 0;
                                                return parent.width * (count / maxCount);
                                            }

                                            Behavior on width {
                                                NumberAnimation {
                                                    duration: root.theme.animationNormal
                                                    easing.type: Easing.OutCubic
                                                }
                                            }
                                        }
                                    }

                                    NText {
                                        text: mainInstance?.formatTokenCount(modelData?.messageCount ?? 0) ?? "0"
                                        pointSize: root.theme.fontSizeXS
                                        font.weight: root.theme.fontWeightSemiBold
                                        color: root.theme.mOnSurface
                                        Layout.preferredWidth: 30
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: {
                            const usage = root.selectedProvider?.modelUsage ?? {};
                            return Object.keys(usage).length > 0;
                        }
                        Layout.fillWidth: true
                        color: root.sectionBackgroundColor
                        radius: root.theme.radiusS
                        implicitHeight: allTimeColumn.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: allTimeColumn
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                margins: root.theme.marginL
                            }
                            spacing: root.theme.marginM

                            NText {
                                text: "All-Time"
                                pointSize: root.theme.fontSizeL
                                font.weight: root.theme.fontWeightSemiBold
                                color: root.theme.mPrimary
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.theme.marginXL

                                ColumnLayout {
                                    spacing: root.theme.marginXXS
                                    NText {
                                        text: mainInstance?.formatTokenCount(root.selectedProvider?.totalPrompts ?? 0) ?? "0"
                                        pointSize: root.theme.fontSizeXL
                                        font.weight: root.theme.fontWeightBold
                                        color: root.theme.mOnSurface
                                    }
                                    NText {
                                        text: "messages"
                                        pointSize: root.theme.fontSizeXS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                }

                                ColumnLayout {
                                    spacing: root.theme.marginXXS
                                    NText {
                                        text: String(root.selectedProvider?.totalSessions ?? 0)
                                        pointSize: root.theme.fontSizeXL
                                        font.weight: root.theme.fontWeightBold
                                        color: root.theme.mOnSurface
                                    }
                                    NText {
                                        text: "sessions"
                                        pointSize: root.theme.fontSizeXS
                                        color: root.theme.mOnSurfaceVariant
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 1
                                color: root.theme.mOutline
                            }

                            Repeater {
                                model: {
                                    const usage = root.selectedProvider?.modelUsage ?? {};
                                    const result = [];
                                    for (const k in usage)
                                        result.push({
                                            modelId: k,
                                            data: usage[k]
                                        });
                                    return result;
                                }

                                ColumnLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginXS

                                    NText {
                                        text: mainInstance?.friendlyModelName(modelData.modelId) ?? modelData.modelId
                                        pointSize: root.theme.fontSizeM
                                        font.weight: root.theme.fontWeightSemiBold
                                        color: root.theme.mOnSurface
                                    }

                                    GridLayout {
                                        Layout.fillWidth: true
                                        Layout.leftMargin: root.theme.marginM
                                        columns: 2
                                        columnSpacing: root.theme.marginL
                                        rowSpacing: root.theme.marginXXS

                                        NText {
                                            text: "Input"
                                            pointSize: root.theme.fontSizeXS
                                            color: root.theme.mOnSurfaceVariant
                                        }
                                        NText {
                                            text: mainInstance?.formatTokenCount(modelData.data?.inputTokens ?? 0) ?? "0"
                                            pointSize: root.theme.fontSizeXS
                                            font.weight: root.theme.fontWeightSemiBold
                                            color: root.theme.mOnSurface
                                        }

                                        NText {
                                            text: "Output"
                                            pointSize: root.theme.fontSizeXS
                                            color: root.theme.mOnSurfaceVariant
                                        }
                                        NText {
                                            text: mainInstance?.formatTokenCount(modelData.data?.outputTokens ?? 0) ?? "0"
                                            pointSize: root.theme.fontSizeXS
                                            font.weight: root.theme.fontWeightSemiBold
                                            color: root.theme.mOnSurface
                                        }

                                        NText {
                                            text: "Cache Read"
                                            pointSize: root.theme.fontSizeXS
                                            color: root.theme.mOnSurfaceVariant
                                        }
                                        NText {
                                            text: mainInstance?.formatTokenCount(modelData.data?.cacheReadInputTokens ?? 0) ?? "0"
                                            pointSize: root.theme.fontSizeXS
                                            font.weight: root.theme.fontWeightSemiBold
                                            color: root.theme.mOnSurface
                                        }

                                        NText {
                                            text: "Cache Write"
                                            pointSize: root.theme.fontSizeXS
                                            color: root.theme.mOnSurfaceVariant
                                        }
                                        NText {
                                            text: mainInstance?.formatTokenCount(modelData.data?.cacheCreationInputTokens ?? 0) ?? "0"
                                            pointSize: root.theme.fontSizeXS
                                            font.weight: root.theme.fontWeightSemiBold
                                            color: root.theme.mOnSurface
                                        }
                                    }

                                    Item {
                                        height: root.theme.marginXS
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

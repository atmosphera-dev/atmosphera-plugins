pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Services.UI
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var pluginApi: null

    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 420 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 550 * root.theme.uiScaleRatio
    readonly property bool allowAttach: true

    anchors.fill: parent

    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var main: settingsConsumer
    readonly property var messages: main ? main.messages : []
    readonly property string errorMessage: main ? main.errorMessage : ""
    readonly property bool isLoading: main ? main.isLoading : false
    readonly property string topics: main ? main.topics : ""

    // Priority colors
    function priorityColor(priority) {
        switch (priority) {
            case 1: return root.theme.mOnSurfaceVariant  // min
            case 2: return root.theme.mOnSurfaceVariant  // low
            case 3: return root.theme.mOnSurface         // default
            case 4: return "#FB8C00" // high
            case 5: return root.theme.mError             // urgent
            default: return root.theme.mOnSurface
        }
    }

    function priorityLabel(priority) {
        switch (priority) {
            case 1: return pluginApi?.tr("priority.min")
            case 2: return pluginApi?.tr("priority.low")
            case 3: return pluginApi?.tr("priority.default")
            case 4: return pluginApi?.tr("priority.high")
            case 5: return pluginApi?.tr("priority.urgent")
            default: return ""
        }
    }

    function formatRelativeTime(unixTime) {
        if (!unixTime) return "";
        var now = Math.floor(Date.now() / 1000);
        var diff = now - unixTime;

        if (diff < 60) return pluginApi?.tr("panel.timeNow");
        if (diff < 3600) {
            var mins = Math.floor(diff / 60);
            return pluginApi?.tr("panel.timeMinutes", { count: mins });
        }
        if (diff < 86400) {
            var hours = Math.floor(diff / 3600);
            return pluginApi?.tr("panel.timeHours", { count: hours });
        }
        var days = Math.floor(diff / 86400);
        return pluginApi?.tr("panel.timeDays", { count: days });
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            // --- Header ---
            NBox {
                Layout.fillWidth: true
                Layout.preferredHeight: headerContent.implicitHeight + root.theme.marginL

                RowLayout {
                    id: headerContent
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginS

                    AtmoIcon {
                        icon: "bell"
                        width: root.theme.fontSizeXXL
                        height: width
                        color: root.theme.mPrimary
                    }

                    NText {
                        text: pluginApi?.tr("panel.title")
                        pointSize: root.theme.fontSizeL
                        font.weight: root.theme.fontWeightBold
                        color: root.theme.mOnSurface
                        Layout.fillWidth: true
                    }

                    AtmoIconButton {
                        tooltipApi: root.pluginApi
                        icon: "circle-check"
                        tooltipText: pluginApi?.tr("panel.markAllRead")
                        baseSize: root.theme.baseWidgetSize * 0.8
                        onClicked: {
                            if (main) main.markAllAsRead();
                        }
                    }

                    AtmoIconButton {
                        tooltipApi: root.pluginApi
                        icon: "refresh"
                        tooltipText: pluginApi?.tr("panel.refresh")
                        baseSize: root.theme.baseWidgetSize * 0.8
                        onClicked: {
                            if (main) main.pollMessages();
                        }
                    }

                    AtmoIconButton {
                        tooltipApi: root.pluginApi
                        icon: "x"
                        tooltipText: pluginApi?.tr("panel.close")
                        baseSize: root.theme.baseWidgetSize * 0.8
                        onClicked: {
                            if (pluginApi)
                                pluginApi.withCurrentScreen(s => pluginApi.closePanel(s));
                        }
                    }
                }
            }

            // --- Error banner ---
            NBox {
                visible: errorMessage.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: errorRow.implicitHeight + root.theme.marginL

                Rectangle {
                    anchors.fill: parent
                    radius: root.theme.radiusS
                    color: Qt.alpha(root.theme.mError, 0.1)
                    border.width: root.theme.borderS
                    border.color: root.theme.mError
                }

                RowLayout {
                    id: errorRow
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginS

                    AtmoIcon {
                        icon: "alert-triangle"
                        width: root.theme.fontSizeL
                        height: width
                        color: root.theme.mError
                    }

                    NText {
                        text: errorMessage
                        color: root.theme.mError
                        pointSize: root.theme.fontSizeS
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }
                }
            }

            // --- Content ---
            NScrollView {
                id: contentScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                horizontalPolicy: ScrollBar.AlwaysOff
                verticalPolicy: ScrollBar.AsNeeded
                reserveScrollbarSpace: false
                gradientColor: root.theme.mSurface

                ColumnLayout {
                    width: contentScroll.availableWidth
                    spacing: root.theme.marginS

                    // Loading state
                    NBox {
                        visible: isLoading && messages.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: loadingCol.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: loadingCol
                            anchors.centerIn: parent
                            spacing: root.theme.marginL

                            NBusyIndicator {
                                running: true
                                color: root.theme.mPrimary
                                size: root.theme.baseWidgetSize
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.loading")
                                pointSize: root.theme.fontSizeM
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    // No topics configured
                    NBox {
                        visible: !isLoading && topics.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: noTopicsCol.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: noTopicsCol
                            anchors.centerIn: parent
                            spacing: root.theme.marginL
                            width: parent.width - root.theme.marginXL

                            AtmoIcon {
                                icon: "bell-off"
                                width: 48
                                height: 48
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.noTopics")
                                pointSize: root.theme.fontSizeL
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.noTopicsHint")
                                pointSize: root.theme.fontSizeS
                                color: root.theme.mOnSurfaceVariant
                                wrapMode: Text.Wrap
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // Empty state (topics set but no messages)
                    NBox {
                        visible: !isLoading && topics.length > 0 && messages.length === 0 && errorMessage.length === 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: emptyCol.implicitHeight + root.theme.marginXL

                        ColumnLayout {
                            id: emptyCol
                            anchors.centerIn: parent
                            spacing: root.theme.marginL
                            width: parent.width - root.theme.marginXL

                            AtmoIcon {
                                icon: "inbox"
                                width: 48
                                height: 48
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.empty")
                                pointSize: root.theme.fontSizeL
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.emptyHint")
                                pointSize: root.theme.fontSizeS
                                color: root.theme.mOnSurfaceVariant
                                wrapMode: Text.Wrap
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                            }
                        }
                    }

                    // --- Message list ---
                    Repeater {
                        model: messages

                        NBox {
                            required property var modelData
                            id: messageItem
                            Layout.fillWidth: true
                            Layout.leftMargin: root.theme.marginXS
                            Layout.rightMargin: root.theme.marginXS
                            implicitHeight: messageCol.implicitHeight + root.theme.marginL

                            readonly property bool isRead: main ? main.isMessageRead(modelData.id) : false
                            readonly property real itemOpacity: isRead ? 0.6 : 1.0

                            ColumnLayout {
                                id: messageCol
                                anchors.fill: parent
                                anchors.margins: root.theme.marginM
                                spacing: root.theme.marginXS

                                // Top row: topic badge + time + priority
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginS

                                    // Unread dot
                                    Rectangle {
                                        visible: !messageItem.isRead
                                        width: 8
                                        height: 8
                                        radius: width / 2
                                        color: root.theme.mPrimary
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    // Topic badge
                                    Rectangle {
                                        color: Qt.alpha(root.theme.mPrimary, 0.15)
                                        radius: root.theme.radiusS
                                        width: topicText.implicitWidth + root.theme.marginS * 2
                                        height: topicText.implicitHeight + root.theme.marginXXS * 2
                                        Layout.alignment: Qt.AlignVCenter

                                        NText {
                                            id: topicText
                                            anchors.centerIn: parent
                                            text: modelData.topic || ""
                                            pointSize: root.theme.fontSizeXXS
                                            color: root.theme.mPrimary
                                            font.weight: root.theme.fontWeightMedium
                                            opacity: messageItem.itemOpacity
                                        }
                                    }

                                    // Priority indicator (only for non-default)
                                    Rectangle {
                                        visible: modelData.priority !== 3 && modelData.priority !== undefined
                                        color: Qt.alpha(priorityColor(modelData.priority), 0.15)
                                        radius: root.theme.radiusS
                                        width: prioText.implicitWidth + root.theme.marginS * 2
                                        height: prioText.implicitHeight + root.theme.marginXXS * 2
                                        Layout.alignment: Qt.AlignVCenter

                                        NText {
                                            id: prioText
                                            anchors.centerIn: parent
                                            text: priorityLabel(modelData.priority)
                                            pointSize: root.theme.fontSizeXXS
                                            color: priorityColor(modelData.priority)
                                            font.weight: root.theme.fontWeightMedium
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // Timestamp
                                    NText {
                                        text: formatRelativeTime(modelData.time)
                                        pointSize: root.theme.fontSizeXXS
                                        color: root.theme.mOnSurfaceVariant
                                        opacity: messageItem.itemOpacity
                                    }
                                }

                                // Title (if present)
                                NText {
                                    visible: modelData.title && modelData.title.length > 0
                                    text: modelData.title || ""
                                    pointSize: root.theme.fontSizeM
                                    font.weight: root.theme.fontWeightBold
                                    color: root.theme.mOnSurface
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                    opacity: messageItem.itemOpacity
                                }

                                // Message body
                                NText {
                                    visible: modelData.message && modelData.message.length > 0
                                    text: modelData.message || ""
                                    pointSize: root.theme.fontSizeS
                                    color: root.theme.mOnSurface
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                    opacity: messageItem.itemOpacity
                                }

                                // Tags (if present)
                                Flow {
                                    visible: modelData.tags && modelData.tags.length > 0
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginXXS

                                    Repeater {
                                        model: modelData.tags || []

                                        Rectangle {
                                            required property var modelData
                                            color: Qt.alpha(root.theme.mSecondary, 0.1)
                                            radius: root.theme.radiusS
                                            width: tagLabel.implicitWidth + root.theme.marginXS * 2
                                            height: tagLabel.implicitHeight + 2

                                            NText {
                                                id: tagLabel
                                                anchors.centerIn: parent
                                                text: modelData
                                                pointSize: root.theme.fontSizeXXS
                                                color: root.theme.mSecondary
                                            }
                                        }
                                    }
                                }

                                // Action buttons row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: root.theme.marginS

                                    NButton {
                                        visible: modelData.click && modelData.click.length > 0
                                        text: pluginApi?.tr("panel.openLink")
                                        onClicked: Qt.openUrlExternally(modelData.click)
                                    }

                                    Item { Layout.fillWidth: true }

                                    NButton {
                                        visible: !messageItem.isRead
                                        text: pluginApi?.tr("panel.markRead")
                                        onClicked: {
                                            if (main) main.markAsRead(modelData.id);
                                        }
                                    }
                                }
                            }

                            // Hover effect
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                propagateComposedEvents: true
                                onEntered: parent.color = Qt.lighter(root.theme.mSurface, 1.05)
                                onExited: parent.color = root.theme.mSurface
                                onClicked: mouse => mouse.accepted = false
                                onPressed: mouse => mouse.accepted = false
                                onReleased: mouse => mouse.accepted = false
                            }
                        }
                    }
                }
            }
        }
    }
}

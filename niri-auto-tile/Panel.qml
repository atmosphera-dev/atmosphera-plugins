pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 300 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 280 * root.theme.uiScaleRatio
    readonly property bool allowAttach: true

    anchors.fill: parent

    readonly property var mainInstance: pluginApi?.mainInstance
    readonly property bool isRunning: mainInstance?.running ?? false
    readonly property bool isEnabled: pluginApi?.pluginSettings?.enabled ?? true
    readonly property bool perWorkspace: pluginApi?.pluginSettings?.perWorkspace ?? false
    readonly property int globalMaxVisible: pluginApi?.pluginSettings?.maxVisible ?? 4

    // Current workspace detection
    property int currentWorkspaceId: -1
    property int currentMaxVisible: {
        if (perWorkspace && currentWorkspaceId > 0 && mainInstance) {
            return mainInstance.getMaxVisibleForWorkspace(currentWorkspaceId, pluginApi.settingsContext);
        }
        return globalMaxVisible;
    }

    // Query current workspace when panel becomes visible
    Component.onCompleted: queryWorkspace()
    onVisibleChanged: { if (visible) queryWorkspace(); }

    function queryWorkspace() {
        wsQueryProcess.running = true;
    }

    Process {
        id: wsQueryProcess
        command: ["niri", "msg", "-j", "focused-window"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (data && typeof data === "object" && data.workspace_id) {
                        root.currentWorkspaceId = data.workspace_id;
                    }
                } catch (e) {}
            }
        }
    }

    function selectColumns(count) {
        if (!mainInstance) return;
        if (perWorkspace && currentWorkspaceId > 0) {
            mainInstance.setWorkspaceMaxVisible(currentWorkspaceId, count, pluginApi);
        } else {
            mainInstance.setMaxVisible(count, pluginApi);
        }
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors {
                fill: parent
                margins: root.theme.marginM
            }
            spacing: root.theme.marginL

            NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM
                    clip: true

                    // ─── Header ───
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        AtmoIcon {
                            icon: "barrier-block"
                            pointSize: root.theme.fontSizeL
                            color: root.theme.mPrimary
                        }

                        NText {
                            text: pluginApi?.tr("panel.title")
                            pointSize: root.theme.fontSizeL
                            font.bold: true
                            color: root.theme.mOnSurface
                            Layout.fillWidth: true
                        }

                        NToggle {
                            checked: root.isEnabled
                            onToggled: checked => {
                                root.mainInstance?.setEnabled(checked, root.pluginApi);
                            }
                        }
                    }

                    // ─── Layout Options Grid ───
                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 2
                        rowSpacing: root.theme.marginM
                        columnSpacing: root.theme.marginM

                        Repeater {
                            model: [1, 2, 3, 4]

                            delegate: Rectangle {
                                id: layoutOption

                                required property int modelData
                                readonly property int columnCount: modelData
                                readonly property bool isSelected: columnCount === root.currentMaxVisible

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: Math.round(50 * root.theme.uiScaleRatio)

                                radius: root.theme.iRadiusM
                                color: isSelected ? Qt.alpha(root.theme.mPrimary, 0.15) : root.theme.mSurfaceVariant
                                border.color: isSelected ? root.theme.mPrimary : (optionMouse.containsMouse ? root.theme.mOutline : "transparent")
                                border.width: isSelected ? root.theme.borderM : root.theme.borderS

                                Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
                                Behavior on border.color { ColorAnimation { duration: root.theme.animationFast } }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.theme.marginS
                                    spacing: root.theme.marginS

                                    // ─── Visual column representation ───
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: root.theme.marginXXS

                                            Repeater {
                                                model: layoutOption.columnCount

                                                Rectangle {
                                                    width: {
                                                        const available = layoutOption.width - root.theme.marginS * 2 - (layoutOption.columnCount - 1) * root.theme.marginXXS;
                                                        return Math.max(Math.round(8 * root.theme.uiScaleRatio), available / layoutOption.columnCount);
                                                    }
                                                    height: layoutOption.height * 0.45
                                                    radius: root.theme.iRadiusXXXS
                                                    color: layoutOption.isSelected
                                                        ? root.theme.mPrimary
                                                        : (optionMouse.containsMouse ? Qt.alpha(root.theme.mOnSurface, 0.4) : Qt.alpha(root.theme.mOnSurface, 0.25))

                                                    Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
                                                }
                                            }
                                        }
                                    }

                                    // ─── Label ───
                                    NText {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: layoutOption.columnCount === 1
                                            ? pluginApi?.tr("panel.single")
                                            : pluginApi?.tr("panel.columns", {"count": layoutOption.columnCount})
                                        pointSize: root.theme.fontSizeS
                                        font.bold: layoutOption.isSelected
                                        color: layoutOption.isSelected ? root.theme.mPrimary : root.theme.mOnSurface
                                    }
                                }

                                MouseArea {
                                    id: optionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    onClicked: {
                                        root.selectColumns(layoutOption.columnCount);
                                    }
                                }
                            }
                        }
                    }

                    // ─── Status bar ───
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        Rectangle {
                            width: Math.round(8 * root.theme.uiScaleRatio)
                            height: Math.round(8 * root.theme.uiScaleRatio)
                            radius: Math.round(4 * root.theme.uiScaleRatio)
                            color: {
                                if (!root.isEnabled) return root.theme.mOutline;
                                if (root.isRunning) return root.theme.mPrimary;
                                return root.theme.mSecondary;
                            }
                        }

                        NText {
                            text: {
                                if (!root.isEnabled) return pluginApi?.tr("panel.status-disabled");
                                if (root.isRunning) {
                                    if (root.perWorkspace && root.currentWorkspaceId > 0) {
                                        return pluginApi?.tr("panel.status-active-ws", {"count": root.currentMaxVisible, "ws": root.currentWorkspaceId});
                                    }
                                    return pluginApi?.tr("panel.status-active", {"count": root.currentMaxVisible});
                                }
                                return pluginApi?.tr("panel.status-starting");
                            }
                            pointSize: root.theme.fontSizeS
                            color: Qt.alpha(root.theme.mOnSurface, 0.6)
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }
}

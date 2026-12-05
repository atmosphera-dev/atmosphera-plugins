pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 340 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 420 * root.theme.uiScaleRatio
    readonly property bool allowAttach: true

    anchors.fill: parent

    readonly property var mainInst: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property string currentState: mainInst?.enabled ? (mainInst?.state ?? "unconfigured") : "disabled"

    function tr(key, params) {
        return pluginApi?.tr(key, params);
    }

    function folderStateText(folder) {
        if (!mainInst) return "";
        if (folder.state === "syncing" && folder.needItems > 0) {
            return tr("panel.folder-state", { "state": mainInst.stateLabel(folder.state), "count": folder.needItems });
        }
        return mainInst.stateLabel(folder.state);
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM
                    clip: true

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        Image {
                            width: Math.round(22 * root.theme.uiScaleRatio)
                            height: Math.round(22 * root.theme.uiScaleRatio)
                            source: Qt.resolvedUrl("icon.svg")
                            sourceSize: Qt.size(width, height)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: root.theme.mPrimary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.marginXXS

                            NText {
                                text: tr("panel.title")
                                pointSize: root.theme.fontSizeL
                                font.bold: true
                                color: root.theme.mOnSurface
                            }

                            NText {
                                text: mainInst?.stateLabel(mainInst.enabled ? mainInst.state : "disabled")
                                pointSize: root.theme.fontSizeS
                                color: Qt.alpha(root.theme.mOnSurface, 0.7)
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: refreshLabel.width + Math.round(22 * root.theme.uiScaleRatio)
                            Layout.preferredHeight: Math.round(30 * root.theme.uiScaleRatio)
                            radius: root.theme.radiusM
                            color: refreshMouse.containsMouse ? Qt.darker(root.theme.mPrimary, 1.1) : root.theme.mPrimary

                            NText {
                                id: refreshLabel
                                anchors.centerIn: parent
                                text: tr("panel.refresh")
                                color: root.theme.mOnPrimary
                            }

                            MouseArea {
                                id: refreshMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mainInst?.requestPoll(true)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        Rectangle {
                            width: Math.round(((mainInst?.statusBadgeIcon(root.currentState) ?? "") !== "" ? 18 : 10) * root.theme.uiScaleRatio)
                            height: Math.round(((mainInst?.statusBadgeIcon(root.currentState) ?? "") !== "" ? 18 : 10) * root.theme.uiScaleRatio)
                            radius: width / 2
                            color: mainInst ? mainInst.statusBadgeBackground(root.currentState) : root.theme.mOutline

                            AtmoIcon {
                                anchors.centerIn: parent
                                visible: (mainInst?.statusBadgeIcon(root.currentState) ?? "") !== ""
                                icon: mainInst?.statusBadgeIcon(root.currentState) ?? ""
                                pointSize: root.theme.fontSizeXXS
                                color: mainInst ? mainInst.statusBadgeForeground(root.currentState) : root.theme.mOnSurface
                            }
                        }

                        NText {
                            text: mainInst?.statusSummary() ?? ""
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: root.theme.marginS
                        rowSpacing: root.theme.marginS

                        Repeater {
                            model: [
                                {
                                    "label": tr("panel.devices"),
                                    "value": (mainInst?.connectedDevices ?? 0) + "/" + (mainInst?.configuredDevices ?? 0)
                                },
                                {
                                    "label": tr("panel.folders"),
                                    "value": String(mainInst?.monitoredFolders ?? 0)
                                },
                                {
                                    "label": tr("panel.pending"),
                                    "value": (mainInst?.needItems ?? 0) > 0
                                        ? String(mainInst?.needItems ?? 0)
                                        : (mainInst ? mainInst.formatBytes(mainInst.needBytes) : "0 B")
                                }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: Math.round(68 * root.theme.uiScaleRatio)
                                radius: root.theme.iRadiusM
                                color: root.theme.mSurfaceVariant

                                Column {
                                    anchors.centerIn: parent
                                    spacing: root.theme.marginXS

                                    NText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.value
                                        font.bold: true
                                        pointSize: root.theme.fontSizeM
                                        color: root.theme.mOnSurface
                                    }

                                    NText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        pointSize: root.theme.fontSizeS
                                        color: Qt.alpha(root.theme.mOnSurface, 0.6)
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        NText {
                            text: tr("panel.folders")
                            font.bold: true
                            color: root.theme.mOnSurface
                        }

                        Repeater {
                            model: mainInst?.folders ?? []

                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: Math.round(46 * root.theme.uiScaleRatio)
                                radius: root.theme.iRadiusM
                                color: root.theme.mSurfaceVariant
                                border.color: Qt.alpha(mainInst?.statusColor(modelData.state) ?? root.theme.mOutline, 0.5)
                                border.width: root.theme.borderS

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: root.theme.marginS
                                    spacing: root.theme.marginS

                                    Rectangle {
                                        width: Math.round(8 * root.theme.uiScaleRatio)
                                        height: Math.round(8 * root.theme.uiScaleRatio)
                                        radius: width / 2
                                        color: mainInst?.statusColor(modelData.state) ?? root.theme.mOutline
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: root.theme.marginXXS

                                        NText {
                                            text: modelData.label
                                            font.bold: true
                                            color: root.theme.mOnSurface
                                            elide: Text.ElideRight
                                        }

                                        NText {
                                            text: root.folderStateText(modelData)
                                            pointSize: root.theme.fontSizeS
                                            color: Qt.alpha(root.theme.mOnSurface, 0.65)
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        NText {
                            text: tr("panel.no-folders")
                            visible: (mainInst?.folders?.length ?? 0) === 0
                            color: Qt.alpha(root.theme.mOnSurface, 0.6)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginXS
                        visible: !!(mainInst?.detail ?? "")

                        NText {
                            text: tr("panel.details")
                            font.bold: true
                        }

                        NText {
                            Layout.fillWidth: true
                            text: mainInst?.detail ?? ""
                            wrapMode: Text.WrapAnywhere
                            color: mainInst?.hasProblem ? root.theme.mError : Qt.alpha(root.theme.mOnSurface, 0.75)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginXS

                        NText {
                            Layout.fillWidth: true
                            text: tr("panel.last-check-info", { "value": mainInst?.formatCheckedAt(mainInst?.checkedAt ?? "") ?? "-" })
                            pointSize: root.theme.fontSizeS
                            color: Qt.alpha(root.theme.mOnSurface, 0.65)
                            wrapMode: Text.WordWrap
                        }

                        NText {
                            Layout.fillWidth: true
                            text: tr("panel.url-info", { "value": mainInst?.resolvedUrl || "-" })
                            pointSize: root.theme.fontSizeS
                            color: Qt.alpha(root.theme.mOnSurface, 0.65)
                            wrapMode: Text.WrapAnywhere
                        }

                        NText {
                            Layout.fillWidth: true
                            text: tr("panel.config-path-info", { "value": mainInst?.resolvedConfigPath || "-" })
                            pointSize: root.theme.fontSizeS
                            color: Qt.alpha(root.theme.mOnSurface, 0.65)
                            wrapMode: Text.WrapAnywhere
                        }

                        NText {
                            Layout.fillWidth: true
                            text: tr("panel.api-source-info", { "value": mainInst ? mainInst.sourceLabel(mainInst.apiKeySource) : "-" })
                            pointSize: root.theme.fontSizeS
                            color: Qt.alpha(root.theme.mOnSurface, 0.65)
                            wrapMode: Text.WordWrap
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginXS
                        visible: (mainInst?.recentErrors?.length ?? 0) > 0

                        NText {
                            text: tr("panel.recent-errors")
                            font.bold: true
                            color: root.theme.mOnSurface
                        }

                        Repeater {
                            model: mainInst?.recentErrors ?? []

                            delegate: NText {
                                required property var modelData
                                Layout.fillWidth: true
                                text: modelData.message
                                wrapMode: Text.WrapAnywhere
                                pointSize: root.theme.fontSizeS
                                color: Qt.alpha(root.theme.mOnSurface, 0.75)
                            }
                        }
                    }
                }
            }
        }
    }
}

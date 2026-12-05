pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import Quickshell

import qs.Services.UI
import qs.Widgets

import "../common"
import "../common/MonitorCommands.js" as Commands

ColumnLayout {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    required property var pluginApi
    required property var selectWallpaper
    required property var writeMonitorSetting
    anchors.fill: parent


    /***************************
    * PROPERTIES
    ***************************/
    required property string screenName
    required property FolderModel folderModel

    readonly property string currentWallpaper: Commands.record(pluginApi?.pluginSettings?.monitors, screenName)?.currentWallpaper ?? ""
    readonly property bool   monitorSpecific:  pluginApi?.pluginSettings?.monitorSpecific                ?? false


    /***************************
    * FUNCTIONS
    ***************************/

    /***************************
    * COMPONENTS
    ***************************/
    // Wallpapers folder content
    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true

        color: root.theme.mSurfaceVariant;
        radius: root.theme.radiusS;

        ColumnLayout {
            anchors.fill: parent
            visible: !root.folderModel.ready
            spacing: root.theme.marginS

            NText {
                text: root.pluginApi?.tr("panel.loading")
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                pointSize: root.theme.fontSizeL
                font.weight: Font.Bold
            }
        }

        ColumnLayout {
            anchors.fill: parent
            visible: root.folderModel.ready
            spacing: root.theme.marginS

            NGridView {
                id: gridView
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: root.theme.marginXXS

                property int columns: Math.max(1, Math.floor(availableWidth / 300));
                property int itemSize: Math.floor(availableWidth / columns)

                cellWidth: itemSize
                // For now all wallpapers are shown in a 16:9 ratio
                cellHeight: Math.floor(itemSize * (9/16))

                model: root.folderModel.ready ? root.folderModel.files : 0

                // Wallpaper
                delegate: Item {
                    id: wallpaper
                    required property string modelData
                    width: gridView.cellWidth
                    height: gridView.cellHeight

                    NImageRounded {
                        id: wallpaperImage
                        tooltipApi: root.pluginApi
                        readonly property string presentationIdentity: wallpaper.modelData
                        anchors {
                            fill: parent
                            margins: root.theme.marginXXS
                        }

                        radius: root.theme.radiusXS

                        borderWidth: {
                            if (root.currentWallpaper == wallpaper.modelData) return root.theme.borderM;
                            else return 0;
                        }
                        borderColor: root.theme.mPrimary;

                        imagePath: wallpaper.modelData
                        fallbackIcon: "alert-circle"

                        MouseArea {
                            id: mouseArea
                            anchors.fill: parent

                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true;

                            onClicked: {
                                const names = root.monitorSpecific ? [root.screenName] : Array.from(Quickshell.screens, output => output.name);
                                root.selectWallpaper(wallpaper.modelData, names, root.pluginApi);
                            }

                            onEntered: root.pluginApi?.showTooltip?.(wallpaperImage, wallpaper.modelData, { side: "auto", delayMs: 100 });
                            onExited: root.pluginApi?.hideTooltip?.(wallpaperImage, null, { immediate: true });
                        }
                    }
                }
            }

        }
    }

    ToolRow {
        pluginApi:       root.pluginApi
        screenName:      root.screenName
        randomAction: () => root.pluginApi.mainInstance.random(root.screenName, root.pluginApi)
        clearAction: () => root.pluginApi.mainInstance.clear(root.screenName, root.pluginApi)
        settingWriter: (key, value) => root.writeMonitorSetting(key, value, root.monitorSpecific ? root.screenName : "", root.pluginApi)
    }
}

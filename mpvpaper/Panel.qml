pragma ComponentBehavior: Bound
import Qt.labs.folderlistmodel
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import qs.Commons
import qs.Portals
import qs.Widgets
import qs.Portals
import qs.Services.UI

import "./common"

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    
    property var pluginApi: null
    onPluginApiChanged: pluginApi?.mainInstance?.registerRuntime(pluginApi)
    Component.onCompleted: pluginApi?.mainInstance?.registerRuntime(pluginApi)

    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    property real contentPreferredWidth: 1000 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 700 * root.theme.uiScaleRatio

    readonly property bool folderReady: wallpapersFolderModel.status === FolderListModel.Ready

    readonly property bool active: 
        pluginApi.pluginSettings.active || 
        false

    readonly property string wallpapersFolder: 
        pluginApi.pluginSettings.wallpapersFolder || 
        pluginApi.manifest.metadata.defaultSettings.wallpapersFolder || 
        "~/Pictures/Wallpapers"

    readonly property string currentWallpaper: 
        pluginApi.pluginSettings.currentWallpaper || 
        ""


    anchors.fill: parent

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors {
                fill: parent
                margins: root.theme.marginL
            }
            spacing: root.theme.marginL

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginM

                NText {
                    text: pluginApi?.tr("panel.title") || "Configure mpvpaper"
                    pointSize: root.theme.fontSizeXL
                    font.weight: Font.Bold
                    Layout.fillWidth: true
                }

                AtmoIconButton {
                    icon: "x"
                    onClicked: {
                        pluginApi.closePanel(pluginApi.panelOpenScreen);
                    }
                }
            }

            // Tool row
            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginM

                NButton {
                    tooltipApi: root.pluginApi
                    icon: "wallpaper-selector"
                    text: pluginApi?.tr("panel.buttons.folder.text") || "Folder"
                    tooltipText: pluginApi?.tr("panel.buttons.folder.tooltip") || "Choose another folder that contains your wallpapers."

                    onClicked: wallpapersFolderPicker.openFilePicker();
                }

                NButton {
                    tooltipApi: root.pluginApi
                    icon: "refresh"
                    text: pluginApi?.tr("panel.buttons.refresh.text") || "Refresh"
                    tooltipText: pluginApi?.tr("panel.buttons.refresh.tooltip") || "Refresh thumbnails, remove old ones and create new ones."

                    onClicked: pluginApi?.mainInstance.thumbRegenerate();
                }
            }

            // Wallpapers folder content
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true

                color: root.theme.mSurfaceVariant;
                radius: root.theme.iRadiusS;

                ColumnLayout {
                    anchors.fill: parent
                    visible: !root.folderReady
                    spacing: root.theme.marginS

                    NText {
                        text: pluginApi?.tr("panel.loading") || "Loading..."
                        Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                        pointSize: root.theme.fontSizeL
                        font.weight: Font.Bold
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    visible: root.folderReady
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

                        model: root.folderReady ? wallpapersFolderModel : 0

                        // Wallpaper
                        delegate: Item {
                            id: wallpaper
                            required property int index
                            width: gridView.cellWidth
                            height: gridView.cellHeight

                            readonly property var path: wallpapersFolderModel.get(index, "filePath");

                            NImageRounded {
                                id: wallpaperImage
                                tooltipApi: root.pluginApi
                                readonly property string presentationIdentity: wallpaper.path
                                anchors {
                                    fill: parent
                                    margins: root.theme.marginXXS
                                }

                                radius: root.theme.iRadiusXS

                                borderWidth: root.currentWallpaper == wallpaper.path ? root.theme.borderM : 0
                                borderColor: root.theme.mPrimary;

                                imagePath: wallpaper.path
                                fallbackIcon: "alert-circle"

                                MouseArea {
                                    id: mouseArea
                                    anchors.fill: parent

                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true;

                                    onClicked: {
                                        if(!pluginApi?.mainInstance) {
                                            Logger.d("mpvpaper", "Can't change background because pluginApi or main instance doesn't exist!");
                                            return;
                                        }

                                        pluginApi.mainInstance.setWallpaper(wallpaper.path, pluginApi);
                                    }

                                    onEntered: root.pluginApi?.showTooltip?.(wallpaperImage, wallpaper.path, { side: "auto", delayMs: 100 });
                                    onExited: root.pluginApi?.hideTooltip?.(wallpaperImage, null, { immediate: true });
                                }
                            }
                        }
                    }

                    FolderListModel {
                        id: wallpapersFolderModel
                        folder: root.pluginApi == null ? "" : "file://" + root.wallpapersFolder
                        nameFilters: ["*.mp4", "*.avi", "*.mov"]
                        showDirs: false
                    }
                }
            }

            ToolRow {
                pluginApi: root.pluginApi
                randomAction: () => root.pluginApi.mainInstance.random(root.pluginApi)
                clearAction: () => root.pluginApi.mainInstance.clear(root.pluginApi)
                playingWriter: value => {
                    root.pluginApi.mainInstance.setPreference("isPlaying", value, root.pluginApi);
                }
                muteWriter: value => {
                    root.pluginApi.mainInstance.setPreference("isMuted", value, root.pluginApi);
                }
            }
        }
    }


    PortalFilePicker {
        id: wallpapersFolderPicker
        title: pluginApi?.tr("settings.wallpapers_folder.file_picker_title") || "Choose wallpapers folder"
        initialPath: root.wallpapersFolder
        selectionMode: "folders"

        onAccepted: paths => {
            if (paths.length > 0 && pluginApi != null) {
                Logger.d("mpvpaper", "Selected the following wallpaper folder:", paths[0]);

                pluginApi.mainInstance.setPreference("wallpapersFolder", paths[0], pluginApi);
            }
        }
    }
}

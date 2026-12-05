pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

import Quickshell

import qs.Commons
import qs.Widgets
import qs.Services.UI
import qs.Portals

import "./common"
import "./panel"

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


    /***************************
    * PROPERTIES
    ***************************/
    readonly property string activeBackend:    pluginApi?.pluginSettings?.activeBackend    ?? pluginApi?.manifest?.metadata?.defaultSettings?.activeBackend ?? ""
    readonly property bool wallpaperEnabled: pluginApi?.pluginSettings?.enabled ?? false
    readonly property bool   monitorSpecific:  pluginApi?.pluginSettings?.monitorSpecific  ?? false
    readonly property string wallpapersFolder: pluginApi?.pluginSettings?.wallpapersFolder ?? pluginApi?.manifest?.metadata?.defaultSettings?.wallpapersFolder ?? ""


    /***************************
    * COMPONENTS
    ***************************/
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
                    text: root.pluginApi?.tr("panel.title")
                    pointSize: root.theme.fontSizeXL
                    font.weight: Font.Bold
                    Layout.fillWidth: true
                }

                AtmoIconButton {
                    icon: "x"
                    onClicked: root.pluginApi?.closePanel(root.pluginApi.panelOpenScreen);
                }
            }

            // Tool row
            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginM

                NButton {
                    tooltipApi: root.pluginApi
                    icon: "wallpaper-selector"
                    text:        root.pluginApi?.tr("panel.tool_row.folder.text")
                    tooltipText: root.pluginApi?.tr("panel.tool_row.folder.tooltip")

                    onClicked: wallpapersFolderPicker.openFilePicker();
                }

                NButton {
                    tooltipApi: root.pluginApi
                    icon: "refresh"
                    text:        root.pluginApi?.tr("panel.tool_row.refresh.text")
                    tooltipText: root.pluginApi?.tr("panel.tool_row.refresh.tooltip")

                    onClicked: {
                        if(root.pluginApi.mainInstance == null) {
                            Logger.e("video-wallpaper", "Main instance is null, so can't call thumbRegenerate");
                        }
                        root.pluginApi.mainInstance.thumbRegenerate();
                    }
                }

                AtmoIconButtonHot {
                    tooltipApi: root.pluginApi
                    icon: "device-desktop"
                    tooltipText: root.pluginApi?.tr("panel.tool_row.monitor_specific.tooltip")

                    hot: root.monitorSpecific

                    visible: Quickshell.screens.length > 1

                    onClicked: {
                        if (root.pluginApi == null) return
                        if (!root.pluginApi.mainInstance?.admitRuntime(root.pluginApi)) return;

                        root.pluginApi.pluginSettings.monitorSpecific = !root.monitorSpecific;
                        root.pluginApi.saveSettings();
                    }
                }

                NToggle {
                    label: root.pluginApi?.tr("panel.tool_row.enabled.label")

                    Layout.fillWidth: false

                    checked: root.wallpaperEnabled
                    onToggled: checked => {
                        if(root.pluginApi == null) return;
                        if (!root.pluginApi.mainInstance?.admitRuntime(root.pluginApi)) return;

                        root.pluginApi.pluginSettings.enabled = checked;
                        root.pluginApi.saveSettings();
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                NLabel {
                    label: `Using: ${root.activeBackend}`
                }
            }

            MonitorTabBar {
                id: tabBar
                currentIndex: tabView.currentIndex
                monitorSpecific: root.monitorSpecific
            }

            MonitorTabView {
                id: tabView
                currentIndex: tabBar.currentIndex

                PerScreenPanel {
                    required property var modelData
                    pluginApi: root.pluginApi
                    selectWallpaper: (path, names, api) => root.pluginApi?.mainInstance?.selectWallpaper(path, names, api)
                    writeMonitorSetting: (key, value, screen, api) => api?.mainInstance?.submitMonitorCommand(api, "set", key, value, screen) ?? false
                    screenName: modelData.name
                    folderModel: wallpaperFolderModel
                }
            }
        }
    }

    FolderModel {
        id: wallpaperFolderModel
        folder: root.wallpapersFolder
        filters: ["*.mp4", "*.avi", "*.mov", "*.webm", "*.gif"]
    }

    PortalFilePicker {
        id: wallpapersFolderPicker
        title: root.pluginApi?.tr("panel.file_picker.title")
        initialPath: root.wallpapersFolder
        selectionMode: "folders"

        onAccepted: paths => {
            if (paths.length > 0 && root.pluginApi != null) {
                if (!root.pluginApi.mainInstance?.admitRuntime(root.pluginApi)) return;
                Logger.d("video-wallpaper", "Selected the following wallpaper folder:", paths[0]);

                root.pluginApi.pluginSettings.wallpapersFolder = paths[0];
                root.pluginApi.saveSettings();
            }
        }
    }
}

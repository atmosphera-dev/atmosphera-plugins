pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import Quickshell.Hyprland
import Quickshell.Wayland

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // --- Mandatory Panel Properties (Injected by Noctalia) ---
    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true
    
    // Recommended dimensions adapted to the interface scale
    property real contentPreferredWidth: 840 * root.theme.uiScaleRatio
    property real contentPreferredHeight: Math.max(320 * root.theme.uiScaleRatio, (workspaceGrid.computedRows * workspaceGrid.cellHeight) + 100 * root.theme.uiScaleRatio)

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

            // --- Header ---
            RowLayout {
                Layout.fillWidth: true
                NText {
                    text: "Workspace Overview"
                    pointSize: root.theme.fontSizeXL
                    font.weight: Font.Bold
                    color: root.theme.mOnSurface
                    Layout.fillWidth: true
                }
                AtmoIconButton {
                    icon: "x"
                    onClicked: {
                        if (pluginApi) {
                            pluginApi.closePanel(pluginApi.panelOpenScreen)
                        }
                    }
                }
            }

            // --- Workspaces Area (Grid) ---
            NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true // Enable clipping to hide the overflow

                NGridView {
                    id: workspaceGrid
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                    }
                    // Widen the grid and push its internal scrollbar beyond the clipped parent edge
                    width: parent.width + (40 * root.theme.uiScaleRatio)
                    
                    anchors.topMargin: root.theme.marginM
                    anchors.bottomMargin: root.theme.marginM
                    
                    // Use parent.width (the visible area) for cells, not its own widened width
                    cellWidth: parent.width / columns
                    cellHeight: (194.002 + 13.284) * root.theme.uiScaleRatio
                    
                    // The distribution is now handled by the dynamic cellWidth relative to the visible panel
                    property int columns: Math.max(1, Math.min(count, 3))
                    property int computedRows: Math.max(1, Math.ceil(count / columns))
                    
                    leftMargin: 0
                    topMargin: Math.max(0, (height - (computedRows * cellHeight)) / 2)
                    
                    clip: true
                    
                    // Using the real Hyprland model provided by Quickshell
                    model: Hyprland.workspaces

                    // --- Workspace Component ---
                    delegate: DropArea {
                        width: workspaceGrid.cellWidth
                        height: workspaceGrid.cellHeight

                        // The "required property" tells QML: "I expect the model to send me a modelData"
                        required property var modelData 
                        
                        // Now you use it directly, without fear of being undefined
                        property int targetWorkspaceId: modelData.id

                        // Action when dropping the window in this workspace
                        onDropped: (drop) => {
                            if (drop.hasText && drop.text !== "") {
                                let windowData = JSON.parse(drop.text);
                                Logger.i("Workspace Overview", "Move window " + windowData.winId + " to workspace " + targetWorkspaceId);
                                
                                // Hyprland command via Quickshell
                                Hyprland.dispatch("movetoworkspacesilent " + targetWorkspaceId + ",address:" + windowData.winId);
                            }
                        }

                        NBox {
                            id: workspaceBg
                            width: 228.646 * root.theme.uiScaleRatio // Keep fixed width
                            height: 194.002 * root.theme.uiScaleRatio // Keep fixed height
                            anchors.centerIn: parent
                            
                            // Visual highlight if it is the active workspace or if it contains drag
                            readonly property bool isActiveWorkspace: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === modelData.id
                            
                            // Using conditional color while still being an NBox for theme consistency
                            color: isActiveWorkspace ? root.theme.mPrimary : (parent.containsDrag ? root.theme.mSurfaceVariant : root.theme.mSurface)
                            border.color: isActiveWorkspace ? root.theme.mOnPrimary : root.theme.mOutline
                            border.width: parent.containsDrag ? 4 : 0
                            opacity: parent.containsDrag ? 0.8 : 1.0

                            // MouseArea to click on the workspace and switch to it
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (targetWorkspaceId !== undefined) {
                                        Hyprland.dispatch("workspace " + targetWorkspaceId);
                                        if (pluginApi) {
                                            pluginApi.closePanel(pluginApi.panelOpenScreen);
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: root.theme.marginM / 2
                                spacing: root.theme.marginS

                                NText {
                                    text: modelData.name !== "" ? modelData.name : "Workspace " + modelData.id
                                    font.weight: Font.Bold
                                    color: workspaceBg.isActiveWorkspace ? root.theme.mOnPrimary : root.theme.mOnSurface
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                // List of active windows (Titles)
                                Column {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 20 * root.theme.uiScaleRatio
                                    spacing: 1 * root.theme.uiScaleRatio
                                    clip: true
                                    
                                    Repeater {
                                        model: modelData.toplevels || null
                                        delegate: NText {
                                            width: 199.663 * root.theme.uiScaleRatio // Precise width
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "• " + (modelData.title || "App")
                                            pointSize: 8 * root.theme.uiScaleRatio
                                            elide: Text.ElideRight
                                            color: workspaceBg.isActiveWorkspace ? root.theme.mOnPrimary : root.theme.mOnSurfaceVariant
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }

                                // Mini-monitor background (Real wallpaper or solid color)
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                                    Layout.preferredWidth: 199.663 * root.theme.uiScaleRatio
                                    Layout.preferredHeight: 112.256 * root.theme.uiScaleRatio
                                    color: Qt.rgba(0, 0, 0, 0.4)
                                    border.color: parent.parent.isActiveWorkspace ? root.theme.mOnPrimary : root.theme.mOutline
                                    border.width: 2 * root.theme.uiScaleRatio
                                    radius: root.theme.radiusS
                                    clip: true

                                    // Wallpaper, through the shared image owner
                                    NImage {
                                        anchors.fill: parent
                                        source: root.pluginApi?.wallpaper?.current(modelData.monitor.name) ?? ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: source != ""
                                        opacity: 0.8
                                    }
                                    
                                    // Actual dimensions and positions come from the workspace monitor.
                                    // Use monitor scale to convert from physical to logical pixels.
                                    property var wsMonitor: modelData.monitor || null
                                    property real monitorX: wsMonitor ? wsMonitor.x : 0
                                    property real monitorY: wsMonitor ? wsMonitor.y : 0
                                    property real monitorScale: wsMonitor && wsMonitor.scale > 0 ? wsMonitor.scale : 1.0
                                    property real monitorW: (wsMonitor && wsMonitor.width > 0 ? wsMonitor.width : 1920) / monitorScale
                                    property real monitorH: (wsMonitor && wsMonitor.height > 0 ? wsMonitor.height : 1080) / monitorScale
                                    property real scaleX: width / monitorW
                                    property real scaleY: height / monitorH

                                    Repeater {
                                        model: modelData.toplevels || null
                                        delegate: Rectangle {
                                            // Using 'required property var modelData' forces QML to get the modelData from the internal Repeater
                                            // escaping the scope shadowing generated by the external GridView.
                                            required property var modelData
                                            
                                            // Geometric information comes from the lastIpcObject associated with the window (inner modelData)
                                            property var ipcObj: modelData.lastIpcObject || null
                                            property real winX: ipcObj && ipcObj.at ? ipcObj.at[0] : 0
                                            property real winY: ipcObj && ipcObj.at ? ipcObj.at[1] : 0
                                            property real winW: ipcObj && ipcObj.size ? ipcObj.size[0] : 0
                                            property real winH: ipcObj && ipcObj.size ? ipcObj.size[1] : 0
                                            
                                            // Position relative to the monitor
                                            x: (winX - parent.monitorX) * parent.scaleX
                                            y: (winY - parent.monitorY) * parent.scaleY
                                            width: Math.max(2, winW * parent.scaleX)
                                            height: Math.max(2, winH * parent.scaleY)
                                            
                                            // Ignore unmapped (hidden) windows
                                            visible: modelData.mapped !== undefined ? modelData.mapped : (ipcObj !== null && ipcObj.mapped !== undefined ? ipcObj.mapped : true)
                                            
                                            color: root.theme.mPrimary
                                            border.color: root.theme.mSurface
                                            border.width: Math.max(1, 1 * root.theme.uiScaleRatio)
                                            radius: 2 * root.theme.uiScaleRatio
                                            clip: true
                                            
                                            ScreencopyView {
                                                anchors.fill: parent
                                                captureSource: modelData.wayland
                                                live: true
                                                paintCursor: true
                                                
                                                // Optimization: Only capture at the resolution we are displaying
                                                constraintSize: Qt.size(parent.width, parent.height)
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
    }
}

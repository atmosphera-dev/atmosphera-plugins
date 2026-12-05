pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Widgets
import Quickshell.Io
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    property real contentPreferredWidth: 600 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 400 * root.theme.uiScaleRatio

    property bool playlistViewActive: false 

    readonly property bool shuffleState: settingsConsumer?.shuffleState ?? false

    anchors.fill: parent

    property string playlistSelectionId: ""

    readonly property var searchResults: settingsConsumer?.searchResults ?? []
    readonly property var playlistResults: settingsConsumer?.playlistResults ?? []

    Component.onCompleted: {
        settingsConsumer?.readShuffle(pluginApi)
    }

    function shufflePlayback() {
        settingsConsumer?.shufflePlayback(pluginApi)
    }

    function sendPlayRequest(data) {
        settingsConsumer?.play(data, pluginApi)
    }

    Timer {
        id: searchDebounce
        interval: 300
        repeat: false
        onTriggered: searchForQuery(searchField.text)
    }


    function searchForQuery(query) {
        settingsConsumer?.search(query, pluginApi)
    }

    onPlaylistViewActiveChanged: {
        if (playlistViewActive) {
            settingsConsumer?.playlists(pluginApi)
        }
    }

    // Legacy playlistSelectionId has no UI producer; its old handler referenced
    // an undeclared process. Actual playlist rows use sendPlayRequest below.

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

            NText {
                text: root.pluginApi?.tr("panel.title") || ""
                pointSize: root.theme.fontSizeL
                font.weight: Font.Bold
                color: root.theme.mOnSurface
            }
            ColumnLayout {
                Layout.fillWidth: true
                AuthorizationStatus {
                    Layout.fillWidth: true
                    status: root.settingsConsumer?.status ?? "not-authorized"
                    translate: key => root.pluginApi?.tr(key) || ""
                }
                NText {
                    Layout.fillWidth: true
                    text: root.pluginApi?.tr("authorization.runtime-guidance") || ""
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    NButton {
                        objectName: "spotify-authorize"
                        text: root.pluginApi?.tr("authorization.authorize") || ""
                        enabled: root.settingsConsumer !== null && !root.settingsConsumer.busy
                        onClicked: root.settingsConsumer?.authorize(root.pluginApi)
                    }
                    NButton {
                        objectName: "spotify-devices"
                        text: root.pluginApi?.tr("settings.devicelist_btn") || ""
                        enabled: root.settingsConsumer !== null && !root.settingsConsumer.busy
                        onClicked: root.settingsConsumer?.devices(root.pluginApi)
                    }
                }
                NText {
                    Layout.fillWidth: true
                    text: root.settingsConsumer?.availableDevices || ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                }
            }
            // Header
            RowLayout {
                    spacing: root.theme.marginL
                    
                Rectangle {
                width: 90
                    height: 30
                    color: !(root.playlistViewActive) ? root.theme.mPrimary : searchArea.containsMouse ? root.theme.mHover : root.theme.mSurfaceVariant 
                    radius: root.theme.radiusS

                    RowLayout {
                        anchors {
                            fill: parent
                            margins: root.theme.marginS
                        }
                        spacing: root.theme.marginS
                        
                        AtmoIcon {
                            Layout.alignment: Qt.AlignVCenter
                            icon: "search"
                            color: searchArea.containsMouse ? root.theme.mSurfaceVariant : !(root.playlistViewActive) ? root.theme.mSurfaceVariant : root.theme.mOnSurface
                        }
                            
                        NText {
                            pointSize: root.theme.fontSizeM
                            text: pluginApi?.tr("panel.search")
                            color: searchArea.containsMouse ? root.theme.mSurfaceVariant : !(root.playlistViewActive) ? root.theme.mSurfaceVariant : root.theme.mOnSurface
                        }
                    }

                    MouseArea {
                        id: searchArea
                        anchors.fill: parent    
                        hoverEnabled: true
                        onClicked: {
                            root.playlistViewActive = false
                        }
                    }
                }

                Rectangle {
                    width: 110
                    height: 30
                    color: root.playlistViewActive ? root.theme.mPrimary : playlistArea.containsMouse ? root.theme.mHover : root.theme.mSurfaceVariant 
                    radius: root.theme.radiusS

                    RowLayout {
                        anchors {
                            fill: parent
                            margins: root.theme.marginS
                        }
                        spacing: root.theme.marginS
                            
                        AtmoIcon {
                            Layout.alignment: Qt.AlignVCenter
                            icon: "playlist"
                            color: playlistArea.containsMouse ? root.theme.mSurfaceVariant : root.playlistViewActive ? root.theme.mSurfaceVariant : root.theme.mOnSurface
                        }
                            
                        NText {
                            pointSize: root.theme.fontSizeM
                            text: pluginApi?.tr("panel.playlist")
                            color: playlistArea.containsMouse ? root.theme.mSurfaceVariant : root.playlistViewActive ? root.theme.mSurfaceVariant : root.theme.mOnSurface

                        }
                    }

                    MouseArea {
                        id: playlistArea
                        anchors.fill: parent    
                        hoverEnabled: true
                        onClicked: {
                            root.playlistViewActive = true
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                NText { text: pluginApi?.tr("panel.shuffle") }

                NToggle {
                    checked: root.shuffleState
                    MouseArea {
                        anchors.fill: parent
                        onClicked: shufflePlayback()
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
            
            // Content
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusL

                visible: !playlistViewActive

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: root.theme.marginM
                    }
                    spacing: root.theme.marginM

                    NTextInput {
                        id: searchField
                        tooltipApi: root.pluginApi
                        Layout.fillWidth: true
                        placeholderText: pluginApi?.tr("panel.search_placeholder")

                        onTextChanged: searchDebounce.restart()
                    }

                    ColumnLayout {
                        visible: searchResults.length === 0
                        anchors {
                            fill: parent
                            margins: root.theme.marginM
                        }
                        spacing: root.theme.marginL

                        Item {
                            height: 50
                        }

                        AtmoIcon {
                            Layout.alignment: Qt.AlignHCenter
                            icon: "search"
                            pointSize: root.theme.fontSizeXXL * 2
                            
                        }

                        NText {
                            Layout.alignment: Qt.AlignHCenter
                            text: pluginApi?.tr("panel.search")
                            pointSize: root.theme.fontSizeL
                            font.weight: Font.Medium
                            color: root.theme.mPrimary
                        }

                        NText {
                            Layout.alignment: Qt.AlignHCenter
                            text: pluginApi?.tr("panel.search_hint")
                            pointSize: root.theme.fontSizeM
                            color: root.theme.mOnSurfaceVariant
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                    }

                    ListView {
                        id: searchResultsView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: searchResults
                        clip: true
                        visible: searchResults.length != 0

                        property int selectedIndex: -1

                        delegate: Rectangle {
                            required property int index
                            required property var modelData
                            width: searchResultsView.width
                            height: 40
                            color: searchResultsView.selectedIndex === index ? root.theme.mPrimary : hovering ? root.theme.mHover : root.theme.mSurfaceVariant
                            radius: root.theme.radiusS

                            property bool hovering: false

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: root.theme.marginM

                                AtmoIcon {
                                	icon: (modelData.type === "track")
                                		? "music"
                                		: (modelData.type === "album")
                                		? "disc"
                                		: "playlist"
                                }

                                NText {
                                    text: modelData.name
                                }

                                Item { Layout.fillWidth: true }

                                NText {
                                    text: (modelData.artists) ? modelData.artists[0].name : modelData.owner.display_name
                                    
                                }
                            }

                            MouseArea {
                                anchors.fill: parent    
                                hoverEnabled: true
                                onClicked: {
                                    searchResultsView.selectedIndex = index
                                    sendPlayRequest(modelData)
                                }
                                onEntered: hovering = true
                                onExited: hovering = false
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusL

                visible: playlistViewActive

                ListView {
                    id: playlistList
                    anchors.fill: parent
                    model: playlistResults
                    clip: true

                    property int selectedIndex: -1

                    delegate: Rectangle {
                        required property int index
                        required property var modelData
                        width: playlistList.width
                        height: 40
                        color: playlistList.selectedIndex === index ? root.theme.mPrimary : hovering ? root.theme.mHover : root.theme.mSurfaceVariant
                        radius: root.theme.radiusS

                        property bool hovering: false

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM

                            NText {
                                text: modelData.name
                            }
                        }

                        MouseArea {
                            anchors.fill: parent    
                            hoverEnabled: true
                            onClicked: {
                                playlistList.selectedIndex = index
                                sendPlayRequest(modelData)
                            }
                            onEntered: hovering = true
                            onExited: hovering = false
                        }
                    }
                }
            }
        }
    }
}

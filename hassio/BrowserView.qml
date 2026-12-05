pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var pluginApi: null
    property var main: null

    property var _allEntities: []
    property string _searchText: ""
    property bool _loading: false
    property int _pinVersion: 0
    property int _requestId: 0
    property bool _requested: false
    property bool _constructed: false

    function _invalidate() {
        if (!_constructed) return;
        _requestId++;
        _allEntities = [];
        _filteredModel.clear();
        _loading = false;
    }

    onMainChanged: {
        _invalidate();
        if (_constructed) _fetchAll();
    }

    Connections {
        target: root.main
        function onSourceChanged() { root._invalidate(); }
        function onAuthenticatedChanged() {
            if (root.main?.authenticated) root._fetchAll();
            else root._invalidate();
        }
    }

    Component.onCompleted: _constructed = true

    clip: true

    function load() {
        searchInput.text = "";
        root._searchText = "";
        _requested = true;
        _invalidate();
        _fetchAll();
    }

    function _isPinned(entity_id) {
        const pinned = pluginApi?.pluginSettings?.entities ?? [];
        return pinned.includes(entity_id);
    }

    function _togglePin(entity_id) {
        let pinned = pluginApi?.pluginSettings?.entities ?? [];
        pinned = [...pinned];
        const idx = pinned.indexOf(entity_id);
        if (idx >= 0) {
            pinned.splice(idx, 1);
        } else {
            pinned.push(entity_id);
        }
        pluginApi.pluginSettings.entities = pinned;
        pluginApi.saveSettings();
        root._pinVersion++;
    }

    ListModel {
        id: _filteredModel
    }

    function _refilter() {
        const q = root._searchText.toLowerCase();
        const source = root._allEntities;

        _filteredModel.clear();

        for (const e of source) {
            if (!q || e.entity_id.toLowerCase().includes(q) || e.friendly_name.toLowerCase().includes(q)) {
                _filteredModel.append(e);
            }
        }
    }

    function _fetchAll() {
        if (!_requested || !root.main?.authenticated) return;
        const owner = root.main;
        const request = ++root._requestId;
        root._loading = true;
        owner.getAllStates(function (results) {
            if (root.main !== owner || root._requestId !== request) return;
            root._allEntities = results;
            root._refilter();
            root._loading = false;
        });
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.theme.marginM

        NTextInput {
            id: searchInput
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            label: pluginApi?.tr("browser.search_label")
            placeholderText: pluginApi?.tr("browser.search_placeholder")
            onTextChanged: {
                root._searchText = text;
                root._refilter();
            }
        }

        // Loading state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root._loading

            ColumnLayout {
                anchors.centerIn: parent
                spacing: root.theme.marginM

                AtmoIcon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: "loader"
                    color: root.theme.mOnSurfaceVariant

                    RotationAnimation on rotation {
                        running: root._loading
                        loops: Animation.Infinite
                        from: 0
                        to: 360
                        duration: 1000
                    }
                }

                NText {
                    Layout.alignment: Qt.AlignHCenter
                    text: pluginApi?.tr("browser.loading")
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeM
                }
            }
        }

        // Entity list
        NScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root._loading
            clip: true

            ListView {
                width: parent.width
                height: parent.height
                clip: true

                model: _filteredModel
                spacing: root.theme.marginS

                delegate: Rectangle {
                    required property var model
                    id: entityRow
                    width: ListView.view.width
                    height: Math.round(56 * root.theme.uiScaleRatio)
                    color: root.theme.mSurfaceVariant
                    radius: root.theme.radiusM

                    readonly property bool pinned: {
                        root._pinVersion;
                        return root._isPinned(model.entity_id);
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            margins: root.theme.marginM
                        }
                        spacing: root.theme.marginM

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.marginXXS

                            NText {
                                text: model.friendly_name
                                color: root.theme.mOnSurface
                                pointSize: root.theme.fontSizeM
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            NText {
                                text: model.entity_id
                                color: root.theme.mOnSurfaceVariant
                                pointSize: root.theme.fontSizeS
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        AtmoIconButton {
                            icon: entityRow.pinned ? "pin-filled" : "pin"
                            color: entityRow.pinned ? root.theme.mTertiary : root.theme.mOutline

                            onClicked: root._togglePin(model.entity_id)
                        }
                    }
                }
            }
        }
    }
}

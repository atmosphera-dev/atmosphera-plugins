pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import qs.Portals
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    property ShellScreen screen
    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true
    readonly property var cfg: pluginApi?.pluginSettings || ({})
    readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    property var _panelClient: null
    readonly property var _panelToken: ({})
    property bool _constructed: false
    property bool _logsRequested: true
    function feedbackForPanel() {
        const api = pluginApi
        return request => api?.showToast?.(root, request)
    }
    function syncPanelDemand() {
        if (!_constructed) return;
        if (_panelClient && (_panelClient !== main || !visible)) {
            _panelClient.unregisterPanel(_panelToken);
            _panelClient = null;
        }
        if (main && visible) {
            main.registerPanel(_panelToken, _logsRequested);
            _panelClient = main;
        }
    }
    onMainChanged: syncPanelDemand()
    onVisibleChanged: syncPanelDemand()
    readonly property var configList: main?.configList ?? []
    readonly property var sessionList: main?.sessionList ?? []
    property real contentPreferredWidth: Math.round(400 * root.theme.uiScaleRatio)
    property real contentPreferredHeight: Math.min(600, mainColumn.implicitHeight + root.theme.marginL * 2)

    property bool showImport: false
    property bool showLogs: false
    property string importFilePath: ""
    property string importName: ""
    property bool importPersistent: cfg.defaultPersistent ?? defaults.defaultPersistent ?? true

    Component.onCompleted: {
        _constructed = true
        syncPanelDemand()
        if (main) {
            main.refreshFull()
        }
    }

    Component.onDestruction: {
        if (_panelClient) _panelClient.unregisterPanel(_panelToken)
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            id: mainColumn
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            // --- Header ---
            NBox {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(header.implicitHeight + root.theme.marginM * 2 + 1)

                ColumnLayout {
                    id: header
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginS

                        OpenVpnIcon {
                            theme: root.theme
                            Layout.alignment: Qt.AlignVCenter
                            pointSize: root.theme.fontSizeXXL
                            applyUiScale: false
                            color: root.theme.mPrimary
                        }

                        NLabel {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            label: pluginApi?.tr("panel.title")
                        }

                        AtmoIconButton {
                            tooltipApi: root.pluginApi
                            Layout.alignment: Qt.AlignVCenter
                            icon: "plus"
                            tooltipText: pluginApi?.tr("panel.importConfig")
                            baseSize: root.theme.baseWidgetSize * 0.8
                            enabled: true
                            onClicked: root.showImport = !root.showImport
                        }

                        AtmoIconButton {
                            tooltipApi: root.pluginApi
                            Layout.alignment: Qt.AlignVCenter
                            icon: "file-text"
                            tooltipText: pluginApi?.tr("panel.logs")
                            baseSize: root.theme.baseWidgetSize * 0.8
                            colorBg: root.showLogs ? Qt.alpha(root.theme.mPrimary, 0.2) : "transparent"
                            onClicked: {
                                root.showLogs = !root.showLogs
                                root._logsRequested = root.showLogs
                                root.syncPanelDemand()
                            }
                        }

                        AtmoIconButton {
                            tooltipApi: root.pluginApi
                            Layout.alignment: Qt.AlignVCenter
                            icon: "refresh"
                            tooltipText: pluginApi?.tr("panel.refresh")
                            baseSize: root.theme.baseWidgetSize * 0.8
                            enabled: true
                            onClicked: {
                                if (main) main.refresh()
                            }
                        }

                        AtmoIconButton {
                            tooltipApi: root.pluginApi
                            Layout.alignment: Qt.AlignVCenter
                            icon: "close"
                            tooltipText: pluginApi?.tr("panel.close")
                            baseSize: root.theme.baseWidgetSize * 0.8
                            onClicked: pluginApi.closePanel(pluginApi.panelOpenScreen)
                        }
                    }
                }
            }

            // --- Import Section ---
            NBox {
                Layout.fillWidth: true
                visible: root.showImport
                Layout.preferredHeight: Math.round(importColumn.implicitHeight + root.theme.marginM * 2 + 1)

                ColumnLayout {
                    id: importColumn
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM

                    NLabel {
                        label: pluginApi?.tr("import.title")
                        Layout.fillWidth: true
                    }

                    NTextInput {
                        id: importNameInput
                        tooltipApi: root.pluginApi
                        Layout.fillWidth: true
                        label: pluginApi?.tr("import.nameLabel")
                        placeholderText: pluginApi?.tr("import.namePlaceholder")
                        text: ""
                        onTextChanged: root.importName = text
                    }

                    NTextInputButton {
                        id: importFileInput
                        tooltipApi: root.pluginApi
                        Layout.fillWidth: true
                        label: pluginApi?.tr("import.fileLabel")
                        placeholderText: pluginApi?.tr("import.filePlaceholder")
                        text: ""
                        buttonIcon: "filepicker-folder"
                        buttonTooltip: pluginApi?.tr("tooltip.browse")
                        onInputTextChanged: (text) => root.importFilePath = text
                        onButtonClicked: filePicker.open()
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        NText {
                            text: pluginApi?.tr("import.persistent")
                            pointSize: root.theme.fontSizeS
                            color: root.theme.mOnSurface
                            Layout.fillWidth: true
                        }

                        NToggle {
                            checked: root.importPersistent
                            onToggled: root.importPersistent = checked
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        NButton {
                            text: pluginApi?.tr("import.importBtn")
                            icon: "plus"
                            enabled: root.importFilePath.trim() !== "" && root.importName.trim() !== ""
                            onClicked: {
                                if (root.main) root.main.importConfig(root.importFilePath.trim(), root.importName.trim(), root.importPersistent, root.feedbackForPanel())
                                root.showImport = false
                                root.importFilePath = ""
                                root.importName = ""
                                importNameInput.text = ""
                                importFileInput.text = ""
                                root.importPersistent = cfg.defaultPersistent ?? defaults.defaultPersistent ?? true
                            }
                        }

                        NButton {
                            text: pluginApi?.tr("import.cancel")
                            outlined: true
                            onClicked: {
                                root.showImport = false
                                root.importFilePath = ""
                                root.importName = ""
                                importNameInput.text = ""
                                importFileInput.text = ""
                                root.importPersistent = cfg.defaultPersistent ?? defaults.defaultPersistent ?? true
                            }
                        }
                    }
                }
            }

            // --- Main content ---
            NScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                horizontalPolicy: ScrollBar.AlwaysOff
                verticalPolicy: ScrollBar.AsNeeded
                reserveScrollbarSpace: false

                ColumnLayout {
                    anchors.fill: parent
                    spacing: root.theme.marginM

                    // --- Connected section ---
                    NBox {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(activeColumn.implicitHeight + root.theme.marginXL)
                        visible: root.sessionList.length > 0

                        ColumnLayout {
                            id: activeColumn
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM
                            spacing: root.theme.marginM

                            NLabel {
                                label: pluginApi?.tr("status.connected")
                                Layout.fillWidth: true
                                Layout.leftMargin: root.theme.marginS
                            }

                            Repeater {
                                model: root.sessionList

                                VpnListItem {
                                    required property var modelData
                                    pluginApi: root.pluginApi
                                    name: modelData.name
                                    configPath: modelData.configPath
                                    sessionPath: modelData.sessionPath
                                    isConnected: true
                                    isLoading: main?.isPending(modelData.sessionPath) ?? false
                                    isPersistent: main?.configDetails[modelData.configPath]?.persistent ?? false
                                    isPaused: modelData.isPaused ?? false
                                    stats: main && main.sessionStats ? main.sessionStats[modelData.sessionPath] ?? null : null
                                    onButtonClicked: {
                                        if (!root.main) return
                                        root.main.disconnectFrom(modelData.sessionPath, root.feedbackForPanel())
                                    }
                                    onRenameRequested: (path, newName) => {
                                        if (!root.main) return
                                        root.main.renameConfig(path, newName, root.feedbackForPanel())
                                    }
                                    onDeleteRequested: (path) => {
                                        if (!root.main) return
                                        root.main.deleteConfig(path, root.feedbackForPanel())
                                    }
                                    onRestartRequested: (sessionPath) => {
                                        if (!root.main) return
                                        root.main.restartSession(sessionPath, root.feedbackForPanel())
                                    }
                                }
                            }
                        }
                    }

                    // --- Disconnected section ---
                    NBox {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(inactiveColumn.implicitHeight + root.theme.marginXL)
                        visible: {
                            let count = 0
                            for (const c of root.configList) {
                                if (!main?.isSessionActive(c.path))
                                    count++
                            }
                            return count > 0
                        }

                        ColumnLayout {
                            id: inactiveColumn
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM
                            spacing: root.theme.marginM

                            NLabel {
                                label: pluginApi?.tr("status.disconnected")
                                Layout.fillWidth: true
                                Layout.leftMargin: root.theme.marginS
                            }

                            Repeater {
                                model: {
                                    const inactive = []
                                    for (const c of root.configList) {
                                        if (!main?.isSessionActive(c.path))
                                            inactive.push(c)
                                    }
                                    return inactive
                                }

                                VpnListItem {
                                    required property var modelData
                                    pluginApi: root.pluginApi
                                    name: modelData.name
                                    configPath: modelData.path
                                    sessionPath: ""
                                    isConnected: false
                                    isLoading: main?.isPending(modelData.path) ?? false
                                    isPersistent: main?.configDetails[modelData.path]?.persistent ?? false
                                    details: main?.configDump[modelData.path] ?? null
                                    onButtonClicked: {
                                        if (!root.main) return
                                        root.main.connectTo(modelData.path, root.feedbackForPanel())
                                    }
                                    onRenameRequested: (path, newName) => {
                                        if (!root.main) return
                                        root.main.renameConfig(path, newName, root.feedbackForPanel())
                                    }
                                    onDeleteRequested: (path) => {
                                        if (!root.main) return
                                        root.main.deleteConfig(path, root.feedbackForPanel())
                                    }
                                    onShowDetailsRequested: (path) => {
                                        if (!main) return
                                        main.loadConfigDetails(path)
                                    }
                                }
                            }
                        }
                    }

                    // --- Empty state ---
                    NBox {
                        visible: root.configList.length < 1
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(emptyColumn.implicitHeight + root.theme.marginM * 2 + 1)

                        ColumnLayout {
                            id: emptyColumn
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM
                            spacing: root.theme.marginL

                            Item { Layout.fillHeight: true }

                            OpenVpnIcon {
                                theme: root.theme
                                pointSize: root.theme.fontSizeXXL
                                applyUiScale: false
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.noConfigs")
                                pointSize: root.theme.fontSizeL
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NText {
                                text: pluginApi?.tr("panel.clickToImport")
                                pointSize: root.theme.fontSizeS
                                color: root.theme.mOnSurfaceVariant
                                Layout.alignment: Qt.AlignHCenter
                            }

                            NButton {
                                text: pluginApi?.tr("panel.refresh")
                                icon: "refresh"
                                Layout.alignment: Qt.AlignHCenter
                                onClicked: {
                                    if (main) main.refresh()
                                }
                            }

                            Item { Layout.fillHeight: true }
                        }
                    }

                    // --- Logs section ---
                    NBox {
                        visible: root.showLogs
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(logsColumn.implicitHeight + root.theme.marginM * 2 + 1)

                        ColumnLayout {
                            id: logsColumn
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM
                            spacing: root.theme.marginS

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.theme.marginS

                                AtmoIcon {
                                    icon: "file-text"
                                    pointSize: root.theme.fontSizeM
                                    color: root.theme.mOnSurfaceVariant
                                }

                                NText {
                                    text: pluginApi?.tr("panel.logs")
                                    pointSize: root.theme.fontSizeS
                                    font.weight: root.theme.fontWeightMedium
                                    color: root.theme.mOnSurface
                                }

                                NBox { Layout.fillWidth: true }

                                NText {
                                    text: (main?.sessionLogs?.length ?? 0) + " " + pluginApi?.tr("panel.lines")
                                    pointSize: root.theme.fontSizeXXS
                                    color: root.theme.mOnSurfaceVariant
                                }

                                AtmoIconButton {
                                    tooltipApi: root.pluginApi
                                    icon: "trash"
                                    tooltipText: pluginApi?.tr("panel.clearLogs")
                                    baseSize: root.theme.baseWidgetSize * 0.6
                                    onClicked: {
                                        if (main) main.clearLogs()
                                    }
                                }
                            }

                            NScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredHeight: 200
                                horizontalPolicy: ScrollBar.AlwaysOff
                                verticalPolicy: ScrollBar.AsNeeded
                                reserveScrollbarSpace: false

                                Column {
                                    width: parent.width
                                    spacing: root.theme.marginXS

                                    Repeater {
                                        model: main?.sessionLogs ?? []

                                        delegate: NText {
                                            required property var modelData
                                            width: parent ? parent.width : 0
                                            text: modelData.raw
                                            pointSize: root.theme.fontSizeXXS
                                            color: _logColor(modelData.raw)
                                            wrapMode: Text.Wrap
                                            font.family: "monospace"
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

    function _logColor(raw) {
        if (raw.match(/ERR|ERROR|FAIL|FATAL/i)) return root.theme.mError
        if (raw.match(/WARN/i)) return root.theme.mSurfaceVariant
        if (raw.match(/INIT|SUCCESS|CONNECTED/i)) return root.theme.mPrimary
        return root.theme.mOnSurfaceVariant
    }

    Connections {
        target: root
        function onImportFilePathChanged() {
            if (importFileInput) importFileInput.text = root.importFilePath
        }
        function onImportNameChanged() {
            if (importNameInput) importNameInput.text = root.importName
        }
    }

    PortalFilePicker {
        id: filePicker
        title: pluginApi?.tr("import.title")
        selectionMode: "files"
        nameFilters: ["*.ovpn", "*.conf"]
        initialPath: Quickshell.env("HOME") || "/home"
        onAccepted: (paths) => {
            if (paths.length > 0) {
                root.importFilePath = paths[0]
                if (root.importName.trim() === "") {
                    const fileName = paths[0].split("/").pop()
                    const baseName = fileName.replace(/\.(ovpn|conf)$/, "")
                    root.importName = baseName
                    importNameInput.text = baseName
                }
            }
        }
    }
}

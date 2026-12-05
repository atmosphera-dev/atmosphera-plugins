import QtQuick
import QtQuick.Controls
import Quickshell.Wayland
import Quickshell.Io
import QtQuick.Layouts
import Quickshell
import qs.Services.Keyboard
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // Plugin API (injected by PluginPanelSlot)
    property var pluginApi: null

    // Screen context - store reference for child components
    property var currentScreen: screen

    // Track currently open ToDo context menu

    // Refresh clipboard list and load notecards when panel becomes visible
    // Save notecards when panel is closed
    onVisibleChanged: {
        if (visible) {
            pluginApi?.mainInstance?.refreshOnPanelOpen();
            pluginApi?.mainInstance?.loadNoteCards();
        } else {
            // Sync all local changes from notecards before saving
            if (noteCardsPanel && noteCardsPanel.children[0] && noteCardsPanel.children[0].syncAllChanges) {
                noteCardsPanel.children[0].syncAllChanges();
            }
            pluginApi?.mainInstance?.saveNoteCards();
        }
    }

    // SmartPanel properties (required for panel behavior)
    readonly property var geometryPlaceholder: mainContainer
    readonly property bool allowAttach: true

    // Panel dimensions - fullscreen transparent container
    property real contentPreferredWidth: (pluginApi?.settingsView?.fullscreenMode ?? false)
        ? (screen?.width ?? 1920)
        : (pluginApi?.settingsView?.panelWidth ?? 1450) * root.theme.uiScaleRatio
    property var contentPreferredHeight: {
        if (pluginApi?.settingsView?.fullscreenMode ?? false) return screen?.height ?? 900;
        var h = pluginApi?.settingsView?.panelHeight ?? 0;
        return h > 0 ? h * root.theme.uiScaleRatio : undefined;
    }

    // SmartPanel background color - transparent when hidePanelBackground is enabled
    property color panelBackgroundColor: (pluginApi?.settingsView?.hidePanelBackground ?? false)
        ? "transparent"
        : ((root.theme) ? root.theme.mSurface : "#222222")

    // Keyboard navigation
    property int selectedIndex: 0

    // Filtering
    property string filterType: ""
    property string searchText: ""

    // Reset selection when filter changes
    onFilterTypeChanged: selectedIndex = 0
    onSearchTextChanged: selectedIndex = 0

    // Filtered items (uses shared getItemType from Main.qml)
    readonly property var filteredItems: {
        let items = pluginApi?.mainInstance?.items || [];
        if (!filterType && !searchText)
            return items;

        return items.filter(item => {
            if (filterType) {
                const itemType = pluginApi?.mainInstance?.getItemType(item) || "Text";
                if (itemType !== filterType)
                    return false;
            }
            if (searchText) {
                const preview = item.preview || "";
                if (!preview.toLowerCase().includes(searchText.toLowerCase()))
                    return false;
            }
            return true;
        });
    }

    Keys.onLeftPressed: {
        if (listView.count > 0) {
            selectedIndex = Math.max(0, selectedIndex - 1);
            listView.positionViewAtIndex(selectedIndex, ListView.Contain);
        }
    }

    Keys.onRightPressed: {
        if (listView.count > 0) {
            selectedIndex = Math.min(listView.count - 1, selectedIndex + 1);
            listView.positionViewAtIndex(selectedIndex, ListView.Contain);
        }
    }

    Keys.onReturnPressed: {
        if (listView.count > 0 && selectedIndex >= 0 && selectedIndex < listView.count) {
            const item = root.filteredItems[selectedIndex];
            if (item) {
                pluginApi?.mainInstance?.copyToClipboard(item.id);
                if (pluginApi) {
                    pluginApi.closePanel(screen);
                }
            }
        }
    }

    Keys.onEscapePressed: {
        if (pluginApi) {
            pluginApi.closePanel(screen);
        }
    }

    Keys.onDeletePressed: {
        if (listView.count > 0 && selectedIndex >= 0 && selectedIndex < listView.count) {
            const item = root.filteredItems[selectedIndex];
            if (item) {
                pluginApi?.mainInstance?.deleteById(item.id);
                if (selectedIndex >= listView.count - 1) {
                    selectedIndex = Math.max(0, listView.count - 2);
                }
            }
        }
    }

    Keys.onDigit1Pressed: filterType = ""
    Keys.onDigit2Pressed: filterType = "Text"
    Keys.onDigit3Pressed: filterType = "Image"
    Keys.onDigit4Pressed: filterType = "Color"
    Keys.onDigit5Pressed: filterType = "Link"
    Keys.onDigit6Pressed: filterType = "Code"
    Keys.onDigit7Pressed: filterType = "Emoji"
    Keys.onDigit8Pressed: filterType = "File"

    // Main container - transparent fullscreen
    Item {
        id: mainContainer
        anchors.fill: parent

        // Click-to-close backdrop — only active when panel background is hidden
        MouseArea {
            anchors.fill: parent
            z: -1
            enabled: pluginApi?.settingsView?.hidePanelBackground ?? false
            onClicked: {
                if (root.pluginApi)
                    root.pluginApi.closePanel(screen);
            }
        }

        AtmoIconButton {
            tooltipApi: root.pluginApi
            visible: pluginApi?.settingsView?.showCloseButton ?? false
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: root.theme.marginM
            z: 10
            icon: "x"
            tooltipText: pluginApi?.tr("panel.close")
            colorBg: (root.theme) ? root.theme.mSurfaceVariant : "#444444"
            colorBgHover: (root.theme) ? root.theme.mError : "#CC0000"
            colorFg: (root.theme) ? root.theme.mOnSurface : "#FFFFFF"
            colorFgHover: (root.theme) ? root.theme.mOnError : "#FFFFFF"
            onClicked: {
                if (root.pluginApi) {
                    root.pluginApi.closePanel(screen);
                }
            }
        }

        // CLIPBOARD PANEL - Bottom, full width (horizontal)
        Rectangle {
            id: clipboardPanel
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.min(300, screen?.height * 0.3 || 300)
            color: (root.theme) ? root.theme.mSurface : "#222222"
            radius: root.theme.radiusM
            opacity: 1.0  // Override global panel opacity

            Rectangle {
                topLeftRadius: root.theme.radiusM
                topRightRadius: root.theme.radiusM
                bottomLeftRadius: 0
                bottomRightRadius: 0
                opacity: 1.0
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginL
                spacing: root.theme.marginM

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.theme.marginM

                    NText {
                        text: pluginApi?.tr("panel.title")
                        font.bold: true
                        font.pointSize: root.theme.fontSizeL
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: -2 * root.theme.uiScaleRatio
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    AtmoIconButton {
                        tooltipApi: root.pluginApi
                        icon: "settings"
                        tooltipText: pluginApi?.tr("panel.settings")
                        Layout.alignment: Qt.AlignVCenter
                        colorBg: (root.theme) ? root.theme.mSurfaceVariant : "#444444"
                        colorBgHover: (root.theme) ? root.theme.mHover : "#666666"
                        colorFg: (root.theme) ? root.theme.mOnSurface : "#FFFFFF"
                        colorFgHover: (root.theme) ? root.theme.mOnSurface : "#FFFFFF"
                        onClicked: root.pluginApi?.openSettings(root)
                    }

                    NTextInput {
                        id: searchInput
                        tooltipApi: root.pluginApi
                        Layout.preferredWidth: 250
                        Layout.alignment: Qt.AlignVCenter
                        placeholderText: pluginApi?.tr("panel.search-placeholder")
                        text: root.searchText
                        onTextChanged: root.searchText = text

                        Keys.onEscapePressed: {
                            if (text !== "") {
                                text = "";
                            } else {
                                root.onEscapePressed();
                            }
                        }
                        Keys.onLeftPressed: event => {
                            if (searchInput.cursorPosition === 0) {
                                root.onLeftPressed();
                                event.accepted = true;
                            }
                        }
                        Keys.onRightPressed: event => {
                            if (searchInput.cursorPosition === text.length) {
                                root.onRightPressed();
                                event.accepted = true;
                            }
                        }
                        Keys.onReturnPressed: root.onReturnPressed()
                        Keys.onEnterPressed: root.onReturnPressed()
                        Keys.onTabPressed: event => {
                            root.filterType = "Text";
                            event.accepted = true;
                        }
                        Keys.onUpPressed: event => {
                            // Up = focus search (already focused, do nothing)
                            event.accepted = true;
                        }
                        Keys.onDownPressed: event => {
                            // Down = focus cards
                            listView.forceActiveFocus();
                            event.accepted = true;
                        }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Home && event.modifiers & Qt.ControlModifier) {
                                root.onHomePressed();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_End && event.modifiers & Qt.ControlModifier) {
                                root.onEndPressed();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Delete) {
                                // Delete current card
                                if (listView.count > 0 && root.selectedIndex >= 0 && root.selectedIndex < listView.count) {
                                    const item = root.filteredItems[root.selectedIndex];
                                    if (item) {
                                        pluginApi?.mainInstance?.deleteById(item.id);
                                        if (root.selectedIndex >= listView.count - 1) {
                                            root.selectedIndex = Math.max(0, listView.count - 2);
                                        }
                                    }
                                }
                                event.accepted = true;
                            } else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                                // Number keys for filter types
                                const filterMap = {
                                    [Qt.Key_1]: "",
                                    [Qt.Key_2]: "Text",
                                    [Qt.Key_3]: "Image",
                                    [Qt.Key_4]: "Color",
                                    [Qt.Key_5]: "Link",
                                    [Qt.Key_6]: "Code",
                                    [Qt.Key_7]: "Emoji",
                                    [Qt.Key_8]: "File"
                                };
                                if (filterMap.hasOwnProperty(event.key)) {
                                    root.filterType = filterMap[event.key];
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Filter type -> accent color key mapping (mirrors ClipboardCard defaults)
                    // All/Text/Link/Emoji -> mPrimary, Image/File -> mTertiary, Color/Code -> mSecondary
                    RowLayout {
                        spacing: root.theme.marginXS
                        Layout.alignment: Qt.AlignVCenter

                        // --- ALL ---
                        Item {
                            readonly property string fType: ""
                            readonly property color accentColor: (root.theme) ? root.theme.mPrimary : "#BB86FC"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnPrimary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: (pluginApi?.mainInstance?.items || []).length
                            // Expand slightly so the burst ring has room without clipping
                            width: btnAll.width + root.theme.fontSizeXS
                            height: btnAll.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnAll
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "apps"
                                tooltipText: pluginApi?.tr("panel.filter-all")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = ""
                                Keys.onTabPressed: {
                                    root.filterType = "";
                                    event.accepted = true;
                                }
                            }

                            // Active burst ring - matches groupedWorkspaceNumberBurst
                            Rectangle {
                                anchors.centerIn: btnAll
                                width: btnAll.width + 8
                                height: btnAll.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#BB86FC"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            // Count badge - matches groupedWorkspaceNumberContainer pattern
                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnAll.left
                                    top: btnAll.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeAll.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeAll.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#BB86FC"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }

                                NText {
                                    id: badgeAll
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- TEXT ---
                        Item {
                            readonly property string fType: "Text"
                            readonly property color accentColor: (root.theme) ? root.theme.mPrimary : "#BB86FC"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnPrimary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Text").length;
                            }
                            width: btnText.width + root.theme.fontSizeXS
                            height: btnText.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnText
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "align-left"
                                tooltipText: pluginApi?.tr("panel.filter-text")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Text"
                                Keys.onTabPressed: {
                                    root.filterType = "Image";
                                    event.accepted = true;
                                }
                            }

                            Rectangle {
                                anchors.centerIn: btnText
                                width: btnText.width + 8
                                height: btnText.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#BB86FC"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnText.left
                                    top: btnText.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeText.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeText.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#BB86FC"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- IMAGE ---
                        Item {
                            readonly property string fType: "Image"
                            readonly property color accentColor: (root.theme) ? root.theme.mTertiary : "#03DAC6"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnTertiary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Image").length;
                            }
                            width: btnImage.width + root.theme.fontSizeXS
                            height: btnImage.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnImage
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "photo"
                                tooltipText: pluginApi?.tr("panel.filter-images")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mTertiary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mTertiary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnTertiary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnTertiary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Image"
                            }

                            Rectangle {
                                anchors.centerIn: btnImage
                                width: btnImage.width + 8
                                height: btnImage.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#03DAC6"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnImage.left
                                    top: btnImage.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeImage.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeImage.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#03DAC6"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeImage
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- COLOR ---
                        Item {
                            readonly property string fType: "Color"
                            readonly property color accentColor: (root.theme) ? root.theme.mSecondary : "#CF6679"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnSecondary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Color").length;
                            }
                            width: btnColorFilter.width + root.theme.fontSizeXS
                            height: btnColorFilter.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnColorFilter
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "palette"
                                tooltipText: pluginApi?.tr("panel.filter-colors")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mSecondary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mSecondary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnSecondary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnSecondary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Color"
                            }

                            Rectangle {
                                anchors.centerIn: btnColorFilter
                                width: btnColorFilter.width + 8
                                height: btnColorFilter.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#CF6679"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnColorFilter.left
                                    top: btnColorFilter.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeColorFilter.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeColorFilter.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#CF6679"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeColorFilter
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- LINK ---
                        Item {
                            readonly property string fType: "Link"
                            readonly property color accentColor: (root.theme) ? root.theme.mPrimary : "#BB86FC"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnPrimary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Link").length;
                            }
                            width: btnLink.width + root.theme.fontSizeXS
                            height: btnLink.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnLink
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "link"
                                tooltipText: pluginApi?.tr("panel.filter-links")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Link"
                            }

                            Rectangle {
                                anchors.centerIn: btnLink
                                width: btnLink.width + 8
                                height: btnLink.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#BB86FC"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnLink.left
                                    top: btnLink.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeLink.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeLink.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#BB86FC"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeLink
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- CODE ---
                        Item {
                            readonly property string fType: "Code"
                            readonly property color accentColor: (root.theme) ? root.theme.mSecondary : "#CF6679"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnSecondary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Code").length;
                            }
                            width: btnCode.width + root.theme.fontSizeXS
                            height: btnCode.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnCode
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "code"
                                tooltipText: pluginApi?.tr("panel.filter-code")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mSecondary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mSecondary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnSecondary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnSecondary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Code"
                            }

                            Rectangle {
                                anchors.centerIn: btnCode
                                width: btnCode.width + 8
                                height: btnCode.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#CF6679"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnCode.left
                                    top: btnCode.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeCode.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeCode.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#CF6679"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeCode
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- EMOJI ---
                        Item {
                            readonly property string fType: "Emoji"
                            readonly property color accentColor: (root.theme) ? root.theme.mPrimary : "#BB86FC"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnPrimary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "Emoji").length;
                            }
                            width: btnEmoji.width + root.theme.fontSizeXS
                            height: btnEmoji.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnEmoji
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "mood-smile"
                                tooltipText: pluginApi?.tr("panel.filter-emoji")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mPrimary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnPrimary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "Emoji"
                            }

                            Rectangle {
                                anchors.centerIn: btnEmoji
                                width: btnEmoji.width + 8
                                height: btnEmoji.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#BB86FC"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnEmoji.left
                                    top: btnEmoji.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeEmoji.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeEmoji.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#BB86FC"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeEmoji
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }

                        // --- FILE ---
                        Item {
                            readonly property string fType: "File"
                            readonly property color accentColor: (root.theme) ? root.theme.mTertiary : "#03DAC6"
                            readonly property color accentFgColor: (root.theme) ? root.theme.mOnTertiary : "#FFFFFF"
                            readonly property bool isActive: root.filterType === fType
                            readonly property int itemCount: {
                                const all = pluginApi?.mainInstance?.items || [];
                                return all.filter(i => (pluginApi?.mainInstance?.getItemType(i) || "Text") === "File").length;
                            }
                            width: btnFile.width + root.theme.fontSizeXS
                            height: btnFile.height + root.theme.fontSizeXS

                            AtmoIconButton {
                                id: btnFile
                                tooltipApi: root.pluginApi
                                anchors.centerIn: parent
                                focus: true
                                icon: "file"
                                tooltipText: pluginApi?.tr("panel.filter-files")
                                colorBg: (root.theme) ? (parent.isActive ? root.theme.mTertiary : root.theme.mSurfaceVariant) : "#444444"
                                colorBgHover: (root.theme) ? (parent.isActive ? root.theme.mTertiary : root.theme.mHover) : "#666666"
                                colorFg: (root.theme) ? (parent.isActive ? root.theme.mOnTertiary : root.theme.mOnSurface) : "#FFFFFF"
                                colorFgHover: (root.theme) ? (parent.isActive ? root.theme.mOnTertiary : root.theme.mOnSurface) : "#FFFFFF"
                                onClicked: root.filterType = "File"
                            }

                            Rectangle {
                                anchors.centerIn: btnFile
                                width: btnFile.width + 8
                                height: btnFile.height + 8
                                radius: Math.min(width, height) / 2
                                color: "transparent"
                                border.color: (root.theme) ? parent.accentColor : "#03DAC6"
                                border.width: 2
                                opacity: parent.isActive ? 0.85 : 0
                                scale: parent.isActive ? 1.0 : 0.7
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.InOutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: root.theme.animationFast
                                        easing.type: Easing.OutBack
                                    }
                                }
                            }

                            Item {
                                visible: parent.itemCount > 0
                                anchors {
                                    left: btnFile.left
                                    top: btnFile.top
                                    leftMargin: -root.theme.fontSizeXS * 0.55
                                    topMargin: -root.theme.fontSizeXS * 0.25
                                }
                                width: Math.max(badgeFile.implicitWidth + root.theme.margin2XS, root.theme.fontSizeXXS * 2)
                                height: Math.max(badgeFile.implicitHeight + root.theme.marginXS, root.theme.fontSizeXXS * 2)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Math.min(root.theme.radiusL, width / 2)
                                    color: (root.theme) ? parent.parent.accentColor : "#03DAC6"
                                    scale: parent.parent.parent.isActive ? 1.0 : 0.85
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: root.theme.animationNormal
                                            easing.type: Easing.OutBack
                                        }
                                    }
                                    Behavior on color {
                                        enabled: (root.theme) && !root.theme.isTransitioning
                                        ColorAnimation {
                                            duration: root.theme.animationFast
                                            easing.type: Easing.InOutCubic
                                        }
                                    }
                                }
                                NText {
                                    id: badgeFile
                                    anchors.centerIn: parent
                                    text: parent.parent.itemCount > 99 ? "99+" : parent.parent.itemCount
                                    font.pointSize: (root.theme) ? root.theme.fontSizeXS * 0.75 : 8
                                    font.bold: true
                                    color: (root.theme) ? parent.parent.accentFgColor : "#FFFFFF"
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 24
                        Layout.alignment: Qt.AlignVCenter
                        color: (root.theme) ? root.theme.mOutline : "#888888"
                        opacity: 0.5
                    }

                    NButton {
                        focus: true
                        text: pluginApi?.tr("panel.clear-all")
                        icon: "trash"
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: -2 * root.theme.uiScaleRatio
                        onClicked: pluginApi?.mainInstance?.wipeAll()
                    }
                }

                ListView {
                    id: listView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: ListView.Horizontal
                    spacing: root.theme.marginM
                    clip: true
                    currentIndex: root.selectedIndex
                    focus: false

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        onWheel: wheel => {
                            listView.flick(wheel.angleDelta.y * 12, 0);
                            wheel.accepted = true;
                        }
                    }

                    model: root.filteredItems

                    Keys.onUpPressed: {
                        searchInput.forceActiveFocus();
                    }
                    Keys.onLeftPressed: {
                        if (count > 0) {
                            root.selectedIndex = Math.max(0, root.selectedIndex - 1);
                            positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onRightPressed: {
                        if (count > 0) {
                            root.selectedIndex = Math.min(count - 1, root.selectedIndex + 1);
                            positionViewAtIndex(root.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: {
                        if (count > 0 && root.selectedIndex >= 0 && root.selectedIndex < count) {
                            const item = root.filteredItems[root.selectedIndex];
                            if (item) {
                                root.pluginApi?.mainInstance?.copyToClipboard(item.id);
                                if (root.pluginApi) {
                                    root.pluginApi.closePanel(screen);
                                }
                            }
                        }
                    }
                    Keys.onDeletePressed: {
                        if (count > 0 && root.selectedIndex >= 0 && root.selectedIndex < count) {
                            const item = root.filteredItems[root.selectedIndex];
                            if (item) {
                                root.pluginApi?.mainInstance?.deleteById(item.id);
                                if (root.selectedIndex >= count - 1) {
                                    root.selectedIndex = Math.max(0, count - 2);
                                }
                            }
                        }
                    }
                    Keys.onEscapePressed: {
                        if (root.pluginApi) {
                            root.pluginApi.closePanel(screen);
                        }
                    }
                    Keys.onTabPressed: {
                        // Cycle through filters: All -> Text -> Image -> Color -> Link -> Code -> Emoji -> File -> All
                        const filters = ["", "Text", "Image", "Color", "Link", "Code", "Emoji", "File"];
                        const currentIdx = filters.indexOf(root.filterType);
                        const nextIdx = (currentIdx + 1) % filters.length;
                        root.filterType = filters[nextIdx];
                    }
                    Keys.onBacktabPressed: {
                        // Shift+Tab = cycle backwards
                        const filters = ["", "Text", "Image", "Color", "Link", "Code", "Emoji", "File"];
                        const currentIdx = filters.indexOf(root.filterType);
                        const prevIdx = (currentIdx - 1 + filters.length) % filters.length;
                        root.filterType = filters[prevIdx];
                    }
                    Keys.onPressed: event => {
                        if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9) {
                            const filterMap = {
                                [Qt.Key_1]: "",
                                [Qt.Key_2]: "Text",
                                [Qt.Key_3]: "Image",
                                [Qt.Key_4]: "Color",
                                [Qt.Key_5]: "Link",
                                [Qt.Key_6]: "Code",
                                [Qt.Key_7]: "Emoji",
                                [Qt.Key_8]: "File"
                            };
                            if (filterMap.hasOwnProperty(event.key)) {
                                root.filterType = filterMap[event.key];
                                event.accepted = true;
                            }
                        }
                    }

                    delegate: ClipboardCard {
                        clipboardItem: modelData
                        pluginApi: root.pluginApi
                        height: listView.height
                        selected: index === root.selectedIndex
                        enableTodoIntegration: root.pluginApi?.settingsView?.enableTodoIntegration || false
                        isPinned: {
                            // Force re-evaluation when pinnedRevision changes
                            const rev = root.pluginApi?.mainInstance?.pinnedRevision || 0;
                            const pinnedItems = root.pluginApi?.mainInstance?.pinnedItems || [];
                            return pinnedItems.some(p => p.id === clipboardId);
                        }

                        onClicked: {
                            root.selectedIndex = index;
                            root.pluginApi?.mainInstance?.copyToClipboard(clipboardId);
                            if (root.pluginApi) {
                                const autoPaste = root.pluginApi.settingsView?.autoPaste ?? false;
                                const rmbOnly = root.pluginApi.settingsView?.autoPasteOnRightClick ?? false;
                                if (autoPaste && !rmbOnly) {
                                    root.pluginApi.mainInstance?.triggerAutoPaste(root.pluginApi.settingsView?.autoPasteDelay, root.pluginApi.settingsContext);
                                }
                                root.pluginApi.closePanel(screen);
                            }
                        }

                        onRightClicked: {
                            root.selectedIndex = index;
                            const autoPaste = root.pluginApi?.settingsView?.autoPaste ?? false;
                            const rmbOnly = root.pluginApi?.settingsView?.autoPasteOnRightClick ?? false;
                            if (autoPaste && rmbOnly) {
                                root.pluginApi?.mainInstance?.copyToClipboard(clipboardId);
                                if (root.pluginApi) {
                                    root.pluginApi.mainInstance?.triggerAutoPaste(root.pluginApi.settingsView?.autoPasteDelay, root.pluginApi.settingsContext);
                                    root.pluginApi.closePanel(screen);
                                }
                            }
                        }

                        onDeleteClicked: {
                            root.pluginApi?.mainInstance?.deleteById(clipboardId);
                        }

                        onPinClicked: {
                            if (isPinned) {
                                root.pluginApi?.mainInstance?.unpinItem(clipboardId);
                                root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.item-unpinned") });
                            } else {
                                const pinnedItems = root.pluginApi?.mainInstance?.pinnedItems || [];
                                if (pinnedItems.length >= 20) {
                                    root.pluginApi?.showToast?.(root, { kind: "warning", title: pluginApi?.tr("toast.max-pinned-items").replace("{max}", "20") });
                                } else {
                                    root.pluginApi?.mainInstance?.pinItem(clipboardId);
                                    root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.item-pinned") });
                                }
                            }
                        }

                        onAddToTodoClicked: {
                            if (preview) {
                                // Direct call to Main.qml function (no internal IPC)
                                root.pluginApi?.mainInstance?.addTodoWithText(preview.substring(0, 200), 0, root.pluginApi.settingsContext);
                            }
                        }
                    }

                    NText {
                        anchors.centerIn: parent
                        visible: listView.count === 0
                        text: root.filterType || root.searchText ? pluginApi?.tr("panel.no-matches") : pluginApi?.tr("panel.empty")
                        color: (root.theme) ? root.theme.mOnSurfaceVariant : "#AAAAAA"
                    }
                }
            }
        }  // End clipboardPanel

        // PINNED PANEL - Left side, vertical
        Rectangle {
            id: pinnedPanel
            visible: pluginApi?.settingsView?.pincardsEnabled ?? true
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: clipboardPanel.top
            anchors.bottomMargin: root.theme.marginM
            width: Math.min(300, screen?.width * 0.2 || 300)
            color: (root.theme) ? root.theme.mSurface : "#222222"
            radius: root.theme.radiusM
            opacity: 1.0  // Override global panel opacity

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginL
                spacing: root.theme.marginM

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.theme.marginM

                    NText {
                        text: pluginApi?.tr("panel.pinned-title")
                        font.bold: true
                        font.pointSize: root.theme.fontSizeL
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }
                ListView {
                    id: pinnedListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: ListView.Vertical
                    spacing: root.theme.marginS
                    clip: true

                    model: root.pluginApi?.mainInstance?.pinnedItems || []

                    delegate: ClipboardCard {
                        width: pinnedListView.width
                        height: Math.min(150, pinnedPanel.height * 0.25)
                        clipboardItem: {
                            return {
                                "id": modelData.id,
                                "preview": modelData.isImage ? "" : modelData.preview  // Don't show binary preview
                                ,
                                "mime": modelData.mime || "text/plain",
                                "isImage": modelData.isImage || false,
                                "content": modelData.content || ""  // For images, this is data URL
                            };
                        }
                        isPinned: true
                        pluginApi: root.pluginApi
                        selected: false
                        pinnedImageDataUrl: modelData.isImage ? modelData.content : ""  // Pass data URL directly

                        onClicked: {
                            root.pluginApi?.mainInstance?.copyPinnedToClipboard(modelData.id);
                            if (root.pluginApi) {
                                const autoPaste = root.pluginApi.settingsView?.autoPaste ?? false;
                                const rmbOnly = root.pluginApi.settingsView?.autoPasteOnRightClick ?? false;
                                if (autoPaste && !rmbOnly) {
                                    root.pluginApi.mainInstance?.triggerAutoPaste(root.pluginApi.settingsView?.autoPasteDelay, root.pluginApi.settingsContext);
                                }
                                root.pluginApi.closePanel(screen);
                            }
                        }

                        onRightClicked: {
                            const autoPaste = root.pluginApi?.settingsView?.autoPaste ?? false;
                            const rmbOnly = root.pluginApi?.settingsView?.autoPasteOnRightClick ?? false;
                            if (autoPaste && rmbOnly) {
                                root.pluginApi?.mainInstance?.copyPinnedToClipboard(modelData.id);
                                if (root.pluginApi) {
                                    root.pluginApi.mainInstance?.triggerAutoPaste(root.pluginApi.settingsView?.autoPasteDelay, root.pluginApi.settingsContext);
                                    root.pluginApi.closePanel(screen);
                                }
                            }
                        }

                        onPinClicked: {
                            root.pluginApi?.mainInstance?.unpinItem(modelData.id);
                            root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.item-unpinned") });
                        }

                        onDeleteClicked: {
                            root.pluginApi?.mainInstance?.unpinItem(modelData.id);
                        }
                    }

                    NText {
                        anchors.centerIn: parent
                        visible: pinnedListView.count === 0
                        text: pluginApi?.tr("panel.no-pinned")
                        color: (root.theme) ? root.theme.mOnSurfaceVariant : "#AAAAAA"
                    }
                }
            }
        }  // End pinnedPanel

        // Vertical separator between pinned and notecards
        Rectangle {
            visible: pinnedPanel.visible && noteCardsPanel.visible
            anchors.left: pinnedPanel.right
            anchors.top: parent.top
            anchors.bottom: clipboardPanel.top
            anchors.bottomMargin: root.theme.marginM
            width: 1
            color: "transparent"

            Column {
                anchors.centerIn: parent
                spacing: 10
                Repeater {
                    model: 27
                    Rectangle {
                        width: 2
                        height: 8
                        color: (root.theme) ? root.theme.mOutline : "#555555"
                        opacity: 0.7
                    }
                }
            }
        }

        // NOTECARDS PANEL - Middle space (between pinned and clipboard)
        Item {
            id: noteCardsPanel
            visible: pluginApi?.settingsView?.notecardsEnabled ?? true
            anchors.left: pinnedPanel.visible ? pinnedPanel.right : parent.left
            anchors.leftMargin: pinnedPanel.visible ? root.theme.marginM : 0
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: clipboardPanel.top
            anchors.bottomMargin: root.theme.marginM

            NoteCardsPanel {
                id: notecardsPanelInstance
                anchors.fill: parent
                pluginApi: root.pluginApi
                screen: root.currentScreen
            }
        }  // End noteCardsPanel
    }  // End mainContainer

    Component.onCompleted: {
        selectedIndex = 0;
        filterType = "";
        searchText = "";
        pluginApi?.mainInstance?.list(screen?.width || 100);
        listView.forceActiveFocus();
        WlrLayershell.keyboardFocus = WlrKeyboardFocus.OnDemand;
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.Widgets
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)

    readonly property var mainInstance: pluginApi?.mainInstance

    // Panel geometry anchor for Noctalia's windowing system
    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    property real contentPreferredWidth: 550 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 650 * root.theme.uiScaleRatio

    anchors.fill: parent

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            // Error Banner
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: errorRow.implicitHeight + root.theme.marginS * 2
                visible: mainInstance && mainInstance.lastError !== ""
                color: Qt.alpha(root.theme.mError, 0.15)
                radius: root.theme.radiusS
                border.color: Qt.alpha(root.theme.mError, 0.4)
                border.width: root.theme.borderS

                RowLayout {
                    id: errorRow
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    spacing: root.theme.marginS

                    AtmoIcon {
                        icon: "alert-triangle"
                        pointSize: root.theme.fontSizeS
                        color: root.theme.mError
                    }
                    NText {
                        Layout.fillWidth: true
                        text: mainInstance ? mainInstance.lastError : ""
                        color: root.theme.mError
                        pointSize: root.theme.fontSizeXS
                        elide: Text.ElideRight
                    }
                    NButton {
                        icon: "x"
                        onClicked: if (mainInstance) mainInstance.clearError()
                    }
                }
            }

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS

                AtmoIcon {
                    icon: "server"
                    pointSize: root.theme.fontSizeL
                    color: root.theme.mPrimary
                }

                NText {
                    text: pluginApi?.tr("panel.title")
                    color: root.theme.mOnSurface
                    pointSize: root.theme.fontSizeL
                    font.weight: root.theme.fontWeightBold
                    Layout.fillWidth: true
                }

                NButton {
                    icon: "refresh-cw"
                    text: pluginApi?.tr("panel.refresh")
                    onClicked: {
                        if (mainInstance) mainInstance.refreshVmList();
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(root.theme.mOnSurface, 0.1)
            }

            // Existing VMs section header
            NText {
                text: pluginApi?.tr("panel.existing-vms")
                color: root.theme.mPrimary
                pointSize: root.theme.fontSizeM
                font.weight: root.theme.fontWeightBold
            }

            // VM List — this section gets all remaining vertical space
            NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 120

                ListView {
                    id: vmList
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    model: mainInstance ? mainInstance.vmListModel : null
                    clip: true
                    spacing: root.theme.marginS

                    delegate: Rectangle {
                        required property var model
                        width: ListView.view.width
                        height: delegateRow.implicitHeight + root.theme.marginS * 2
                        color: delegateMouseArea.containsMouse ? Qt.alpha(root.theme.mPrimary, 0.1) : root.theme.mSurfaceVariant
                        radius: root.theme.radiusM
                        border.width: delegateMouseArea.containsMouse ? 1 : 0
                        border.color: Qt.alpha(root.theme.mPrimary, 0.3)

                        MouseArea {
                            id: delegateMouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                        }

                        RowLayout {
                            id: delegateRow
                            anchors.fill: parent
                            anchors.margins: root.theme.marginS
                            spacing: root.theme.marginS

                            NText {
                                text: model.vmName
                                color: root.theme.mOnSurface
                                pointSize: root.theme.fontSizeS
                                font.weight: root.theme.fontWeightMedium
                                Layout.fillWidth: true
                            }

                            NButton {
                                text: pluginApi?.tr("panel.start")
                                icon: "play"
                                backgroundColor: root.theme.mPrimary
                                textColor: root.theme.mOnPrimary
                                onClicked: {
                                    if (mainInstance) mainInstance.startVm(model.vmName);
                                }
                            }
                            NButton {
                                text: pluginApi?.tr("panel.start-spice")
                                icon: "monitor"
                                onClicked: {
                                    if (mainInstance) mainInstance.startVm(model.vmName, true);
                                }
                            }
                            NButton {
                                text: pluginApi?.tr("panel.edit")
                                icon: "edit-2"
                                onClicked: {
                                    if (mainInstance) mainInstance.editVm(model.vmName);
                                }
                            }
                            NButton {
                                text: pluginApi?.tr("panel.delete")
                                icon: "trash-2"
                                backgroundColor: root.theme.mError
                                textColor: root.theme.mOnError
                                onClicked: {
                                    if (mainInstance) mainInstance.deleteVm(model.vmName);
                                }
                            }
                        }
                    }

                    NText {
                        anchors.centerIn: parent
                        text: pluginApi?.tr("panel.no-vms")
                        color: root.theme.mOnSurfaceVariant
                        visible: vmList.count === 0
                        pointSize: root.theme.fontSizeS
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(root.theme.mOnSurface, 0.1)
            }

            // Create New VM section header
            NText {
                text: pluginApi?.tr("panel.create-vm")
                color: root.theme.mPrimary
                pointSize: root.theme.fontSizeM
                font.weight: root.theme.fontWeightBold
            }

            // Category sidebar + search/download — fixed height, does NOT fill
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 180
                Layout.maximumHeight: 200
                spacing: root.theme.marginS

                // Sidebar with OS categories
                NBox {
                    Layout.preferredWidth: 130 * root.theme.uiScaleRatio
                    Layout.fillHeight: true

                    ListView {
                        id: categoryList
                        anchors.fill: parent
                        anchors.margins: root.theme.marginXS
                        clip: true
                        spacing: 2

                        header: Rectangle {
                            width: ListView.view ? ListView.view.width : 0
                            height: 28
                            color: (mainInstance && mainInstance.selectedCategory === "") ? Qt.alpha(root.theme.mPrimary, 0.2) : "transparent"
                            radius: root.theme.radiusS

                            NText {
                                anchors.centerIn: parent
                                text: pluginApi?.tr("panel.all-categories")
                                pointSize: root.theme.fontSizeXS
                                font.weight: root.theme.fontWeightBold
                                color: (mainInstance && mainInstance.selectedCategory === "") ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (mainInstance) mainInstance.clearCategoryFilter();
                                }
                            }
                        }

                        model: mainInstance ? mainInstance.osCategoryList : null

                        delegate: Rectangle {
                            required property var model
                            width: ListView.view.width
                            height: 26
                            color: catMouse.containsMouse ? Qt.alpha(root.theme.mPrimary, 0.1)
                                 : (mainInstance && mainInstance.selectedCategory === model.category) ? Qt.alpha(root.theme.mPrimary, 0.15)
                                 : "transparent"
                            radius: root.theme.radiusS

                            NText {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: root.theme.marginS
                                anchors.right: parent.right
                                anchors.rightMargin: root.theme.marginXS
                                text: model.category
                                pointSize: root.theme.fontSizeXS
                                color: (mainInstance && mainInstance.selectedCategory === model.category) ? root.theme.mPrimary : root.theme.mOnSurface
                                font.weight: (mainInstance && mainInstance.selectedCategory === model.category) ? root.theme.fontWeightBold : root.theme.fontWeightMedium
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                id: catMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (mainInstance) mainInstance.filterByCategory(model.category);
                                }
                            }
                        }
                    }
                }

                // Right side: search + category label + download button
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: root.theme.marginS

                    // Track the user's actual selection separately
                    property string selectedOs: ""

                    ComboBox {
                        id: osComboBox
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.layout?.capsuleHeight ?? root.theme.capsuleHeight
                        model: mainInstance ? mainInstance.filteredOsListModel : null
                        textRole: "osName"
                        editable: true

                        onEditTextChanged: {
                            if (mainInstance) {
                                mainInstance.updateFilteredOsList(editText);
                            }
                        }

                        // When user picks from the dropdown, store the selection
                        onActivated: index => {
                            if (index >= 0 && mainInstance && mainInstance.filteredOsListModel.count > index) {
                                parent.selectedOs = mainInstance.filteredOsListModel.get(index).osName;
                            }
                        }

                        background: Rectangle {
                            color: root.theme.mSurfaceVariant
                            radius: root.theme.radiusS
                            border.color: osComboBox.activeFocus ? root.theme.mPrimary : Qt.alpha(root.theme.mOnSurface, 0.1)
                            border.width: root.theme.borderS
                        }
                        contentItem: TextField {
                            text: osComboBox.editText
                            color: root.theme.mOnSurface
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: root.theme.marginS
                            font.pixelSize: root.theme.fontSizeS * root.theme.uiScaleRatio
                            placeholderText: pluginApi?.tr("panel.search-os")
                            placeholderTextColor: root.theme.mOnSurfaceVariant
                            background: Item {}
                            onTextChanged: osComboBox.editText = text
                        }
                    }

                    NText {
                        visible: mainInstance && mainInstance.selectedCategory !== ""
                        text: (pluginApi?.tr("panel.category") || "") + ": " + (mainInstance ? mainInstance.selectedCategory : "")
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mPrimary
                    }

                    Item { Layout.fillHeight: true }

                    NButton {
                        Layout.fillWidth: true
                        text: pluginApi?.tr("panel.download")
                        icon: "download"
                        backgroundColor: root.theme.mPrimary
                        textColor: root.theme.mOnPrimary
                        enabled: (parent.selectedOs !== "" || osComboBox.editText !== "") && (!mainInstance || !mainInstance.isDownloading)
                        onClicked: {
                            // Prefer the dropdown selection; fall back to typed text
                            var os = parent.selectedOs !== "" ? parent.selectedOs : osComboBox.editText;
                            if (mainInstance && os) {
                                mainInstance.createVm(os);
                            }
                        }
                    }
                }
            }

            // Progress Bar (visible only during download)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.theme.marginL
                visible: mainInstance && mainInstance.downloadProgress > 0.0

                Rectangle {
                    anchors.fill: parent
                    color: root.theme.mSurfaceVariant
                    radius: root.theme.radiusS
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * (mainInstance ? mainInstance.downloadProgress : 0.0)
                    color: root.theme.mPrimary
                    radius: root.theme.radiusS

                    Behavior on width {
                        NumberAnimation { duration: 150 }
                    }
                }
                NText {
                    anchors.centerIn: parent
                    text: mainInstance ? Math.round(mainInstance.downloadProgress * 100) + "%" : "0%"
                    color: root.theme.mOnPrimary
                    pointSize: root.theme.fontSizeXS
                    font.weight: root.theme.fontWeightBold
                }
            }
        }

        // Download overlay — blocks all interaction during download
        Rectangle {
            id: downloadOverlay
            anchors.fill: parent
            color: Qt.alpha(root.theme.mSurface, 0.85)
            visible: mainInstance && mainInstance.isDownloading
            z: 100

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: root.theme.marginL

                BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: downloadOverlay.visible
                    palette.dark: root.theme.mPrimary
                }

                NText {
                    Layout.alignment: Qt.AlignHCenter
                    text: pluginApi?.tr("panel.downloading")
                    color: root.theme.mOnSurface
                    pointSize: root.theme.fontSizeM
                    font.weight: root.theme.fontWeightBold
                }

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 250 * root.theme.uiScaleRatio
                    Layout.preferredHeight: root.theme.marginL

                    Rectangle {
                        anchors.fill: parent
                        color: root.theme.mSurfaceVariant
                        radius: root.theme.radiusS
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * (mainInstance ? mainInstance.downloadProgress : 0.0)
                        color: root.theme.mPrimary
                        radius: root.theme.radiusS

                        Behavior on width {
                            NumberAnimation { duration: 150 }
                        }
                    }
                    NText {
                        anchors.centerIn: parent
                        text: mainInstance ? Math.round(mainInstance.downloadProgress * 100) + "%" : "0%"
                        color: root.theme.mOnPrimary
                        pointSize: root.theme.fontSizeXS
                        font.weight: root.theme.fontWeightBold
                    }
                }

                NText {
                    Layout.alignment: Qt.AlignHCenter
                    text: pluginApi?.tr("panel.download-wait")
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeXS
                }
            }
        }
    }
}

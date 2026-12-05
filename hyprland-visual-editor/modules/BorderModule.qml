pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Widgets
import qs.Commons
import qs.Services.UI 

NScrollView {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    property var runScript: null

    readonly property string pluginDir: pluginApi?.pluginDir || ""

    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

    property string activeBorderFile: cfg.activeBorderFile ?? defaults.activeBorderFile ?? ""
    property int borderSize: cfg.borderSize ?? defaults.borderSize ?? 2

    Layout.fillWidth: true
    Layout.fillHeight: true
    contentHeight: mainLayout.implicitHeight + root.theme.marginXL
    clip: true

    Process {
        id: scanner
        running: root.pluginDir !== ""
        command: root.pluginDir !== "" ? ["bash", root.pluginDir + "/assets/scripts/scan.sh", "borders"] : []
        property string outputData: ""
        stdout: SplitParser { onRead: function(data) { scanner.outputData += data; } }
        onExited: (code) => {
            if (code === 0) {
                try {
                    var data = JSON.parse(scanner.outputData);
                    borderModel.clear();
                    for (var i = 0; i < data.length; i++) { borderModel.append(data[i]); }
                } catch (e) { 
                    Logger.e("HVE", "JSON Parsing Error in Borders: " + e); 
                }
            }
            scanner.outputData = ""
        }
    }

    Component {
        id: borderDelegate
        NBox {
            required property var model
            id: cardRoot
            Layout.fillWidth: true
            radius: root.theme.radiusM
            implicitHeight: cardRow.implicitHeight + (root.theme.marginL * 2)

            property string cTitleKey: model.title || ""
            property string cDescKey: model.desc || ""
            property string cFile: model.file || ""
            property string cIcon: model.icon || "help"
            property color cColor: model.color || root.theme.mPrimary
            property string cTag: model.tag || "USER"

            property bool isActive: root.activeBorderFile === cFile

            color: isActive ? Qt.alpha(cColor, 0.12) : (hoverArea.containsMouse ? Qt.alpha(cColor, 0.05) : "transparent")
            
            border.width: isActive ? root.theme.borderL : (hoverArea.containsMouse ? root.theme.borderM : root.theme.borderS)
            border.color: isActive ? cColor : (hoverArea.containsMouse ? Qt.alpha(cColor, 0.4) : root.theme.mOutline)

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            MouseArea {
                id: hoverArea; anchors.fill: parent; hoverEnabled: true
            }

            RowLayout {
                id: cardRow
                anchors.fill: parent; anchors.margins: root.theme.marginM; spacing: root.theme.marginM
                AtmoIcon {
                    icon: cardRoot.cIcon
                    color: (cardRoot.isActive || hoverArea.containsMouse) ? cardRoot.cColor : root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeL
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: root.theme.marginS
                    RowLayout {
                        spacing: root.theme.marginS
                        NText {
                            text: pluginApi?.tr(cardRoot.cTitleKey)
                            font.weight: Font.Bold
                            color: cardRoot.isActive ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                        }
                        NBox {
                            width: tagT.implicitWidth + root.theme.marginM
                            height: tagT.implicitHeight + root.theme.marginXS
                            radius: root.theme.radiusS
                            color: Qt.alpha(cardRoot.cColor, 0.15)
                            NText { 
                                id: tagT
                                text: cardRoot.cTag
                                pointSize: root.theme.fontSizeS * 0.7
                                color: cardRoot.cColor
                                anchors.centerIn: parent
                                font.weight: Font.Bold 
                            }
                        }
                    }
                    NText {
                        text: pluginApi?.tr(cardRoot.cDescKey)
                        pointSize: root.theme.fontSizeS
                        color: root.theme.mOnSurfaceVariant
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                
                NToggle {
                    checked: cardRoot.isActive
                    onToggled: {
                        var wasActive = cardRoot.isActive
                        var scriptArg = wasActive ? "none" : cardRoot.cFile
                        var settingArg = wasActive ? "" : cardRoot.cFile

                        if (runScript) {
                            runScript("border.sh", scriptArg)
                        }
                        
                        if (pluginApi) {
                            pluginApi.pluginSettings.activeBorderFile = settingArg
                            pluginApi.saveSettings()
                            
                            root.activeBorderFile = settingArg
                        }
                    }
                }
            }
        }
    }

    ListModel { id: borderModel }

    ColumnLayout {
        id: mainLayout
        width: root.availableWidth
        spacing: root.theme.marginS
        Layout.margins: root.theme.marginM

        ColumnLayout {
            Layout.fillWidth: true; spacing: root.theme.marginS; Layout.margins: root.theme.marginL
            NText {
                text: pluginApi?.tr("borders.header_title")
                font.weight: Font.Bold; pointSize: root.theme.fontSizeL; color: root.theme.mPrimary
            }
            NText {
                text: pluginApi?.tr("borders.header_subtitle")
                pointSize: root.theme.fontSizeS; color: root.theme.mOnSurfaceVariant
            }
        }

        NDivider { Layout.fillWidth: true; opacity: 0.5 }

        NBox {
            Layout.fillWidth: true
            implicitHeight: geoCol.implicitHeight + (root.theme.marginL * 2)
            color: Qt.alpha(root.theme.mSurface, 0.4)
            radius: root.theme.radiusM
            border.color: root.theme.mOutline
            border.width: root.theme.borderS

            ColumnLayout {
                id: geoCol
                anchors.fill: parent; anchors.margins: root.theme.marginL; spacing: root.theme.marginM
                RowLayout {
                    spacing: root.theme.marginS
                    AtmoIcon { icon: "maximize"; color: root.theme.mPrimary; pointSize: root.theme.fontSizeM }
                    NText {
                        text: pluginApi?.tr("borders.geometry.title")
                        font.weight: Font.Bold; color: root.theme.mOnSurface
                    }
                    Item { Layout.fillWidth: true }
                    NText {
                        text: thicknessSlider ? thicknessSlider.value + "px" : "0px"
                        color: root.theme.mPrimary
                        font.family: Settings.data.ui.fontFixed
                        font.weight: Font.Bold
                    }
                }
                NSlider {
                    id: thicknessSlider
                    Layout.fillWidth: true
                    from: 1; to: 5; stepSize: 1
                    value: root.borderSize
                    onMoved: {
                        if (pluginApi) {
                            pluginApi.pluginSettings.borderSize = value
                            pluginApi.saveSettings()
                            root.borderSize = value
                        }
                        
                        if (runScript) {
                            runScript("geometry.sh", value.toString())
                        }
                    }
                }
            }
        }

        NDivider { Layout.fillWidth: true; Layout.topMargin: root.theme.marginM; Layout.bottomMargin: root.theme.marginS; opacity: 0.3 }

        Repeater {
            model: borderModel
            delegate: borderDelegate
        }
    }
}
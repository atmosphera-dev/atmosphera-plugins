import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Layouts
import QtQuick.Controls
import qs.Commons
import qs.Widgets
import qs.Services.UI
import "./modules"

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    
    property var pluginApi: null
    
    readonly property real barHeight: root.theme.marginXL

    readonly property string pluginDir: pluginApi?.pluginDir || ""
    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    Component {
        id: processFactory
        Process {
            id: tempProcess
            onStderrChanged: if (stderr.trim() !== "") Logger.e("HVE", "Script Error: " + stderr)
            onExited: tempProcess.destroy()
        }
    }

    function runScript(scriptName, args) {
        var scriptPath = pluginDir + "/assets/scripts/" + scriptName
        Logger.i("HVE", "Executing: " + scriptPath + " " + args)
        
        var p = processFactory.createObject(root)
        p.command = ["bash", scriptPath, args]
        p.running = true
    }

    property real contentPreferredWidth: 700 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 700 * root.theme.uiScaleRatio

    anchors.fill: parent

    NBox {
        id: panelContainer
        anchors.fill: parent
        anchors.topMargin: root.barHeight
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS
                Layout.bottomMargin: root.theme.marginL

                Item { Layout.fillWidth: true }

                AtmoIcon {
                    icon: "adjustments-horizontal"
                    color: root.theme.mPrimary
                    pointSize: root.theme.fontSizeXXL
                }

                ColumnLayout {
                    spacing: root.theme.marginXS
                    Layout.alignment: Qt.AlignCenter
                    NText {
                        text: pluginApi?.tr("panel.header_title")
                        pointSize: root.theme.fontSizeXL
                        font.weight: Font.Bold
                        color: root.theme.mPrimary
                    }
                    NText {
                        text: pluginApi?.tr("panel.header_subtitle")
                        pointSize: root.theme.fontSizeS
                        color: root.theme.mOnSurfaceVariant
                    }
                }

                Item { Layout.fillWidth: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: root.theme.marginS

                TabItem {
                    theme: root.theme
                    label: pluginApi?.tr("panel.tabs.home")
                    iconName: "home"
                    index: 0
                    accentColor: "#38bdf8"
                    isSelected: stackLayout.currentIndex === 0
                }
                TabItem {
                    theme: root.theme
                    label: pluginApi?.tr("panel.tabs.animations")
                    iconName: "movie"
                    index: 1
                    accentColor: "#fbbf24"
                    isSelected: stackLayout.currentIndex === 1
                }
                TabItem {
                    theme: root.theme
                    label: pluginApi?.tr("panel.tabs.borders")
                    iconName: "border-all"
                    index: 2
                    accentColor: "#10b981"
                    isSelected: stackLayout.currentIndex === 2
                }
                TabItem {
                    theme: root.theme
                    label: pluginApi?.tr("panel.tabs.effects")
                    iconName: "wand"
                    index: 3
                    accentColor: "#c084fc"
                    isSelected: stackLayout.currentIndex === 3
                }
            }

            NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                clip: true

                StackLayout {
                    id: stackLayout
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    currentIndex: 0

                    WelcomeModule   { pluginApi: root.pluginApi; runScript: root.runScript }
                    AnimationModule { pluginApi: root.pluginApi; runScript: root.runScript }
                    BorderModule    { pluginApi: root.pluginApi; runScript: root.runScript }
                    ShaderModule    { pluginApi: root.pluginApi; runScript: root.runScript }
                }
            }
        }
    }

    component TabItem : NBox {
        property var theme
        id: tabRoot
        property string label
        property string iconName
        property color accentColor: tabRoot.theme.mPrimary
        property int index
        property bool isSelected

        Layout.fillWidth: true
        implicitHeight: tabContent.implicitHeight + (tabRoot.theme.marginM * 2)
        radius: tabRoot.theme.radiusM

        readonly property color currentAccent: isSelected ? tabRoot.theme.mPrimary : accentColor

        color: isSelected ? Qt.alpha(tabRoot.theme.mPrimary, 0.12) : (tabMouse.containsMouse ? Qt.alpha(accentColor, 0.08) : "transparent")
        
        border.width: tabRoot.theme.borderS
        
        border.color: isSelected ? tabRoot.theme.mPrimary : (tabMouse.containsMouse ? accentColor : Qt.alpha(accentColor, 0.08))

        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on border.color { ColorAnimation { duration: 150 } }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: stackLayout.currentIndex = index
        }

        RowLayout {
            id: tabContent
            anchors.centerIn: parent
            spacing: tabRoot.theme.marginS

            AtmoIcon {
                icon: iconName
                color: (isSelected || tabMouse.containsMouse) ? tabRoot.currentAccent : tabRoot.theme.mOnSurfaceVariant
                Behavior on color { ColorAnimation { duration: 150 } }
            }

            NText {
                text: label
                font.weight: isSelected ? Font.Bold : Font.Normal
                color: (isSelected || tabMouse.containsMouse) ? tabRoot.theme.mOnSurface : tabRoot.theme.mOnSurfaceVariant
                pointSize: tabRoot.theme.fontSizeS
            }
        }
    }
}
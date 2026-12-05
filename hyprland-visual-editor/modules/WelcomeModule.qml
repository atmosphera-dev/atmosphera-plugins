pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Widgets

NScrollView {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    property var runScript: null

    readonly property string pluginDir: pluginApi?.pluginDir || ""

    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    
    property bool isSystemActive: cfg.isSystemActive ?? defaults.isSystemActive ?? false

    Layout.fillWidth: true
    Layout.fillHeight: true
    contentHeight: mainLayout.implicitHeight + (root.theme.marginXL * 2)
    clip: true

    ColumnLayout {
        id: mainLayout
        width: root.availableWidth
        spacing: root.theme.marginXL
        Layout.margins: root.theme.marginL

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: root.theme.marginXL
            Layout.bottomMargin: root.theme.marginM
            Layout.alignment: Qt.AlignHCenter

            Image {
                source: "../assets/owl_neon.png"
                fillMode: Image.PreserveAspectFit
                Layout.preferredHeight: 400 * root.theme.uiScaleRatio
                Layout.preferredWidth: 600 * root.theme.uiScaleRatio
                Layout.alignment: Qt.AlignHCenter
                smooth: true
            }
        }

        NDivider { Layout.fillWidth: true }

        ProCard {
            theme: root.theme
            title: pluginApi?.tr("welcome.activation_title")
            iconName: "power"
            accentColor: root.isSystemActive ? root.theme.mPrimary : root.theme.mError
            description: root.isSystemActive
                ? (pluginApi?.tr("welcome.system_active"))
                : (pluginApi?.tr("welcome.system_inactive"))

            extraContent: ColumnLayout {
                spacing: root.theme.marginM
                Layout.fillWidth: true

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: root.theme.marginM
                    NText {
                        text: pluginApi?.tr("welcome.enable_label")
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeL
                        color: root.theme.mOnSurface
                    }
                    Item { Layout.fillWidth: true }
                    
                    NToggle {
                        checked: root.isSystemActive
                        onToggled: {
                            var newState = !root.isSystemActive
                            
                            if (pluginApi) {
                                pluginApi.pluginSettings.isSystemActive = newState
                                pluginApi.saveSettings()
                                var statusMsg = newState ? pluginApi?.tr("welcome.toast.enabled") : pluginApi?.tr("welcome.toast.disabled")
                                root.pluginApi?.showToast?.(root, { kind: "notice", title: statusMsg })
                            }

                            if (runScript) {
                                runScript("init.sh", newState ? "enable" : "disable")
                            }
                            
                            root.isSystemActive = newState
                        }
                    }
                }

                NBox {
                    visible: !root.isSystemActive
                    Layout.fillWidth: true
                    implicitHeight: warnCol.implicitHeight + (root.theme.marginM * 2)
                    color: Qt.alpha(root.theme.mError, 0.08)
                    radius: root.theme.radiusM
                    border.color: Qt.alpha(root.theme.mError, 0.3)
                    border.width: root.theme.borderS
                    RowLayout {
                        id: warnCol
                        anchors.fill: parent; anchors.margins: root.theme.marginM; spacing: root.theme.marginM
                        AtmoIcon { icon: "alert-circle"; color: root.theme.mError; pointSize: root.theme.fontSizeXL; Layout.alignment: Qt.AlignTop }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: root.theme.marginXS
                            NText {
                                text: pluginApi?.tr("welcome.warning.title")
                                font.weight: Font.Bold; color: root.theme.mError; pointSize: root.theme.fontSizeS
                            }
                            NImageText {
                                tooltipApi: root.pluginApi
                                text: pluginApi?.tr("welcome.warning.text")
                                color: root.theme.mOnSurfaceVariant; wrapMode: Text.WordWrap; format: "rich"; Layout.fillWidth: true; pointSize: root.theme.fontSizeS
                            }
                        }
                    }
                }
            }
        }

        ProCard {
            theme: root.theme
            title: pluginApi?.tr("welcome.features.title")
            iconName: "star"; accentColor: root.theme.mTertiary
            description: pluginApi?.tr("welcome.features.description")
            extraContent: ColumnLayout {
                spacing: root.theme.marginXS
                Repeater {
                    model: [
                        "welcome.features.list.fluid_anim",
                        "welcome.features.list.smart_borders",
                        "welcome.features.list.realtime_shaders",
                        "welcome.features.list.non_destructive"
                    ]
                    delegate: RowLayout {
                      required property var modelData
                        spacing: root.theme.marginS
                        AtmoIcon { icon: "check"; color: root.theme.mPrimary; pointSize: root.theme.fontSizeM }
                        NImageText { tooltipApi: root.pluginApi; text: pluginApi?.tr(modelData); color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeS; format: "rich" }
                    }
                }
            }
        }
        
        ProCard {
            theme: root.theme
            title: pluginApi?.tr("welcome.docs.title")
            iconName: "book"; accentColor: root.theme.mSecondary
            description: pluginApi?.tr("welcome.docs.description")
            extraContent: ColumnLayout {
                spacing: root.theme.marginL
                NImageText {
                    tooltipApi: root.pluginApi
                    Layout.fillWidth: true; wrapMode: Text.Wrap; color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeS; format: "rich"
                    text: pluginApi?.tr("welcome.docs.summary")
                }
                RowLayout {
                    spacing: root.theme.marginM; Layout.fillWidth: true
                    NButton {
                        text: pluginApi?.tr("welcome.docs.btn_readme")
                        icon: "external-link"; Layout.fillWidth: true
                        onClicked: Qt.openUrlExternally("file://" + pluginDir + "/README.md")
                    }
                    NButton {
                        text: pluginApi?.tr("welcome.docs.btn_folder")
                        icon: "folder"; Layout.fillWidth: true
                        onClicked: Qt.openUrlExternally("file://" + pluginDir + "/")
                    }
                }
            }
        }

        ProCard {
            theme: root.theme
            title: pluginApi?.tr("welcome.credits.title")
            iconName: "heart"; accentColor: root.theme.mOutline
            description: pluginApi?.tr("welcome.credits.description")
            extraContent: ColumnLayout {
                spacing: root.theme.marginM
                NButton {
                    text: pluginApi?.tr("welcome.credits.btn_hyde")
                    icon: "brand-github"; Layout.fillWidth: true
                    onClicked: Qt.openUrlExternally("https://github.com/HyDE-Project/")
                }
                NDivider { Layout.fillWidth: true }
                RowLayout {
                    spacing: root.theme.marginM
                    AtmoIcon { icon: "code"; color: root.theme.mOnSurfaceVariant; pointSize: root.theme.fontSizeL }
                    ColumnLayout {
                        spacing: root.theme.marginXS
                        NText { text: pluginApi?.tr("welcome.credits.ai_title"); font.weight: Font.Bold }
                        NText {
                            text: pluginApi?.tr("welcome.credits.ai_desc")
                            color: root.theme.mOnSurfaceVariant; wrapMode: Text.Wrap; Layout.fillWidth: true; pointSize: root.theme.fontSizeS
                        }
                    }
                }
            }
        }
    }

    component ProCard : NBox {
        property var theme
        id: cardRoot
        property string title; property string iconName; property string description
        property color accentColor; property Component extraContent: null
        Layout.fillWidth: true; Layout.leftMargin: cardRoot.theme.marginL; Layout.rightMargin: cardRoot.theme.marginL
        implicitHeight: cardCol.implicitHeight + (cardRoot.theme.marginL * 2)
        radius: cardRoot.theme.radiusM
        border.color: Qt.alpha(accentColor, 0.3); border.width: cardRoot.theme.borderM
        color: Qt.alpha(accentColor, 0.03)
        ColumnLayout {
            id: cardCol; anchors.fill: parent; anchors.margins: cardRoot.theme.marginL; spacing: cardRoot.theme.marginM
            RowLayout {
                spacing: cardRoot.theme.marginM
                AtmoIcon { icon: iconName; color: accentColor; pointSize: cardRoot.theme.fontSizeL }
                NText { text: cardRoot.title; font.weight: Font.Bold; pointSize: cardRoot.theme.fontSizeL }
            }
            NDivider { Layout.fillWidth: true; opacity: 0.2 }
            NImageText { tooltipApi: root.pluginApi; text: cardRoot.description; color: cardRoot.theme.mOnSurface; wrapMode: Text.WordWrap; Layout.fillWidth: true; format: "rich" }
            Loader { active: extraContent !== null; sourceComponent: extraContent; Layout.fillWidth: true }
        }
    }
}
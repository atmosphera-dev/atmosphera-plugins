pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets
import qs.Services.UI

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var mainInstance: pluginApi?.mainInstance

    property real contentPreferredWidth: Math.round(360 * root.theme.uiScaleRatio)
    property real contentPreferredHeight: mainLayout.implicitHeight + (root.theme.marginL * 2)

    readonly property var geometryPlaceholder: bg
    readonly property bool allowAttach: true

    // State for Adding
    property string newName: ""
    property string newIp: ""
    property bool isAdding: false
    property string validationError: ""

    Rectangle {
        id: bg
        anchors.fill: parent
        color: root.theme.mSurface
        radius: root.theme.radiusL
        border.color: Qt.alpha(root.theme.mOutline, 0.2)
        border.width: 1

        ColumnLayout {
            id: mainLayout
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            NBox {
                Layout.fillWidth: true
                Layout.preferredHeight: headerRow.implicitHeight + root.theme.marginM

                RowLayout {
                    id: headerRow
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    spacing: root.theme.marginS

                    AtmoIcon {
                        icon: "globe"
                        pointSize: root.theme.fontSizeL
                        color: root.theme.mPrimary
                    }

                    NText {
                        text: pluginApi?.tr("plugin.title") || "DNS Switcher"
                        pointSize: root.theme.fontSizeL
                        font.weight: root.theme.fontWeightBold
                        color: root.theme.mOnSurface
                        Layout.fillWidth: true
                    }

                    NText {
                        text: mainInstance?.currentDnsName || "..."
                        pointSize: root.theme.fontSizeS
                        color: (mainInstance?.isChanging) ? root.theme.mPrimary : root.theme.mSecondary
                        font.weight: Font.Medium
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: errorText.implicitHeight + root.theme.marginM
                visible: (mainInstance?.lastError || "") !== ""
                color: Qt.alpha(root.theme.mError, 0.1)
                radius: root.theme.radiusS
                border.color: Qt.alpha(root.theme.mError, 0.3)
                border.width: 1

                NText {
                    id: errorText
                    anchors.fill: parent
                    anchors.margins: root.theme.marginS
                    text: mainInstance?.lastError || ""
                    color: root.theme.mError
                    pointSize: root.theme.fontSizeS
                    wrapMode: Text.WordWrap
                }
            }

            NScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(240 * root.theme.uiScaleRatio)
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: root.theme.marginS

                    component DnsOption: Rectangle {
                        property var theme
                        id: opt
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round(50 * opt.theme.uiScaleRatio)
                        radius: opt.theme.radiusM

                        property string label: ""
                        property string providerId: ""
                        property string providerIp: ""
                        property bool isCustom: false
                        property int customIndex: -1
                        property bool isActive: (mainInstance?.activeProviderId || "") === providerId
                        property bool isDisabled: mainInstance?.isChanging || false

                        color: isActive ? opt.theme.mPrimary : opt.theme.mSurfaceVariant
                        opacity: isDisabled ? 0.6 : 1.0
                        Behavior on color { ColorAnimation { duration: opt.theme.animationFast } }
                        Behavior on opacity { NumberAnimation { duration: 150 } }

                        Rectangle {
                            anchors.fill: parent
                            radius: opt.radius
                            color: (hoverArea.containsMouse && !opt.isActive && !opt.isDisabled)
                                   ? opt.theme.mHover : "transparent"
                            opacity: (hoverArea.containsMouse && !opt.isActive && !opt.isDisabled)
                                     ? 0.2 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: opt.theme.marginM
                            anchors.rightMargin: opt.theme.marginM
                            spacing: opt.theme.marginM

                            AtmoIcon {
                                icon: opt.isActive ? "check" : "circle"
                                pointSize: opt.theme.fontSizeM
                                color: opt.isActive ? opt.theme.mOnPrimary : opt.theme.mOnSurfaceVariant
                            }

                            NText {
                                text: opt.label
                                pointSize: opt.theme.fontSizeM
                                font.weight: Font.Medium
                                color: opt.isActive ? opt.theme.mOnPrimary : opt.theme.mOnSurface
                                Layout.fillWidth: true
                            }

                            NText {
                                text: opt.providerIp
                                pointSize: opt.theme.fontSizeXS
                                color: opt.isActive
                                       ? Qt.alpha(opt.theme.mOnPrimary, 0.7)
                                       : opt.theme.mOnSurfaceVariant
                                visible: opt.providerIp !== ""
                            }

                            AtmoIconButton {
                                visible: opt.isCustom
                                icon: "trash"
                                colorFg: opt.isActive ? opt.theme.mOnPrimary : opt.theme.mError
                                enabled: !opt.isDisabled
                                onClicked: {
                                    if (mainInstance && opt.customIndex >= 0) {
                                        mainInstance.removeCustomServer(opt.customIndex);
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: hoverArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: opt.isDisabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor
                            onClicked: {
                                if (opt.isDisabled) return;
                                if (mainInstance) {
                                    mainInstance.setDns(opt.isCustom ? opt.providerIp : opt.providerId);
                                }
                                if (pluginApi) {
                                    pluginApi.withCurrentScreen(function(s) {
                                        pluginApi.closePanel(s);
                                    });
                                }
                            }
                        }
                    }

                    DnsOption {
                        theme: root.theme
                        label: "Google"
                        providerId: "google"
                        providerIp: "8.8.8.8 8.8.4.4"
                    }
                    DnsOption {
                        theme: root.theme
                        label: "Cloudflare"
                        providerId: "cloudflare"
                        providerIp: "1.1.1.1 1.0.0.1"
                    }
                    DnsOption {
                        theme: root.theme
                        label: "OpenDNS"
                        providerId: "opendns"
                        providerIp: "208.67.222.222 208.67.220.220"
                    }
                    DnsOption {
                        theme: root.theme
                        label: "AdGuard"
                        providerId: "adguard"
                        providerIp: "94.140.14.14 94.140.15.15"
                    }
                    DnsOption {
                        theme: root.theme
                        label: "Quad9"
                        providerId: "quad9"
                        providerIp: "9.9.9.9 149.112.112.112"
                    }

                    Repeater {
                        model: mainInstance ? mainInstance.customProviders : []
                        delegate: DnsOption {
                            required property int index
                            required property var modelData
                            theme: root.theme
                            label: modelData.label
                            providerId: "custom_" + index
                            providerIp: modelData.ip
                            isCustom: true
                            customIndex: index
                        }
                    }
                }
            }

            NButton {
                Layout.fillWidth: true
                text: root.isAdding
                      ? (pluginApi?.tr("panel.cancel") || "Cancel")
                      : (pluginApi?.tr("panel.add_server") || "Add Custom Server")
                icon: root.isAdding ? "x" : "plus"
                backgroundColor: root.isAdding ? root.theme.mSurfaceVariant : Qt.alpha(root.theme.mPrimary, 0.15)
                textColor: root.isAdding ? root.theme.mOnSurface : root.theme.mPrimary
                enabled: !(mainInstance?.isChanging || false)
                onClicked: {
                    root.isAdding = !root.isAdding;
                    if (!root.isAdding) {
                        root.newName = "";
                        root.newIp = "";
                        root.validationError = "";
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.isAdding
                spacing: root.theme.marginS

                RowLayout {
                    spacing: root.theme.marginS

                    NTextInput {
                        id: nameInput
                        tooltipApi: root.pluginApi
                        Layout.fillWidth: true
                        label: pluginApi?.tr("panel.name_placeholder") || "Name"
                        placeholderText: pluginApi?.tr("panel.name_placeholder") || "e.g. My DNS"
                        text: root.newName
                        onTextChanged: {
                            root.newName = text;
                            root.validationError = "";
                        }
                    }

                    NTextInput {
                        id: ipInput
                        tooltipApi: root.pluginApi
                        Layout.fillWidth: true
                        label: pluginApi?.tr("panel.ip_placeholder") || "IP Address"
                        placeholderText: pluginApi?.tr("panel.ip_placeholder") || "e.g. 1.2.3.4 5.6.7.8"
                        text: root.newIp
                        onTextChanged: {
                            root.newIp = text;
                            root.validationError = "";
                        }
                    }
                }

                NText {
                    Layout.fillWidth: true
                    visible: root.validationError !== ""
                    text: root.validationError
                    color: root.theme.mError
                    pointSize: root.theme.fontSizeXS
                    wrapMode: Text.WordWrap
                }

                NButton {
                    Layout.fillWidth: true
                    text: pluginApi?.tr("panel.save") || "Save"
                    icon: "check"
                    enabled: root.newName.trim() !== "" && root.newIp.trim() !== ""
                    onClicked: {
                        if (mainInstance) {
                            var success = mainInstance.addCustomServer(root.newName, root.newIp);
                            if (success) {
                                root.newName = "";
                                root.newIp = "";
                                root.isAdding = false;
                                root.validationError = "";
                            } else {
                                root.validationError = pluginApi?.tr("error.invalid_ip")
                                                       || "Invalid IP address format. Use: x.x.x.x or x.x.x.x x.x.x.x";
                            }
                        }
                    }
                }
            }

            NButton {
                Layout.fillWidth: true
                Layout.topMargin: root.theme.marginS
                text: pluginApi?.tr("panel.reset") || "Reset to Default (ISP)"
                icon: "refresh"
                backgroundColor: Qt.alpha(root.theme.mError, 0.15)
                textColor: root.theme.mError
                enabled: !(mainInstance?.isChanging || false)
                         && (mainInstance?.isCustomDns || false)
                onClicked: {
                    if (mainInstance) {
                        mainInstance.setDns("default");
                    }
                    if (pluginApi) {
                        pluginApi.withCurrentScreen(function(s) {
                            pluginApi.closePanel(s);
                        });
                    }
                }
            }
        }
    }
}

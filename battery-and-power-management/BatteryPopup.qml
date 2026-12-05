import QtQuick
import QtQuick.Layouts
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    property var screen: null
    
    readonly property var mainWidget: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

    property real contentPreferredWidth: (panelContent.implicitWidth + root.theme.marginM * 10) * root.theme.uiScaleRatio
    property real contentPreferredHeight: (mainLayout.implicitHeight + root.theme.marginM * 4) * root.theme.uiScaleRatio
    
    readonly property var geometryPlaceholder: mainLayout
    readonly property bool allowAttach: true

    anchors.fill: parent

    Component.onCompleted: {
        if (root.mainWidget && typeof root.mainWidget.updatePowerProfile === "function") {
            root.mainWidget.updatePowerProfile();
        }
    }

    ColumnLayout {
        id: mainLayout
        anchors.centerIn: parent
        spacing: root.theme.marginM

        // --- CAPSULE 1: BATTERY INFO ---
        Rectangle {
            id: batteryCapsule
            Layout.preferredWidth: root.contentPreferredWidth - (root.theme.marginM * 2)
            Layout.preferredHeight: 64 * root.theme.uiScaleRatio
            
            color: root.theme.mSurfaceVariant
            radius: root.theme.radiusM
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth

            RowLayout {
                id: panelContent
                anchors.fill: parent
                anchors.margins: root.theme.marginL
                spacing: root.theme.marginL

                ColumnLayout {
                    spacing: root.theme.marginS
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: false
                    Layout.leftMargin: root.theme.marginS * 2
                    Layout.rightMargin: root.theme.marginS

                    AtmoIcon {
                        icon: root.mainWidget?.getBatteryIcon()
                        pointSize: root.theme.fontSizeXL
                        color: root.theme.mPrimary
                        Layout.alignment: Qt.AlignHCenter
                    }

                    NText {
                        text: root.mainWidget ? root.mainWidget.batPercent + "%" : "0%"
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeM
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                    }
                }

                Rectangle {
                    Layout.fillHeight: true
                    width: 1
                    color: root.theme.mOutline
                    opacity: 0.15
                }

                ColumnLayout {
                    spacing: root.theme.marginS
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter

                    NText {
                        text: root.mainWidget ? root.mainWidget.batStatus : pluginApi?.tr("battery.status_unknown")
                        font.weight: Font.Bold
                        pointSize: root.theme.fontSizeS
                        color: root.theme.mOnSurface
                        Layout.fillWidth: true
                    }

                    NText {
                        text: {
                            if (!root.mainWidget) {
                                return "...";
                            }
                            if (root.mainWidget.batStatus === pluginApi?.tr("battery.status_charging")) {
                                return pluginApi?.tr("battery.time_to_full", { time: root.mainWidget.timeRemaining });
                            } else if (root.mainWidget.batStatus === pluginApi?.tr("battery.status_discharging")) {
                                return pluginApi?.tr("battery.remaining", { time: root.mainWidget.timeRemaining });
                            } else {
                                return root.mainWidget.wattNum.toFixed(1) + " W";
                            }
                        }
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        Layout.fillWidth: true
                        elide: Text.ElideNone
                    }
                }
            }
        }

        // --- CAPSULE 2: POWER PROFILE ---
        Rectangle {
            id: profileCapsule
            Layout.preferredWidth: batteryCapsule.Layout.preferredWidth
            Layout.preferredHeight: 52 * root.theme.uiScaleRatio
            
            color: root.theme.mSurfaceVariant
            radius: root.theme.radiusM
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth

            RowLayout {
                anchors.centerIn: parent
                spacing: root.theme.marginL * 1.5

                ProfileButton {
                    theme: root.theme
                    icon: "leaf"
                    profile: "power-saver"
                    active: root.mainWidget?.currentProfile === "power-saver"
                    onClicked: root.mainWidget?.setPowerProfile("power-saver")
                }

                ProfileButton {
                    theme: root.theme
                    icon: "scale"
                    profile: "balanced"
                    active: root.mainWidget?.currentProfile === "balanced"
                    onClicked: root.mainWidget?.setPowerProfile("balanced")
                }

                ProfileButton {
                    theme: root.theme
                    icon: "gauge"
                    profile: "performance"
                    active: root.mainWidget?.currentProfile === "performance"
                    onClicked: root.mainWidget?.setPowerProfile("performance")
                }
            }
        }

        // --- CAPSULE 3: BATTERY THRESHOLD ---
        Rectangle {
            id: thresholdCapsule
            Layout.preferredWidth: batteryCapsule.Layout.preferredWidth
            Layout.preferredHeight: 52 * root.theme.uiScaleRatio
            
            color: root.theme.mSurfaceVariant
            radius: root.theme.radiusM
            border.color: root.theme.capsuleBorderColor
            border.width: root.theme.capsuleBorderWidth

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.theme.marginL
                anchors.rightMargin: root.theme.marginL
                spacing: root.theme.marginM

                AtmoIcon {
                    icon: "shield-heart"
                    pointSize: root.theme.fontSizeM
                    color: root.theme.mOnSurfaceVariant
                    Layout.alignment: Qt.AlignVCenter
                }

                NSlider {
                    id: thresholdSlider
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    
                    from: 50
                    to: 100
                    stepSize: 5
                    value: root.mainWidget ? root.mainWidget.batteryThreshold : 80
                    
                    onMoved: root.mainWidget?.setBatteryThreshold(value)
                }

                NText {
                    text: thresholdSlider.value + "%"
                    font.weight: Font.Bold
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurface
                    Layout.preferredWidth: 40 * root.theme.uiScaleRatio
                    horizontalAlignment: Text.AlignRight
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }
    }

    component ProfileButton: MouseArea {
        id: themeProfileButton
        property var theme
        property string icon: ""
        property string profile: ""
        property bool active: false
        
        implicitWidth: 36 * themeProfileButton.theme.uiScaleRatio
        implicitHeight: 36 * themeProfileButton.theme.uiScaleRatio
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true

        Rectangle {
            anchors.fill: parent
            radius: themeProfileButton.theme.radiusS ?? 4
            
            color: parent.active ? themeProfileButton.theme.mPrimary : themeProfileButton.theme.mSurface
            opacity: parent.active ? 1.0 : (parent.containsMouse ? 0.8 : 0.0)
        }

        AtmoIcon {
            anchors.centerIn: parent
            icon: parent.icon
            pointSize: themeProfileButton.theme.fontSizeS
            color: parent.active 
                ? themeProfileButton.theme.mOnPrimary 
                : (parent.containsMouse ? themeProfileButton.theme.mPrimary : themeProfileButton.theme.mOnSurfaceVariant)
        }
    }
}

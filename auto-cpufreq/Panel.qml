import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Services.System
import qs.Widgets
// BatteryService import kept for potential future use

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    property var pluginApi: null

    readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    property real contentPreferredWidth:  360 * root.theme.uiScaleRatio
    property real contentPreferredHeight: mainCol.implicitHeight + root.theme.marginL * 4

    anchors.fill: parent

    // Register with SystemStatService so it runs while panel is open
    Component.onCompleted: SystemStatService.registerComponent("auto-cpufreq-panel")
    Component.onDestruction: SystemStatService.unregisterComponent("auto-cpufreq-panel")

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            id: mainCol
            anchors { fill: parent; margins: root.theme.marginL }
            spacing: root.theme.marginM

            // ── Header ────────────────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: headerRow.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM

                RowLayout {
                    id: headerRow
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginM

                    AtmoIcon {
                        icon: "cpu"
                        pointSize: root.theme.fontSizeXL
                        color: root.main?.daemonRunning ? root.theme.mPrimary : root.theme.mError
                    }

                    ColumnLayout {
                        spacing: root.theme.marginXXS
                        Layout.fillWidth: true
                        NText {
                            text: pluginApi?.tr("panel.title")
                            pointSize: root.theme.fontSizeM
                            font.weight: Font.Bold
                            color: root.theme.mOnSurface
                        }
                        NText {
                            text: root.main?.daemonRunning
                                ? pluginApi?.tr("panel.daemon-running")
                                : pluginApi?.tr("panel.daemon-stopped")
                            pointSize: root.theme.fontSizeXS
                            color: root.main?.daemonRunning ? root.theme.mOnSurfaceVariant : root.theme.mError
                        }
                    }

                    AtmoIconButton {
                        icon: "refresh"
                        onClicked: root.main?.refreshAll()
                    }
                }
            }

            // ── CPU stats (SystemStatService) ─────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statsRow.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM

                RowLayout {
                    id: statsRow
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginL

                    StatCell {
                        theme: root.theme
                        icon: "activity"
                        label: pluginApi?.tr("panel.cpu-usage")
                        value: Math.round(SystemStatService.cpuUsage) + "%"
                        valueColor: {
                            let u = SystemStatService.cpuUsage
                            if (u >= 90) return root.theme.mError
                            if (u >= 70) return root.theme.mTertiary
                            return root.theme.mOnSurface
                        }
                    }

                    StatCell {
                        theme: root.theme
                        icon: "cpu"
                        label: pluginApi?.tr("panel.cpu-freq")
                        value: SystemStatService.cpuFreq || "—"
                    }

                    StatCell {
                        theme: root.theme
                        icon: "thermometer"
                        label: pluginApi?.tr("panel.cpu-temp")
                        value: SystemStatService.cpuTemp > 0
                            ? Math.round(SystemStatService.cpuTemp) + "°C"
                            : "—"
                        valueColor: {
                            let t = SystemStatService.cpuTemp
                            if (t >= 90) return root.theme.mError
                            if (t >= 75) return root.theme.mTertiary
                            return root.theme.mOnSurface
                        }
                    }
                }
            }

            // Common Main-owned physical battery observation.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: batRow.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                visible: (root.main?.batCapacity ?? -1) >= 0

                RowLayout {
                    id: batRow
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginM

                    AtmoIcon {
                        icon: {
                            let s = root.main?.batStatus ?? ""
                            let c = root.main?.batCapacity ?? 0
                            if (s === "Charging") return "battery-charging"
                            if (c >= 80) return "battery-4"
                            if (c >= 60) return "battery-3"
                            if (c >= 40) return "battery-2"
                            if (c >= 20) return "battery-1"
                            return "battery"
                        }
                        color: {
                            let s = root.main?.batStatus ?? ""
                            let c = root.main?.batCapacity ?? 100
                            if (s === "Charging") return root.theme.mTertiary
                            if (c <= 20) return root.theme.mError
                            return root.theme.mOnSurface
                        }
                        pointSize: root.theme.fontSizeXL
                    }

                    ColumnLayout {
                        spacing: root.theme.marginXXS
                        Layout.fillWidth: true

                        NText {
                            text: (root.main?.batCapacity ?? 0) + "%  ·  " + (root.main?.batStatus ?? "—")
                            pointSize: root.theme.fontSizeM
                            font.weight: Font.Bold
                            color: root.theme.mOnSurface
                        }

                        NText {
                            visible: (root.main?.batWatts ?? 0) > 0
                            text: {
                                let s = root.main?.batStatus ?? ""
                                let w = root.main?.batWatts ?? 0
                                return (s === "Charging" ? "+" : "−") + w.toFixed(1) + " W"
                            }
                            pointSize: root.theme.fontSizeXS
                            color: root.theme.mOnSurfaceVariant
                        }
                    }
                }
            }

            // ── Governor & turbo ──────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: govCol.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM

                ColumnLayout {
                    id: govCol
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginS

                    NText {
                        text: pluginApi?.tr("panel.section-governor")
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        font.weight: Font.Medium
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        AtmoIcon {
                            icon: {
                                let g = root.main?.governor ?? ""
                                if (g === "performance") return "gauge"
                                if (g === "powersave")   return "leaf"
                                return "cpu"
                            }
                            color: {
                                let g = root.main?.governor ?? ""
                                if (g === "performance") return root.theme.mTertiary
                                if (g === "powersave")   return root.theme.mPrimary
                                return root.theme.mOnSurface
                            }
                        }

                        NText {
                            text: root.main?.governor ?? "—"
                            pointSize: root.theme.fontSizeM
                            font.weight: Font.Bold
                            font.family: Settings.data?.ui?.fontFixed ?? "monospace"
                            color: root.theme.mOnSurface
                            Layout.fillWidth: true
                        }

                        NText {
                            visible: (root.main?.forceOverride ?? "default") !== "default"
                            text: pluginApi?.tr("panel.forced")
                            pointSize: root.theme.fontSizeXS
                            color: root.theme.mTertiary
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        AtmoIcon {
                            icon: "bolt"
                            color: (root.main?.turboState ?? "") === "on"
                                ? root.theme.mTertiary : root.theme.mOnSurfaceVariant
                        }

                        NText {
                            text: pluginApi?.tr("panel.turbo") + ": " + (root.main?.turboState ?? "—")
                            pointSize: root.theme.fontSizeS
                            color: root.theme.mOnSurface
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            // ── pkexec error banner ───────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: errorRow.implicitHeight + root.theme.marginM * 2
                color: Qt.rgba(root.theme.mError.r, root.theme.mError.g, root.theme.mError.b, 0.15)
                radius: root.theme.radiusM
                visible: root.main?.pkexecFailed ?? false

                RowLayout {
                    id: errorRow
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginM
                    AtmoIcon { icon: "alert-triangle"; color: root.theme.mError; pointSize: root.theme.fontSizeM }
                    NText {
                        text: pluginApi?.tr("panel.pkexec-error")
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mError
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // ── Force override ────────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: forceCol.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                opacity: (root.main?.daemonRunning ?? false) ? 1.0 : 0.4

                ColumnLayout {
                    id: forceCol
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginS

                    NText {
                        text: pluginApi?.tr("panel.section-force")
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        font.weight: Font.Medium
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 44 * root.theme.uiScaleRatio
                        color: root.theme.mSurface
                        radius: root.theme.radiusS
                        border.color: root.theme.mOutline
                        border.width: root.theme.borderS
                        clip: true

                        Row {
                            anchors.fill: parent

                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "leaf"; label: pluginApi?.tr("panel.powersave")
                                active: (root.main?.forceOverride ?? "") === "powersave"
                                enabled: root.main?.daemonRunning ?? false
                                showDivider: true
                                onClicked: root.main?.setForce("powersave")
                            }
                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "scale"; label: pluginApi?.tr("panel.auto")
                                active: (root.main?.forceOverride ?? "default") === "default"
                                enabled: root.main?.daemonRunning ?? false
                                showDivider: true
                                onClicked: root.main?.setForce("reset")
                            }
                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "gauge"; label: pluginApi?.tr("panel.performance")
                                active: (root.main?.forceOverride ?? "") === "performance"
                                enabled: root.main?.daemonRunning ?? false
                                showDivider: false
                                onClicked: root.main?.setForce("performance")
                            }
                        }
                    }
                }
            }

            // ── Turbo boost ───────────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: turboCol.implicitHeight + root.theme.marginM * 2
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                property bool turboAvailable: (root.main?.turboState ?? "n/a") !== "n/a"
                opacity: ((root.main?.daemonRunning ?? false) && turboAvailable) ? 1.0 : 0.4

                ColumnLayout {
                    id: turboCol
                    anchors { fill: parent; margins: root.theme.marginM }
                    spacing: root.theme.marginS

                    NText {
                        text: pluginApi?.tr("panel.section-turbo")
                        pointSize: root.theme.fontSizeXS
                        color: root.theme.mOnSurfaceVariant
                        font.weight: Font.Medium
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 44 * root.theme.uiScaleRatio
                        color: root.theme.mSurface
                        radius: root.theme.radiusS
                        border.color: root.theme.mOutline
                        border.width: root.theme.borderS
                        clip: true

                        Row {
                            anchors.fill: parent
                            property bool avail: (root.main?.daemonRunning ?? false) && (root.main?.turboState ?? "n/a") !== "n/a"

                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "bolt-off"; label: pluginApi?.tr("panel.turbo-never")
                                active: (root.main?.turboOverride ?? "") === "never"
                                enabled: parent.avail; showDivider: true
                                onClicked: root.main?.setTurbo("never")
                            }
                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "cpu"; label: pluginApi?.tr("panel.turbo-auto")
                                active: (root.main?.turboOverride ?? "auto") === "auto"
                                enabled: parent.avail; showDivider: true
                                onClicked: root.main?.setTurbo("auto")
                            }
                            SegItem {
                                theme: root.theme
                                width: parent.width / 3; height: parent.height
                                icon: "bolt"; label: pluginApi?.tr("panel.turbo-always")
                                active: (root.main?.turboOverride ?? "") === "always"
                                enabled: parent.avail; showDivider: false
                                onClicked: root.main?.setTurbo("always")
                            }
                        }
                    }
                }
            }
        }
    }

    component StatCell: ColumnLayout {
        property var theme
        id: statCell
        property string icon: ""
        property string label: ""
        property string value: "—"
        property color  valueColor: statCell.theme.mOnSurface
        spacing: statCell.theme.marginXXS
        Layout.fillWidth: true
        AtmoIcon {
            icon: statCell.icon; pointSize: statCell.theme.fontSizeM
            color: statCell.theme.mOnSurfaceVariant; Layout.alignment: Qt.AlignHCenter
        }
        NText {
            text: statCell.value; pointSize: statCell.theme.fontSizeM; font.weight: Font.Bold
            color: statCell.valueColor; Layout.alignment: Qt.AlignHCenter
        }
        NText {
            text: statCell.label; pointSize: statCell.theme.fontSizeXS
            color: statCell.theme.mOnSurfaceVariant; Layout.alignment: Qt.AlignHCenter
        }
    }

    component SegItem: Item {
        property var theme
        id: segItem
        property string icon:        ""
        property string label:       ""
        property bool   active:      false
        property bool   showDivider: false
        signal clicked()

        Rectangle {
            anchors { fill: parent; margins: segItem.theme.marginXXS }
            radius: segItem.theme.radiusS
            color: segItem.active ? segItem.theme.mPrimary : "transparent"
        }
        Rectangle {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: segItem.theme.borderS; height: parent.height * 0.5
            color: segItem.theme.mOutline; opacity: 0.5
            visible: segItem.showDivider
        }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: segItem.theme.marginXXXS
            AtmoIcon {
                icon: segItem.icon; pointSize: segItem.theme.fontSizeS
                color: segItem.active ? segItem.theme.mOnPrimary : segItem.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
            }
            NText {
                text: segItem.label; pointSize: segItem.theme.fontSizeXS
                color: segItem.active ? segItem.theme.mOnPrimary : segItem.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
            }
        }
        MouseArea {
            anchors.fill: parent; enabled: segItem.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: segItem.clicked()
        }
    }
}

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Modules.Bar.Extras
import qs.Services.System
import qs.Services.UI
import qs.Widgets

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0
    property real baseSize: root.layout?.capsuleHeight ?? root.theme.capsuleHeight
    property bool applyUiScale: false
    property string tooltipText: dockerAvailable ? (pluginApi ? pluginApi.tr("tooltip.running_containers").arg(runningCount) : "Containers: " + runningCount) : (pluginApi ? pluginApi.tr("tooltip.docker_not_available") : "Docker not available")
    property string tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection()
    property string density: root.layout?.barDensity ?? Settings.data.bar.density
    property bool enabled: true
    property bool allowClickWhenDisabled: false
    property bool hovering: false
    property color colorBg: root.theme.capsuleColor
    property var cfg: pluginApi?.pluginSettings || ({})
    property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
    readonly property string iconColorKey: cfg.iconColor ?? defaults.iconColor ?? "none"
    readonly property string statusStateKey: cfg.statusState ?? defaults.statusState ?? "all"
    property color colorFg: root.theme.resolveColorKey(iconColorKey)
    readonly property string activeColorKey: cfg.activeColor ?? defaults.activeColor ?? "success"
    readonly property string inactiveColorKey: cfg.inactiveColor ?? defaults.inactiveColor ?? "error"
    readonly property color activeColor: root.theme.resolveColorKey(activeColorKey)
    readonly property color inactiveColor: root.theme.resolveColorKey(inactiveColorKey)
    property color colorBgHover: root.theme.mHover
    property color colorFgHover: root.theme.mOnHover
    property color colorBorder: root.theme.capsuleBorderColor
    property color colorBorderHover: root.theme.capsuleBorderColor
    property real customRadius: root.theme.radiusL
    property bool dockerAvailable: false
    property int runningCount: 0

    signal entered()
    signal exited()
    signal clicked()
    signal rightClicked()
    signal middleClicked()
    signal wheel(int angleDelta)

    readonly property real contentWidth: applyUiScale ? Math.round(baseSize * root.theme.uiScaleRatio) : Math.round(baseSize)
    readonly property real contentHeight: applyUiScale ? Math.round(baseSize * root.theme.uiScaleRatio) : Math.round(baseSize)

    implicitWidth: contentWidth
    implicitHeight: contentHeight

    Component.onCompleted: dockerCheckProcess.running = true

    Process {
        id: dockerCountProcess

        command: ["docker", "ps", "-q"]

        stdout: StdioCollector {
            onStreamFinished: {
                var output = this.text.trim();
                runningCount = output === "" ? 0 : output.split('\n').length;
            }
        }
    }

    Timer {
        interval: (pluginApi && pluginApi.pluginSettings && pluginApi.pluginSettings.refreshInterval) || 5000
        running: true
        repeat: true
        onTriggered: {
            if (dockerAvailable)
                dockerCountProcess.running = true;
        }
    }

    Process {
        id: dockerCheckProcess

        running: false
        command: ["docker", "--version"]
        onExited: (code, status) => {
            dockerAvailable = (code === 0);
            if (dockerAvailable)
                dockerCountProcess.running = true;
        }
    }

    Rectangle {
        id: visualCapsule
        x: root.theme.pixelAlignCenter(parent.width, width)
        y: root.theme.pixelAlignCenter(parent.height, height)
        width: root.contentWidth
        height: root.contentHeight
        opacity: root.enabled ? (dockerAvailable ? root.theme.opacityFull : root.theme.opacityMedium) : root.theme.opacityMedium
        color: hovering ? colorBgHover : colorBg
        radius: Math.min((customRadius >= 0 ? customRadius : root.theme.iRadiusL), width / 2)
        border.color: hovering ? colorBorderHover : colorBorder
        border.width: root.theme.capsuleBorderWidth

        Behavior on color {
            ColorAnimation {
                duration: 150
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: 150
            }
        }

        AtmoIcon {
            id: icon

            anchors.centerIn: parent
            icon: "brand-docker"
            color: dockerAvailable ? (hovering ? colorFgHover : colorFg) : root.theme.mOnSurfaceVariant
        }

        Rectangle {
            z: 1
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 3
            anchors.rightMargin: 3
            width: 6
            height: 6
            radius: 3
            color: runningCount > 0 ? activeColor : inactiveColor
            visible: dockerAvailable && statusStateKey !== "hidden" && (statusStateKey !== "running-only" || runningCount > 0)
            border.width: 1
            border.color: visualCapsule.color
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onEntered: {
            root.hovering = true;
            root.entered();
        }
        onExited: {
            root.hovering = false;
            root.exited();
        }
        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                if (pluginApi && dockerAvailable)
                    pluginApi.openPanel(root.screen);
            } else if (mouse.button === Qt.RightButton) {
                pluginApi?.showContextMenu(root, []);
            }
        }
        onPressAndHold: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                pluginApi?.showContextMenu(root, []);
            } else {
                root.rightClicked();
            }
        }
        onWheel: (wheel) => {
            return root.wheel(wheel.angleDelta.y);
        }
    }
}

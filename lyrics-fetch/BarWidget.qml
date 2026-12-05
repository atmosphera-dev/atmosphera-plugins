import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets
import qs.Services.UI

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

    readonly property var backend: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    property string lyricText: backend?.currentLyric || ""
    property int lyricInterval: backend?.lyricInterval

    property int widgetWidth: pluginApi?.pluginSettings?.widgetWidth ?? 215
    property int scrollSpeed: pluginApi?.pluginSettings?.scrollSpeed ?? 70
    property string scrollMode: pluginApi?.pluginSettings?.scrollMode ?? "always"
    property int customFontSize: pluginApi?.pluginSettings?.fontSize ?? 10
    property bool hideWhenEmpty: pluginApi?.pluginSettings?.hideWhenEmpty ?? true
    property string customFontFamily: pluginApi?.pluginSettings?.fontFamily ?? Settings.data.ui.fontDefault
    property bool adaptScrollSpeed: pluginApi?.pluginSettings?.adaptScrollSpeed ?? true
    property string verticalRotationDirectionSetting: pluginApi?.pluginSettings?.verticalRotationDirection ?? "auto"
    property string verticalRotationDirection: {
        if (verticalRotationDirectionSetting === "cw" || verticalRotationDirectionSetting === "ccw")
            return verticalRotationDirectionSetting;
        return barPosition === "left" ? "cw" : "ccw";
    }

    visible: !hideWhenEmpty || (lyricText !== "No Lyrics" && lyricText !== "")

    property bool hovered: false
    property real scaling: 1.0

    readonly property int iconSize: Math.round(18 * scaling)
    readonly property string barPosition: root.layout?.barPosition ?? Settings.data.bar.position
    readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
    readonly property string verticalTooltipSide: barPosition === "left" ? "right" : "left"
    readonly property real capsuleThickness: root.layout?.capsuleHeight ?? root.theme.capsuleHeight

    implicitWidth: visible ? (isVertical ? capsuleThickness : container.width) : 0
    implicitHeight: visible ? (isVertical ? container.height : (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)) : 0

    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.theme.animationNormal
            easing.type: Easing.InOutCubic
        }
    }
    Behavior on implicitHeight {
        NumberAnimation {
            duration: root.theme.animationNormal
            easing.type: Easing.InOutCubic
        }
    }

    Rectangle {
        id: container
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        width: isVertical ? capsuleThickness : root.lyricText === "​" ? iconSize + root.theme.marginS : root.widgetWidth
        height: isVertical ? (root.lyricText === "​" ? iconSize + root.theme.marginS : root.widgetWidth) : (root.layout?.capsuleHeight ?? root.theme.capsuleHeight)

        radius: root.theme.radiusM
        color: root.theme.capsuleColor
        border.width: root.theme.capsuleBorderWidth
        border.color: root.theme.capsuleBorderColor
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: root.theme.animationNormal
                easing.type: Easing.InOutCubic
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: root.theme.animationNormal
                easing.type: Easing.InOutCubic
            }
        }

        Item {
            id: contentWrapper
            anchors.fill: parent

            RowLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginS * scaling
                spacing: root.theme.marginS * scaling
                visible: !isVertical

                AtmoIcon {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: iconSize
                    Layout.preferredHeight: iconSize
                    icon: "music"
                    color: root.hovered ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeL * scaling
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    ScrollingText {
                        theme: root.theme
                        anchors.fill: parent
                        anchors.verticalCenter: parent.verticalCenter

                        text: root.lyricText
                        textColor: root.theme.mOnSurface

                        fontSize: root.customFontSize * scaling
                        fontFamily: root.customFontFamily

                        mode: root.scrollMode
                        speed: root.adaptScrollSpeed ? adaptiveSpeed : root.scrollSpeed
                        needsScroll: titleMetrics.contentWidth > parent.width
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.theme.marginS * scaling
                spacing: root.theme.marginS * scaling
                visible: isVertical

                AtmoIcon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: iconSize
                    Layout.preferredHeight: iconSize
                    icon: "music"
                    color: root.hovered ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeL * scaling
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Item {
                        anchors.centerIn: parent
                        width: parent.height
                        height: parent.width
                        rotation: root.verticalRotationDirection === "cw" ? -90 : 90
                        transformOrigin: Item.Center

                        ScrollingText {
                            theme: root.theme
                            anchors.fill: parent
                            anchors.verticalCenter: parent.verticalCenter

                            text: root.lyricText
                            textColor: root.theme.mOnSurface

                            fontSize: root.customFontSize * scaling
                            fontFamily: root.customFontFamily

                            mode: root.scrollMode
                            speed: root.adaptScrollSpeed ? adaptiveSpeed : root.scrollSpeed
                            needsScroll: titleMetrics.contentWidth > parent.width
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: {
                root.hovered = true;
                if (isVertical)
                    root.pluginApi?.showTooltip?.(root, root.lyricText, { side: root.verticalTooltipSide });
            }
            onExited: {
                root.hovered = false;
                root.pluginApi?.hideTooltip?.(root);
            }
            onClicked: mouse => {
                // Logger.d("MouseArea", "mouse clicked:", mouse.button)
                if (mouse.button === Qt.LeftButton) {
                    openMediaPlayer.running = true;
                } else if (mouse.button === Qt.RightButton) {
                    pluginApi?.showContextMenu(root, []);
                }
            }
        }

        Process {
            id: openMediaPlayer
            command: ["qs", "-c", "noctalia-shell", "ipc", "call", "media", "toggle"]
            running: false
        }
    }

    NText {
        id: titleMetrics
        visible: false
        text: root.lyricText
        applyUiScale: false
        pointSize: root.customFontSize * scaling
        family: root.customFontFamily
        font.weight: root.theme.fontWeightMedium
    }

    component ScrollingText: Item {
        property var theme
        id: scrollText
        property string text
        property string _displayedText: ""
        property color textColor
        property real fontSize
        property string fontFamily
        property string mode
        property real speed
        property bool needsScroll
        readonly property real adaptiveSpeed: {
            if (!root.adaptScrollSpeed)
                return root.scrollSpeed;
            if (root.lyricInterval <= 0)
                return root.scrollSpeed;

            const distance = titleMetrics.contentWidth - scrollText.width + 50;
            if (distance <= 0)
                return root.scrollSpeed;

            return Math.max(1, (distance / root.lyricInterval) * 1250);
        }

        implicitHeight: titleText.height
        clip: true
        opacity: 1.0

        property bool isScrolling: false
        property bool isResetting: false

        onTextChanged: {
            if (_displayedText === "") {
                _displayedText = text;
                if (needsScroll && mode === "always")
                    scrollTimer.restart();
                return;
            }
            transitionAnim.restart();
        }

        onNeedsScrollChanged: {
            if (!needsScroll) {
                isScrolling = false;
                isResetting = false;
                scrollTimer.stop();
            } else {
                updateState();
            }
        }

        SequentialAnimation {
            id: transitionAnim
            NumberAnimation {
                target: scrollText
                property: "opacity"
                to: 0
                duration: 150
                easing.type: Easing.OutQuad
            }
            ScriptAction {
                script: {
                    scrollText._displayedText = scrollText.text;
                    scrollText.isScrolling = false;
                    scrollText.isResetting = false;
                    scrollContainer.scrollX = 0;
                }
            }
            NumberAnimation {
                target: scrollText
                property: "opacity"
                to: 1
                duration: 200
                easing.type: Easing.InQuad
            }
            ScriptAction {
                script: {
                    if (scrollText.needsScroll && scrollText.mode === "always") {
                        scrollTimer.restart();
                    }
                }
            }
        }

        Timer {
            id: scrollTimer
            interval: 700
            onTriggered: {
                if (mode === "always" && needsScroll) {
                    scrollText.isScrolling = true;
                    scrollText.isResetting = false;
                }
            }
        }

        function updateState() {
            if (mode === "none") {
                isScrolling = false;
                isResetting = false;
            } else if (mode === "always") {
                if (needsScroll) {
                    if (root.hovered) {
                        isScrolling = false;
                        isResetting = true;
                    } else {
                        if (!transitionAnim.running)
                            scrollTimer.restart();
                    }
                } else {
                    isScrolling = false;
                }
            } else if (mode === "hover") {
                isScrolling = root.hovered && needsScroll;
                isResetting = !root.hovered && needsScroll;
            }
        }

        onWidthChanged: updateState()
        Connections {
            target: root
            function onHoveredChanged() {
                scrollText.updateState();
            }
        }
        onModeChanged: updateState()

        Item {
            id: scrollContainer
            height: parent.height
            property real scrollX: 0
            x: scrollX

            RowLayout {
                spacing: root.widgetWidth
                x: root.isVertical && root.verticalRotationDirection === "cw" ? parent.height - height : 0

                NText {
                    id: titleText
                    text: scrollText._displayedText
                    color: textColor
                    pointSize: fontSize
                    family: scrollText.fontFamily
                    applyUiScale: false
                    font.weight: scrollText.theme.fontWeightMedium
                }

                NText {
                    text: scrollText._displayedText
                    color: textColor
                    pointSize: fontSize
                    family: scrollText.fontFamily
                    applyUiScale: false
                    font.weight: scrollText.theme.fontWeightMedium
                    visible: scrollText.needsScroll && scrollText.isScrolling
                }
            }

            NumberAnimation on scrollX {
                running: scrollText.isResetting
                to: 0
                duration: 300
                easing.type: Easing.OutQuad
                onFinished: scrollText.isResetting = false
            }

            NumberAnimation on scrollX {
                running: scrollText.isScrolling && !scrollText.isResetting
                from: 0
                to: -(titleMetrics.contentWidth + 50)
                duration: Math.max(1000, ((titleMetrics.contentWidth + 50) / Math.max(1, scrollText.speed)) * 1000)
                loops: Animation.Infinite
                easing.type: Easing.Linear
            }
        }
    }
}

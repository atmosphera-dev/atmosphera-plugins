pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Widgets
import qs.Services.UI

FocusScope {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var geometryPlaceholder: panelContainer
    property real contentPreferredWidth: 360 * root.theme.uiScaleRatio
    property real contentPreferredHeight: Math.ceil(panelCard.implicitHeight + (root.theme.marginM * 2))
    readonly property bool allowAttach: true

    anchors.fill: parent
    focus: visible

    readonly property var settingsConsumer: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
    readonly property var mainInst: settingsConsumer
    property string flashedAction: ""

    readonly property var buttonModel: [
        { "label": "AC", "action": "clear", "tone": "danger", "span": 1 },
        { "label": "+/-", "action": "sign", "tone": "operator", "span": 1 },
        { "label": "%", "action": "percent", "tone": "operator", "span": 1 },
        { "label": "DEL", "action": "delete", "tone": "operator", "span": 1 },
        { "label": "7", "action": "7", "tone": "number", "span": 1 },
        { "label": "8", "action": "8", "tone": "number", "span": 1 },
        { "label": "9", "action": "9", "tone": "number", "span": 1 },
        { "label": "/", "action": "divide", "tone": "operator", "span": 1 },
        { "label": "4", "action": "4", "tone": "number", "span": 1 },
        { "label": "5", "action": "5", "tone": "number", "span": 1 },
        { "label": "6", "action": "6", "tone": "number", "span": 1 },
        { "label": "x", "action": "multiply", "tone": "operator", "span": 1 },
        { "label": "1", "action": "1", "tone": "number", "span": 1 },
        { "label": "2", "action": "2", "tone": "number", "span": 1 },
        { "label": "3", "action": "3", "tone": "number", "span": 1 },
        { "label": "-", "action": "subtract", "tone": "operator", "span": 1 },
        { "label": "0", "action": "0", "tone": "number", "span": 2 },
        { "label": ".", "action": "decimal", "tone": "number", "span": 1 },
        { "label": "+", "action": "add", "tone": "operator", "span": 1 },
        { "label": "=", "action": "equals", "tone": "accent", "span": 4 }
    ]

    Timer {
        id: flashTimer
        interval: 140
        repeat: false
        onTriggered: root.flashedAction = ""
    }

    Component.onCompleted: {
        if (visible) root.forceActiveFocus();
    }

    onVisibleChanged: {
        if (visible) root.forceActiveFocus();
    }

    Keys.onPressed: event => {
        const action = mainInst?.actionForKeyEvent(event) ?? "";
        if (action !== "") {
            root.flashButton(action);
        }
        if (mainInst?.handleKeyEvent(event)) {
            event.accepted = true;
        }
    }

    function flashButton(action) {
        flashedAction = action;
        flashTimer.restart();
    }

    function buttonFill(buttonData, hovered, active) {
        if (active) {
            if (buttonData.tone === "accent") return Qt.darker(root.theme.mPrimary, 1.12);
            if (buttonData.tone === "danger") return Qt.alpha(root.theme.mError, 0.22);
            if (buttonData.tone === "operator") return Qt.alpha(root.theme.mPrimary, 0.28);
            return Qt.alpha(root.theme.mOnSurface, 0.16);
        }
        if (buttonData.tone === "accent") {
            return hovered ? Qt.darker(root.theme.mPrimary, 1.05) : root.theme.mPrimary;
        }
        if (buttonData.tone === "danger") {
            return hovered ? Qt.alpha(root.theme.mError, 0.18) : Qt.alpha(root.theme.mError, 0.12);
        }
        if (buttonData.tone === "operator") {
            return hovered ? Qt.alpha(root.theme.mPrimary, 0.22) : Qt.alpha(root.theme.mPrimary, 0.15);
        }
        return hovered ? Qt.alpha(root.theme.mOnSurface, 0.10) : root.theme.mSurfaceVariant;
    }

    function buttonBorder(buttonData, hovered, active) {
        if (active) {
            if (buttonData.tone === "danger") return Qt.alpha(root.theme.mError, 0.85);
            return root.theme.mPrimary;
        }
        if (buttonData.tone === "accent") return root.theme.mPrimary;
        if (buttonData.tone === "danger") return Qt.alpha(root.theme.mError, 0.65);
        return hovered ? root.theme.mPrimary : Qt.alpha(root.theme.mOutline, 0.7);
    }

    function buttonTextColor(buttonData) {
        if (buttonData.tone === "accent") return root.theme.mOnPrimary;
        if (buttonData.tone === "danger") return root.theme.mError;
        if (buttonData.tone === "operator") return root.theme.mPrimary;
        return root.theme.mOnSurface;
    }

    Rectangle {
        id: panelContainer
        anchors.fill: parent
        color: "transparent"

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginM

            NBox {
                id: panelCard
                Layout.fillWidth: true
                implicitHeight: Math.ceil(cardContent.implicitHeight + (root.theme.marginM * 2))

                ColumnLayout {
                    id: cardContent
                    anchors.fill: parent
                    anchors.margins: root.theme.marginM
                    spacing: root.theme.marginM

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.marginM

                        AtmoIcon {
                            icon: "calculator"
                            pointSize: root.theme.fontSizeL
                            color: root.theme.mPrimary
                            Layout.alignment: Qt.AlignVCenter
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: root.theme.marginS

                            NText {
                                text: pluginApi?.tr("panel.title")
                                pointSize: root.theme.fontSizeL
                                font.bold: true
                                color: root.theme.mOnSurface
                            }

                            NText {
                                Layout.fillWidth: true
                                text: pluginApi?.tr("panel.subtitle")
                                color: Qt.alpha(root.theme.mOnSurface, 0.68)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round((expressionLabel.visible ? 92 : 72) * root.theme.uiScaleRatio)
                        Layout.minimumHeight: Layout.preferredHeight
                        radius: root.theme.radiusL
                        color: Qt.alpha(root.theme.mPrimary, 0.08)
                        border.color: root.activeFocus ? Qt.alpha(root.theme.mPrimary, 0.8) : Qt.alpha(root.theme.mOutline, 0.65)
                        border.width: root.theme.borderS

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: root.theme.marginM
                            spacing: root.theme.marginS

                            NText {
                                id: expressionLabel
                                Layout.fillWidth: true
                                text: mainInst?.expressionText ?? ""
                                visible: text !== ""
                                pointSize: root.theme.fontSizeS
                                color: Qt.alpha(root.theme.mOnSurface, 0.68)
                                elide: Text.ElideLeft
                                horizontalAlignment: Text.AlignRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.theme.marginS

                                NText {
                                    Layout.fillWidth: true
                                    text: mainInst?.displayText ?? "0"
                                    pointSize: Math.round(root.theme.fontSizeL * 1.85)
                                    font.bold: true
                                    color: (mainInst?.errorState ?? false) ? root.theme.mError : root.theme.mOnSurface
                                    elide: Text.ElideLeft
                                    horizontalAlignment: Text.AlignRight
                                }

                                Item {
                                    Layout.preferredWidth: copyIcon.implicitWidth + root.theme.marginS
                                    Layout.preferredHeight: copyIcon.implicitHeight
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: mainInst?.hasCopyableResult ?? false

                                    AtmoIcon {
                                        id: copyIcon
                                        anchors.centerIn: parent
                                        icon: "copy"
                                        pointSize: root.theme.fontSizeM
                                        color: copyMouse.containsMouse ? root.theme.mPrimary : Qt.alpha(root.theme.mOnSurface, 0.55)

                                        Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
                                    }

                                    MouseArea {
                                        id: copyMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mainInst?.copyResult()
                                        onEntered: root.pluginApi?.showTooltip?.(parent, root.pluginApi?.tr("panel.copy-result-tooltip"))
                                        onExited: root.pluginApi?.hideTooltip?.(parent)
                                    }
                                }
                            }
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        rowSpacing: root.theme.marginS
                        columnSpacing: root.theme.marginS

                        Repeater {
                            model: root.buttonModel

                            delegate: Rectangle {
                                required property var modelData

                                Layout.fillWidth: true
                                Layout.columnSpan: modelData.span
                                Layout.preferredHeight: Math.round((modelData.action === "equals" ? 58 : 52) * root.theme.uiScaleRatio)
                                Layout.minimumHeight: Layout.preferredHeight

                                readonly property bool isFlashed: root.flashedAction === modelData.action
                                radius: root.theme.radiusL
                                color: root.buttonFill(modelData, buttonMouse.containsMouse, isFlashed)
                                border.color: root.buttonBorder(modelData, buttonMouse.containsMouse, isFlashed)
                                border.width: root.theme.borderS
                                scale: isFlashed ? 0.96 : 1.0

                                Behavior on color { ColorAnimation { duration: root.theme.animationFast } }
                                Behavior on border.color { ColorAnimation { duration: root.theme.animationFast } }
                                Behavior on scale { NumberAnimation { duration: 90 } }

                                NText {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    pointSize: modelData.action === "equals" ? root.theme.fontSizeL : root.theme.fontSizeM
                                    font.bold: true
                                    color: root.buttonTextColor(modelData)
                                }

                                MouseArea {
                                    id: buttonMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    onClicked: {
                                        mainInst?.pressButton(modelData.action);
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

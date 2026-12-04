import QtQuick
import Quickshell
import qs.Widgets
import QtQuick.Layouts

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    readonly property var game: pluginApi?.settingsReady ? pluginApi?.mainInstance?.gameFor(pluginApi) : null
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0
    property ShellScreen screen

    readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screen?.name ?? "")

    implicitHeight: capsuleHeight
    implicitWidth: content.implicitWidth + root.theme.marginM * 2

    readonly property int _minStat: Math.min(game?.hunger ?? 100, game?.happiness ?? 100, game?.cleanliness ?? 100)

    readonly property string _statIcon: {
        var ts = root.game;
        if (!ts) return "";
        var mn = Math.min(ts.hunger, ts.happiness, ts.cleanliness);
        if (mn === ts.hunger)
            return "🍗";
        else if (mn === ts.happiness)
            return "💛";
        else
            return "🧼";
    }

    readonly property string _petEmoji: {
        var s = root.game?.petState;
        var map = {
            "idle": "🐸",
            "sleeping": "😴",
            "sad": "😢"
        };
        return map[s] ?? "🐸";
    }

    readonly property color _alertColor: {
        if (_minStat < 20)
            return "#E24B4A";
        if (_minStat < 40)
            return "#EF9F27";
        return root.theme.mOnSurface;
    }

    Rectangle {
        anchors.centerIn: parent
        height: capsuleHeight
        width: root.implicitWidth
        radius: root.theme.radiusL
        color: root.theme.mSurfaceVariant

        border.color: root._minStat < 20 ? "#E24B4A" : "transparent"
        border.width: root._minStat < 20 ? 1 : 0

        SequentialAnimation on border.width {
            running: root._minStat < 20
            loops: Animation.Infinite
            NumberAnimation {
                to: 2
                duration: 500
            }
            NumberAnimation {
                to: 0
                duration: 500
            }
        }

        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: root.theme.marginM
            anchors.verticalCenter: parent.verticalCenter

            Text {
                textFormat: Text.PlainText
                text: root._petEmoji
                font.pixelSize: root.theme.fontSizeM
                color: root.theme.mOnSurface
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                textFormat: Text.PlainText
                text: root._statIcon
                font.pixelSize: root.theme.fontSizeM
                visible: root._minStat < 60
                color: root._alertColor
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                textFormat: Text.PlainText
                text: root._minStat + "%"
                font.pixelSize: root.theme.fontSizeM
                color: root._alertColor
                Layout.alignment: Qt.AlignVCenter

                Behavior on color {
                    ColorAnimation {
                        duration: 300
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (pluginApi) {
                pluginApi.openPanel(root.screen, root);
            }
        }
    }
}

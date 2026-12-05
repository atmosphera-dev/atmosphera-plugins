import QtQuick
import QtQuick.Layouts

RowLayout {
    readonly property var theme: pluginApi?.theme ?? null
    id: root
    spacing: root.theme.marginXS
    width: parent.width

    property var pluginApi: null
    property var game: null
    property int hunger: game?.hunger ?? 100
    property int happiness: game?.happiness ?? 100
    property int cleanliness: game?.cleanliness ?? 100
    property int energy: game?.energy ?? 100

    component Gauge: Item {
        property var theme
        id: root

        property int value: 75
        property string icon: "🍗"

        width: 80
        height: 80

        readonly property real angle: (value / 100) * 360

        Canvas {
            id: bg
            anchors.fill: parent

            onPaint: {
                var ctx = getContext("2d");
                ctx.reset();

                var r = width / 2;
                ctx.beginPath();
                ctx.arc(r, r, r - 6, 0, 2 * Math.PI);
                ctx.strokeStyle = "rgba(255,255,255,0.1)";
                ctx.lineWidth = 8;
                ctx.stroke();
            }
        }

        Canvas {
            id: fg
            anchors.fill: parent

            onPaint: {
                var ctx = getContext("2d");
                ctx.reset();

                var r = width / 2;
                var start = -Math.PI / 2;
                var end = start + (root.angle * Math.PI / 180);

                ctx.beginPath();
                ctx.arc(r, r, r - 6, start, end);

                if (root.value < 25)
                    ctx.strokeStyle = "#E24B4A";
                else if (root.value < 50)
                    ctx.strokeStyle = "#EF9F27";
                else
                    ctx.strokeStyle = "#1D9E75";

                ctx.lineWidth = 8;
                ctx.lineCap = "round";
                ctx.stroke();
            }

            Connections {
                target: root
                function onAngleChanged() {
                    fg.requestPaint();
                }
                function onValueChanged() {
                    fg.requestPaint();
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: root.icon
            font.pixelSize: root.theme.fontSizeXXL
        }

        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: root.theme.marginXS
            text: root.value + "%"
            opacity: (pluginApi?.pluginSettings?.showPercentage ?? false) ? 1 : 0
            font.pixelSize: root.theme.fontSizeM
            color: "white"
        }
    }

    Item {
        Layout.fillWidth: true
    }
    Gauge {
        theme: root.theme
        value: hunger
        icon: "🍗"
    }
    Item {
        Layout.fillWidth: true
    }
    Gauge {
        theme: root.theme
        value: happiness
        icon: "😃"
    }
    Item {
        Layout.fillWidth: true
    }
    Gauge {
        theme: root.theme
        value: cleanliness
        icon: "🧼"
    }
    Item {
        Layout.fillWidth: true
    }
    Gauge {
        theme: root.theme
        value: energy
        icon: "🛏️"
    }
    Item {
        Layout.fillWidth: true
    }
}

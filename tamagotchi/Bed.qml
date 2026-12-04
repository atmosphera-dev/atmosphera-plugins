import QtQuick

Rectangle {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    width: 64
    height: 64
    radius: root.theme.radiusM
    color: !pressed ? root.theme.mPrimary : root.theme.mSecondary

    property var pluginApi: null
    property var game: null
    property bool pressed: false

    Behavior on color {
        ColorAnimation {
            duration: 150
        }
    }

    Image {
        anchors.fill: parent
        anchors.margins: root.theme.marginXS
        z: 10

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutBack
            }
        }

        source: "assets/pillow.png"
        fillMode: Image.PreserveAspectFit
        smooth: false
    }

    MouseArea {
        anchors.fill: parent

        onPressed: root.pressed = true
        onReleased: {
            root.pressed = false;
            root.game?.sleep();
        }
    }
}

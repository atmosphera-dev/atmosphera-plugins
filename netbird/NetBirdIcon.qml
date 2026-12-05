import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.Widgets

Item {
    property var theme
    id: root

    property real pointSize: root.theme.fontSizeL
    property bool applyUiScale: true
    property color color: root.theme.mOnSurface
    property bool crossed: false

    implicitWidth: Math.max(1, applyUiScale ? root.pointSize * root.theme.uiScaleRatio : root.pointSize)
    implicitHeight: Math.max(1, applyUiScale ? root.pointSize * root.theme.uiScaleRatio : root.pointSize)

    Image {
        id: iconImage
        anchors.fill: parent
        source: Qt.resolvedUrl("icons/netbird.svg")
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true

        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.color
        }
    }

    Rectangle {
        visible: root.crossed
        anchors.centerIn: parent
        width: parent.width * 1.2
        height: parent.height * 0.15
        radius: height / 2
        color: root.color
        rotation: -45
    }
}

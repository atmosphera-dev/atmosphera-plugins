pragma ComponentBehavior: Bound
import QtQuick

Item {
  id: root
  required property color sample
  required property var theme
  required property bool small
  implicitWidth: (small ? 18 : 30) * theme.uiScaleRatio
  implicitHeight: (small ? 14 : 22) * theme.uiScaleRatio

  Canvas {
    id: tiles
    anchors.fill: parent
    visible: root.sample.a < 1
    onPaint: {
      const ctx = getContext("2d");
      const cell = 10 * root.theme.uiScaleRatio;
      ctx.reset();
      ctx.beginPath();
      const radius = (root.small ? 4 : 6) * root.theme.uiScaleRatio;
      ctx.roundedRect(0, 0, width, height, radius, radius);
      ctx.clip();
      for (let y = 0; y * cell < height; ++y) {
        for (let x = 0; x * cell < width; ++x) {
          ctx.fillStyle = (x + y) % 2 ? "#8e8e93" : "#d1d1d6";
          ctx.fillRect(x * cell, y * cell, cell, cell);
        }
      }
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: (root.small ? 4 : 6) * root.theme.uiScaleRatio
    color: root.sample
    border.width: root.theme.borderS
    border.color: Qt.rgba(1, 1, 1, 0.22)
  }
}

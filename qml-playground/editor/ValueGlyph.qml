pragma ComponentBehavior: Bound
import QtQuick

Item {
  id: root
  required property string icon
  required property real pointSize
  required property color color
  implicitWidth: pointSize
  implicitHeight: pointSize

  // The renderer is a construction input, not a changing part of the row.
  // The Loader owns it; only the icon's visual inputs stay bound.
  function mount(renderer: Component) {
    loader.sourceComponent = renderer;
  }

  Loader {
    id: loader
    anchors.centerIn: parent
    active: root.icon !== ""
    onLoaded: {
      const glyph = item as ValueGlyphContent;
      glyph.icon = Qt.binding(() => root.icon);
      glyph.pointSize = Qt.binding(() => root.pointSize);
      glyph.color = Qt.binding(() => root.color);
    }
  }
}

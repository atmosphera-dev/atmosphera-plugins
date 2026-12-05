import QtQuick
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null
  readonly property var geometryPlaceholder: root
  property real contentPreferredWidth: 670 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 270 * root.theme.uiScaleRatio
  readonly property bool allowAttach: true
  anchors.fill: parent

  WeatherCardExtra {
    theme: root.theme
    anchors { fill: parent; margins: root.theme.marginL }
    visible: Settings.data.location.weatherEnabled
    showLocation: false
  }
}

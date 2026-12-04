import QtQuick
import QtQuick.Layouts
import qs.Widgets

RowLayout {
  property var theme
  id: root
  property string label: ""
  property string value: ""

  spacing: root.theme.marginM

  NText {
    text: root.label
    pointSize: root.theme.fontSizeS; color: root.theme.mOnSurfaceVariant
    Layout.preferredWidth: 120 * root.theme.uiScaleRatio
  }
  NText {
    text: root.value
    pointSize: root.theme.fontSizeS; color: root.theme.mOnSurface
    Layout.fillWidth: true
  }
}

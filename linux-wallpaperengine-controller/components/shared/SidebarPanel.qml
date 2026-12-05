import QtQuick
import QtQuick.Layouts

import qs.Widgets

ColumnLayout {
  property var theme
  id: root

  default property alias content: contentColumn.data
  property alias footerContent: footerRow.data

  property bool panelVisible: true
  property real panelWidth: 340 * root.theme.uiScaleRatio

  Layout.preferredWidth: panelWidth
  Layout.maximumWidth: panelWidth
  Layout.fillWidth: false
  Layout.fillHeight: true
  Layout.alignment: Qt.AlignTop
  visible: panelVisible
  spacing: 0

  Rectangle {
    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: root.theme.radiusL
    color: Qt.alpha(root.theme.mSurfaceVariant, 0.35)
    border.width: root.theme.borderS
    border.color: Qt.alpha(root.theme.mOutline, 0.35)
    clip: true

    NScrollView {
      id: sidebarScrollView
      anchors.fill: parent
      anchors.margins: root.theme.marginM
      anchors.bottomMargin: root.theme.marginM + 56 * root.theme.uiScaleRatio
      contentWidth: availableWidth
      showScrollbarWhenScrollable: true
      gradientColor: "transparent"

      ColumnLayout {
        id: contentColumn
        width: sidebarScrollView.availableWidth
        spacing: root.theme.marginS
      }
    }

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: footerRow.implicitHeight > 0 ? footerRow.implicitHeight + root.theme.marginM * 2 : 0
      color: Qt.rgba(0, 0, 0, 0)
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
        GradientStop { position: 1.0; color: Qt.alpha(root.theme.mSurface, 0.32) }
      }

      RowLayout {
        id: footerRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.theme.marginM
        spacing: root.theme.marginS
      }
    }
  }
}

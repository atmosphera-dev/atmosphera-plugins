pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "Documents.js" as Documents
import "DrawerState.js" as Drawer

Item {
  id: root

  required property var theme
  required property Item sourceItem
  required property int lineCount
  required property real verticalPadding
  property var markedLines: []
  property Item scrollBarHost: root
  default property alias sourceLayers: content.data
  readonly property real gutterWidth: gutter.width
  readonly property font codeFont: gutter.font
  readonly property real viewportWidth: horizontalScroll.width
  readonly property string lineLabels: markedLines.length
    ? Documents.markedLineNumbers(lineCount, markedLines, theme.mStandout)
    : Documents.lineNumbers(lineCount)
  signal horizontalPositionChanged()

  implicitHeight: Math.max(gutter.visible ? gutter.implicitHeight : 0, sourceItem?.implicitHeight ?? 0) + 2 * verticalPadding

  function resetHorizontalPosition() {
    horizontalScroll.contentX = horizontalScroll.originX;
  }

  function revealHorizontal(left: real, right: real) {
    horizontalScroll.contentX = Drawer.revealOffset(left, right, viewportWidth, horizontalScroll.contentX,
      horizontalScroll.contentWidth - viewportWidth);
  }

  // Gutter and code share the parent's vertical flow, not horizontal content.
  Item {
    id: row
    anchors.fill: parent
    anchors.topMargin: root.verticalPadding
    anchors.bottomMargin: root.verticalPadding

    TextEdit {
      id: gutter
      objectName: "playgroundCodeGutter"
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.leftMargin: root.theme.marginL
      width: Math.max(42 * root.theme.uiScaleRatio, implicitWidth)
      visible: root.lineCount > 0
      horizontalAlignment: TextEdit.AlignRight
      readOnly: true
      focusPolicy: Qt.NoFocus
      Accessible.ignored: true
      textFormat: root.markedLines.length ? TextEdit.RichText : TextEdit.PlainText
      font.family: "monospace"
      font.pixelSize: 14 * root.theme.uiScaleRatio
      text: root.lineLabels
      color: root.theme.mOnSurfaceVariant
    }

    Flickable {
      id: horizontalScroll
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.left: gutter.visible ? gutter.right : parent.left
      anchors.leftMargin: root.theme.marginL
      anchors.right: parent.right
      contentWidth: Math.max(width, (root.sourceItem?.implicitWidth ?? 0) + root.theme.marginL)
      contentHeight: height
      onContentXChanged: root.horizontalPositionChanged()
      flickableDirection: Flickable.HorizontalFlick
      boundsBehavior: Flickable.StopAtBounds
      clip: true

      Item {
        id: content
        width: horizontalScroll.contentWidth
        height: horizontalScroll.contentHeight
      }

      ScrollBar.horizontal: ScrollBar {
        parent: root.scrollBarHost
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
      }
    }
  }
}

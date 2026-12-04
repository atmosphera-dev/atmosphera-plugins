import QtQuick
import QtQuick.Controls.Basic
import "Documents.js" as Documents

Flickable {
  id: root

  objectName: "playgroundCodeViewport"

  required property var theme
  required property string sourceText
  readonly property real uiScale: theme.uiScaleRatio

  clip: true
  boundsBehavior: Flickable.StopAtBounds
  contentWidth: Math.max(width, row.implicitWidth + 2 * theme.marginL)
  contentHeight: Math.max(height, row.implicitHeight + 2 * theme.marginL)
  ScrollBar.vertical: ScrollBar {}
  ScrollBar.horizontal: ScrollBar {}

  Row {
    id: row

    anchors.left: parent.left
    anchors.top: parent.top
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginL

    TextEdit {
      objectName: "playgroundCodeGutter"
      width: Math.max(42 * root.uiScale, implicitWidth)
      horizontalAlignment: TextEdit.AlignRight
      readOnly: true
      focusPolicy: Qt.NoFocus
      Accessible.ignored: true
      textFormat: TextEdit.PlainText
      font: source.font
      text: Documents.lineNumbers(source.lineCount)
      color: root.theme.mOnSurfaceVariant
    }

    TextEdit {
      id: source

      objectName: "playgroundCodeText"
      // This slice shows the exact source. Enable editing with durable drafts.
      readOnly: true
      selectByMouse: true
      activeFocusOnTab: true
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.NoWrap
      font.family: "monospace"
      font.pixelSize: 14 * root.uiScale
      color: root.theme.mOnSurface
      selectionColor: root.theme.mPrimary
      selectedTextColor: root.theme.mOnPrimary
      text: root.sourceText
    }
  }
}

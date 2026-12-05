pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "Documents.js" as Documents
import "SyntaxHighlighting.js" as SyntaxHighlighting

Flickable {
  id: root

  objectName: "playgroundCodeViewport"

  required property var theme
  required property string fileName
  required property string sourceText
  required property var diagnostic
  signal textEdited(string text)
  readonly property real uiScale: theme.uiScaleRatio

  clip: true
  boundsBehavior: Flickable.StopAtBounds
  contentWidth: Math.max(width, row.implicitWidth + 2 * theme.marginL)
  contentHeight: Math.max(height, row.implicitHeight + 2 * theme.marginL)
  ScrollBar.vertical: ScrollBar {}
  ScrollBar.horizontal: ScrollBar {}

  function jumpToLine(line: int): bool {
    const offset = Documents.lineOffset(source.text, line);
    if (!root.visible || offset < 0)
      return false;

    source.cursorPosition = offset;
    source.forceActiveFocus(Qt.OtherFocusReason);
    const lineBox = source.positionToRectangle(offset);
    const lineTop = row.y + lineBox.y;
    const lineBottom = lineTop + lineBox.height;
    const targetY = Math.min(lineTop, Math.max(root.contentY, lineBottom - root.height));
    root.contentY = Math.max(root.originY, Math.min(targetY, root.originY + root.contentHeight - root.height));
    root.contentX = root.originX;
    return true;
  }

  Rectangle {
    readonly property int offset: Documents.lineOffset(source.text, root.diagnostic?.line)
    readonly property rect lineBox: offset < 0 ? Qt.rect(0, 0, 0, 0) : source.positionToRectangle(offset)
    objectName: "playgroundErrorLine"
    visible: offset >= 0
    x: row.x + source.x
    y: row.y + lineBox.y
    width: Math.max(source.width, root.width - x)
    height: lineBox.height
    color: Qt.alpha(root.theme.mError, 0.12)
  }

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
      onTextChanged: if (text !== root.sourceText) root.textEdited(text)
      Component.onCompleted: SyntaxHighlighting.attachHighlighter(source,
        Qt.binding(() => root.fileName), Qt.binding(() => root.theme.mSurface))
    }
  }
}

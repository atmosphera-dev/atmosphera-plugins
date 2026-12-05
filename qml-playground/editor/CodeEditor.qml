pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "Documents.js" as Documents
import "SyntaxHighlighting.js" as SyntaxHighlighting

Flickable {
  id: root

  objectName: "playgroundCodeViewport"

  required property var theme
  required property var document
  required property var diagnostic
  property Item diagnosticFocusTarget: null
  property SourceEdit source: null
  property bool ready: false
  signal textEdited(var request, string text)
  readonly property real uiScale: theme.uiScaleRatio

  clip: true
  boundsBehavior: Flickable.StopAtBounds
  contentWidth: Math.max(width, row.implicitWidth + 2 * theme.marginL)
  contentHeight: Math.max(height, row.implicitHeight + 2 * theme.marginL)
  ScrollBar.vertical: ScrollBar {}
  ScrollBar.horizontal: ScrollBar {}

  onDocumentChanged: if (ready) root.syncSource()
  Component.onCompleted: {
    root.ready = true;
    root.syncSource();
  }

  function syncSource() {
    const document = root.document;
    const previous = root.source;
    if (document?.text !== undefined && previous && previous.request === document.request
      && previous.fileName === document.file && (previous.modelText === document.text || previous.text === document.text)) {
      previous.modelText = document.text;
      return; // An edit echoed by the tab model must not reset native Undo.
    }

    const refocus = previous?.activeFocus ?? false;
    if (previous) {
      // KDE can still have rehighlightBlock(QTextBlock) queued. Retire the
      // editor and its highlighter together without replacing its contents.
      root.source = null;
      previous.parent = null;
      previous.destroy();
    }
    if (document?.text === undefined)
      return;
    // Supply text before the highlighter attaches; never bind TextEdit.text
    // to the changing source model.
    const next = sourceEdit.createObject(row, {fileName: document.file, modelText: document.text, text: document.text}) as SourceEdit;
    // Initial properties pass through QVariantMap, which copies a JS request token.
    next.request = document.request;
    root.source = next;
    if (refocus)
      root.source.forceActiveFocus(Qt.OtherFocusReason);
  }

  function publishEdit(edit: SourceEdit) {
    if (edit === root.source && edit.text !== edit.modelText)
      root.textEdited(edit.request, edit.text);
  }

  function jumpToLine(line: int): bool {
    const source = root.source;
    if (!root.visible || !source)
      return false;
    const offset = Documents.lineOffset(source.text, line);
    if (offset < 0)
      return false;

    // The newly mounted source may not have had its first positioner polish.
    row.forceLayout();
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
    readonly property int offset: root.source ? Documents.lineOffset(root.source.text, root.diagnostic?.line) : -1
    readonly property rect lineBox: offset < 0 ? Qt.rect(0, 0, 0, 0) : root.source.positionToRectangle(offset)
    objectName: "playgroundErrorLine"
    visible: offset >= 0
    x: row.x + (root.source?.x ?? 0)
    y: row.y + lineBox.y
    width: Math.max(root.source?.width ?? 0, root.width - x)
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
      font.family: "monospace"
      font.pixelSize: 14 * root.uiScale
      text: Documents.lineNumbers(root.source?.lineCount ?? 0)
      color: root.theme.mOnSurfaceVariant
    }
  }

  component SourceEdit: TextEdit {
    property var request
    required property string fileName
    required property string modelText
  }

  Component {
    id: sourceEdit

    SourceEdit {
      id: edit
      objectName: "playgroundCodeText"
      selectByMouse: true
      activeFocusOnTab: true
      // TextEdit handles Tab itself unless the visible diagnostic owns this step.
      KeyNavigation.priority: KeyNavigation.BeforeItem
      KeyNavigation.tab: root.diagnosticFocusTarget
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.NoWrap
      font.family: "monospace"
      font.pixelSize: 14 * root.uiScale
      color: root.theme.mOnSurface
      selectionColor: root.theme.mPrimary
      selectedTextColor: root.theme.mOnPrimary
      onTextChanged: root.publishEdit(edit)
      Component.onCompleted: SyntaxHighlighting.attachHighlighter(edit, edit.fileName,
        Qt.binding(() => root.theme.mSurface))
    }
  }
}

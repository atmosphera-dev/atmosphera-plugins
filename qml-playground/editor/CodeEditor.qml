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
  signal textEdited(string request, string text)
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  flickableDirection: Flickable.VerticalFlick
  contentWidth: width
  contentHeight: lane.height
  ScrollBar.vertical: ScrollBar {}

  onDocumentChanged: if (ready) root.syncSource()
  Component.onCompleted: {
    root.ready = true;
    root.syncSource();
  }

  function syncSource() {
    const document = root.document;
    const previous = root.source;
    if (document?.text !== undefined && previous && Documents.sameTabToken(previous.request, document.request)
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
    root.source = sourceEdit.createObject(sourceHost, {request: document.request, fileName: document.file,
      modelText: document.text, text: document.text}) as SourceEdit;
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

    source.cursorPosition = offset;
    source.forceActiveFocus(Qt.OtherFocusReason);
    const lineBox = source.positionToRectangle(offset);
    const lineTop = source.mapToItem(root.contentItem, 0, lineBox.y).y;
    const lineBottom = lineTop + lineBox.height;
    const targetY = Math.min(lineTop, Math.max(root.contentY, lineBottom - root.height));
    root.contentY = Math.max(root.originY, Math.min(targetY, root.originY + root.contentHeight - root.height));
    lane.resetHorizontalPosition();
    return true;
  }

  SourceLane {
    id: lane
    width: root.width
    height: Math.max(implicitHeight, root.height)
    theme: root.theme
    sourceItem: root.source
    lineCount: root.source?.lineCount ?? 0
    verticalPadding: root.theme.marginL
    scrollBarHost: root

    Rectangle {
      readonly property int offset: root.source ? Documents.lineOffset(root.source.text, root.diagnostic?.line) : -1
      readonly property rect lineBox: offset < 0 ? Qt.rect(0, 0, 0, 0) : root.source.positionToRectangle(offset)
      objectName: "playgroundErrorLine"
      visible: offset >= 0
      y: lineBox.y
      width: Math.max(root.source?.width ?? 0, lane.viewportWidth)
      height: lineBox.height
      color: Qt.alpha(root.theme.mError, 0.12)
    }

    Item {
      id: sourceHost
      width: root.source?.width ?? 0
      height: root.source?.height ?? 0
    }
  }

  component SourceEdit: TextEdit {
    required property string request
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
      font: lane.codeFont
      color: root.theme.mOnSurface
      selectionColor: root.theme.mPrimary
      selectedTextColor: root.theme.mOnPrimary
      onTextChanged: root.publishEdit(edit)
      Component.onCompleted: SyntaxHighlighting.attachHighlighter(edit, edit.fileName,
        Qt.binding(() => root.theme.mSurface))
    }
  }
}

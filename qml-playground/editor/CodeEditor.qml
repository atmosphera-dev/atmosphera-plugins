pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "Documents.js" as Documents
import "SourceMarkers.js" as SourceMarkers
import "SyntaxHighlighting.js" as SyntaxHighlighting

Flickable {
  id: root

  objectName: "playgroundCodeViewport"

  required property var theme
  required property var documentState
  required property var diagnostic
  property Item diagnosticFocusTarget: null
  property SourceEdit source: null
  readonly property var sources: new Map()
  readonly property bool canUndo: source?.canUndo ?? false
  readonly property bool canRedo: source?.canRedo ?? false
  readonly property var sourceDeclarations: source?.fileName.endsWith(".qml") ? SourceMarkers.objectDeclarations(source.text) : []
  readonly property string highlightLocation: hoverLocation(codeHover.hovered && codeHover.hoveredSource === source,
    codeHover.point.position)
  property bool ready: false
  signal textEdited(string request, string text)
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  flickableDirection: Flickable.VerticalFlick
  contentWidth: width
  contentHeight: lane.height
  ScrollBar.vertical: ScrollBar {}

  onDocumentStateChanged: if (ready) root.syncSources()
  onSourceChanged: codeHover.hoveredSource = null
  Component.onCompleted: {
    root.ready = true;
    root.syncSources();
  }

  function syncSources() {
    const previous = root.source;
    const refocus = previous?.activeFocus ?? false;
    const tabs = new Map(root.documentState.tabs.map(tab => [tab.request, tab]));
    for (const [request, edit] of root.sources) {
      const tab = tabs.get(request);
      if (tab?.text !== undefined && (edit.modelText === tab.text || edit.text === tab.text)) {
        edit.modelText = tab.text;
        continue; // A model echo must not reset native Undo.
      }
      // Closing a tab or replacing its source bytes retires its highlighter
      // with its native document. KDE can still have queued block rehighlights.
      root.sources.delete(request);
      edit.parent = null;
      edit.destroy();
    }
    for (const tab of tabs.values()) {
      if (tab.text === undefined || root.sources.has(tab.request))
        continue;
      // Supply the initial text before attaching the highlighter.
      root.sources.set(tab.request, sourceEdit.createObject(sourceHost, {request: tab.request, fileName: tab.file,
        modelText: tab.text, text: tab.text}) as SourceEdit);
    }
    root.source = root.sources.get(root.documentState.active) ?? null;
    if (refocus && root.source !== previous)
      root.source?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function undo() {
    if (!root.canUndo)
      return;
    root.source.undo();
    root.source?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function redo() {
    if (!root.canRedo)
      return;
    root.source.redo();
    root.source?.forceActiveFocus(Qt.OtherFocusReason);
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

  function hoverLocation(hovering: bool, position: point): string {
    const source = root.source;
    if (!hovering || !root.visible || !source || !root.contains(position) || position.x < root.width - lane.viewportWidth)
      return "";

    const y = source.mapFromItem(root.contentItem, 0, position.y + root.contentY).y;
    if (y < 0 || y >= source.height)
      return "";

    const offset = source.positionAt(0, y);
    const line = source.text.slice(0, offset).split(/\r\n|\r|\n/).length;
    const declaration = SourceMarkers.declarationAt(source.text, line, root.sourceDeclarations);
    return declaration ? `${source.fileName}:${declaration.line}` : "";
  }

  // Flickable's implicit children are in its scrolling contentItem. Track
  // hover in the fixed viewport so hoverLocation applies the scroll offset once.
  Item {
    parent: root
    anchors.fill: parent
    HoverHandler {
      id: codeHover

      property SourceEdit hoveredSource: null
      property point lastPosition
      enabled: root.Window.active

      function trackPointer(entered: bool) {
        const position = codeHover.point.position;
        // A stationary pointer must not pick up the new tab's source even
        // when Qt refreshes hover as a result of the layout change.
        if (entered || position.x !== lastPosition.x || position.y !== lastPosition.y)
          hoveredSource = hovered ? root.source : null;
        lastPosition = position;
      }

      onHoveredChanged: codeHover.trackPointer(true)
      onPointChanged: codeHover.trackPointer(false)
    }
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
      objectName: root.source === edit ? "playgroundCodeText" : ""
      visible: root.source === edit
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

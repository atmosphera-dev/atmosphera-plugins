pragma ComponentBehavior: Bound
import QtQuick
import "Highlight.js" as Highlight

Item {
  id: root
  objectName: "playgroundCodeColours"

  required property TextEdit source
  required property string mode
  required property var theme
  property string colourScheme: "rich"
  required property real viewportTop
  required property real viewportHeight

  readonly property string snapshot: mode ? source?.text ?? "" : ""
  property var analysis: null
  property var ids: null
  readonly property var inks: mode ? Highlight.palette(theme, colourScheme) : null
  readonly property var style: Highlight.schemeStyle(colourScheme)
  readonly property int firstRow: Math.max(0, boundary(viewportTop, true) - 1)
  readonly property int afterLastRow: Math.min(analysis?.rows.length ?? 0, boundary(viewportTop + viewportHeight, false) + 1)

  onSnapshotChanged: updateAnalysis()
  onModeChanged: updateAnalysis()
  Component.onCompleted: updateAnalysis()

  function updateAnalysis() {
    const next = Highlight.analyze(snapshot, mode, analysis);
    if (next === analysis)
      return;
    if (next.mode !== analysis?.mode)
      ids = null;
    analysis = next;
    if (mode === "qml")
      settleIds.restart();
    else
      settleIds.stop();
  }

  function rowBox(row: int): rect {
    const offset = analysis?.offsets[row];
    return source && source.contentHeight > 0 && offset !== undefined && offset <= source.length
      ? source.positionToRectangle(offset) : Qt.rect(0, 0, 0, 0);
  }

  function boundary(edge: real, skipAbove: bool): int {
    // Search the native line boxes, including taller fallback glyphs and IME.
    // These inputs also invalidate the search when native layout changes.
    if (!source || source.contentHeight <= 0 || source.font.pixelSize <= 0 || !analysis)
      return 0;
    let first = 0;
    let last = analysis.rows.length;
    while (first < last) {
      const row = Math.floor((first + last) / 2);
      const box = rowBox(row);
      if (skipAbove ? box.y + box.height <= edge : box.y < edge)
        first = row + 1;
      else
        last = row;
    }
    return first;
  }

  function span(text: string, kind: string, underline: bool): string {
    if (text === "")
      return "";
    const escaped = text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    return '<span style="color:' + inks[kind]
      + (style.bold.includes(kind) ? '; font-weight: bold' : '')
      + (style.slanted.includes(kind) ? '; font-style: italic' : '')
      + (underline ? '; text-decoration: underline' : '') + '">' + escaped + '</span>';
  }

  function markup(index: int, composing: string, cursor: int): string {
    const row = analysis?.rows[index];
    if (!row || !inks)
      return "";
    const offset = cursor - analysis.offsets[index];
    let insertAt = composing && offset >= 0 && offset <= row.text.length ? offset : -1;
    let html = '<div style="white-space: pre; margin: 0">';
    let start = 0;
    function paintSlice(end, kind) {
      if (insertAt >= start && insertAt < end) {
        html += span(row.text.slice(start, insertAt), kind, false) + span(composing, "plain", true);
        start = insertAt;
        insertAt = -1;
      }
      html += span(row.text.slice(start, end), kind, false);
      start = end;
    }
    // Tokens describe only classified ranges. Paint every gap from the source
    // as plain ink so indentation, interior tabs and trailing space survive.
    for (const token of Highlight.rowSpans(analysis, index, ids)) {
      paintSlice(token.start, "plain");
      paintSlice(token.end, token.kind);
    }
    paintSlice(row.text.length, "plain");
    if (insertAt >= 0)
      html += span(composing, "plain", true);
    return html + '</div>';
  }

  Timer {
    id: settleIds
    interval: 200
    onTriggered: root.ids = Highlight.declaredIds(root.analysis)
  }

  Repeater {
    model: root.source && root.mode ? Math.max(0, root.afterLastRow - root.firstRow) : 0
    delegate: TextEdit {
      id: row
      required property int index
      readonly property int rowIndex: root.firstRow + index
      objectName: "playgroundColourRow"
      y: root.rowBox(rowIndex).y
      width: root.width
      font: root.source?.font ?? Qt.font({})
      renderType: root.source?.renderType ?? TextEdit.QtRendering
      tabStopDistance: root.source?.tabStopDistance ?? 80
      horizontalAlignment: root.source?.horizontalAlignment ?? TextEdit.AlignLeft
      textFormat: TextEdit.RichText
      wrapMode: TextEdit.NoWrap
      readOnly: true
      selectByMouse: false
      activeFocusOnPress: false
      focusPolicy: Qt.NoFocus
      Accessible.ignored: true
      readonly property string composing: root.source?.preeditText ?? ""
      text: root.markup(rowIndex, composing, composing ? root.source.cursorPosition : -1)
    }
  }
}

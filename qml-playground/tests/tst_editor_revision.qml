pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/CardState.js" as Card
import "../editor/Documents.js" as Documents
import "../editor/SourceMarkers.js" as Markers

Item {
  id: fixture
  width: 820
  height: 620
  readonly property string fixtureSource: "import QtQuick\nItem {\n  property int answer: 42\n}\n"
  readonly property string fixturePart: "answer"

  Component {
    id: editorFixture
    Editor.CodeEditor {
      id: editor
      width: 800
      height: 600
      theme: EditorTestTheme
      readonly property var tab: ({request: "source", key: "workspace", file: "BarWidget.qml", text: fixture.fixtureSource})
      documentState: ({tabs: [tab], active: tab.request})
      diagnostic: null
      readPart: (_key, _location, target) => target.path === fixture.fixturePart ? {state: "value", value: 42} : null
      onTextEdited: (request, text) => {
        editor.documentState = ({tabs: [Object.assign({}, editor.tab, {text})], active: request});
      }
    }
  }

  TestCase {
    name: "EditorRevision"
    when: windowShown

    function test_textRevisionAndCache() {
      const cache = {};
      const initial = Markers.noteTextRevision(null, "Item { width: 1 }");
      compare(Markers.noteTextRevision(initial, initial.text), initial);
      const analysis = Markers.analysisFor(cache, initial);
      compare(Markers.analysisFor(cache, initial), analysis);
      verify(analysis.declarations === analysis.declarations);
      compare(cache.declarationScans, 1);

      const changed = Markers.noteTextRevision(initial, "\nItem { width: 2 }");
      compare(changed.number, initial.number + 1);
      const next = Markers.analysisFor(cache, changed);
      verify(next !== analysis);
      compare(cache.declarationScans, 1, "A new revision does not eagerly scan");
      compare(next.declarations[0].line, 2);
      compare(cache.declarationScans, 2);
      compare(next.lineOffset(2), 1);
      compare(next.positionAt(changed.text.indexOf("width")), {line: 2, column: 8});
    }

    function test_cardTargetUsesSuppliedAnalysis() {
      const text = "\r\nItem { width: 1 }";
      const analysis = Markers.analysisFor({}, Markers.noteTextRevision(null, text));
      const offset = text.indexOf("width");
      const original = Card.targetAt("Panel.qml", text, offset);
      verify(original);
      compare(Card.targetAt("Panel.qml", text, offset, analysis), original);

      // An unusable raw buffer cannot produce tokens. Its coordinates still
      // match the supplied analysis; only the latter can resolve this part.
      const untokenizable = text + " /*";
      compare(Card.targetAt("Panel.qml", untokenizable, offset), null);
      const cached = Card.targetAt("Panel.qml", untokenizable, offset, analysis);
      compare(cached?.part, original.part);
      compare(cached?.location, original.location);
    }

    function test_fiveRenderedEdits() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const source = editor.source;
      const card = findChild(editor, "playgroundValueCard");
      const changes = createTemporaryObject(editedSpy, fixture, {target: editor});
      verify(source && card && changes.valid);
      mouseMove(fixture, fixture.width - 1, fixture.height - 1);
      const firstRevision = editor.textRevision;
      const scans = editor.analysisCache.declarationScans ?? 0;

      for (let edit = 1; edit <= 5; ++edit) {
        mouseMove(fixture, fixture.width - 1, fixture.height - 1);
        source.insert(0, "// edit\n");
        compare(editor.textRevision, firstRevision + edit);
        compare(changes.count, edit);
        // The native highlighter can notify without changing bytes.
        source.textChanged();
        source.textChanged();
        compare(editor.textRevision, firstRevision + edit);
        compare(changes.count, edit);

        const offset = source.text.indexOf(fixture.fixturePart);
        const target = editor.targetAt(offset);
        compare(target?.expression, fixture.fixturePart);
        compare(target.part.start, offset);
        const box = editor.partBox(target, editor);
        const point = Qt.point(box.x + 2, box.y + box.height / 2);
        const expectedLine = fixture.fixtureSource.slice(0, fixture.fixtureSource.indexOf("Item {")).split("\n").length + edit;
        compare(editor.hoverLocation(true, point), `BarWidget.qml:${expectedLine}`);
        mouseMove(editor, point.x, point.y);
        tryCompare(card, "visible", true);
        compare(card.model.path, fixture.fixturePart);
        compare(editor.analysisCache.declarationScans, scans + edit);
      }
      const errorLine = findChild(editor, "playgroundErrorLine");
      editor.diagnostic = {line: 5};
      compare(errorLine.offset, Documents.lineOffset(source.text, 5));
      compare(editor.analysisCache.declarationScans, scans + 5);
    }
  }

  Component {
    id: editedSpy
    SignalSpy { signalName: "textEdited" }
  }
}

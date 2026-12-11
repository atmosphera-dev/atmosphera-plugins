pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  id: fixture
  width: 600
  height: 330
  readonly property string sourceText: "import QtQuick\nItem {\n  property int answer: 42\n  property int second: 17\n}\n"
  readonly property var tab: ({request: "value", key: "clock", file: "Panel.qml", text: sourceText})

  Component {
    id: editorFixture
    Editor.CodeEditor {
      width: 580
      height: 320
      theme: EditorTestTheme
      documentState: ({tabs: [fixture.tab], active: fixture.tab.request})
      diagnostic: null
      readPart: (_key, _location, target) => target.path === "answer" || target.path === "second"
        ? {state: "value", value: target.path === "answer" ? 42 : 17, part: {declaredType: "int"}} : null
    }
  }

  SignalSpy { id: copies; signalName: "valueCopied" }
  Component {
    id: stubGlyph
    Editor.ValueGlyphContent { objectName: "stubGlyph" }
  }
  Component {
    id: glyphFixture
    Editor.ValueGlyph { icon: "copy"; pointSize: 14; color: "red" }
  }
  Component {
    id: storedFixture
    Editor.ValueEntry {
      width: 320
      height: implicitHeight
      theme: EditorTestTheme
      codeFont: Qt.font({family: "monospace", pixelSize: 14})
      row: ({kind: "stored", name: "Stored inside", text: "1796083200000", type: "number", copy: "1796083200000",
        note: "milliseconds since January 1, 1970 (UTC)"})
    }
  }

  TestCase {
    name: "ValueCard"
    when: windowShown

    function walk(editor, from, to) {
      const steps = Math.ceil(Math.hypot(to.x - from.x, to.y - from.y) / 2);
      for (let i = 1; i <= steps; ++i) {
        mouseMove(editor, from.x + (to.x - from.x) * i / steps, from.y + (to.y - from.y) * i / steps, 1);
        compare(editor.cardModel?.path, "answer");
      }
    }

    function test_cardDoesNotOpenUnderCoverDrawer() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      if (editor["inspectionCover"] !== undefined)
        editor["inspectionCover"] = 360;
      const part = editor.partBox(editor.targetAt(fixture.sourceText.indexOf("answer")), editor);
      const edge = editor.width - 360;
      verify(part.x + 2 < edge);
      const card = findChild(editor, "playgroundValueCard");
      mouseMove(editor, part.x + 2, part.y + part.height / 2);
      tryCompare(card, "visible", true);
      verify(card.x + card.width + EditorTestTheme.marginS <= edge, "The drawer covers the code, not the card");
      compare(editor.width, 580);
      const row = findChild(card, "playgroundValueCopy");
      walk(editor, Qt.point(part.x + 2, part.y + part.height / 2), row.mapToItem(editor, row.width / 2, row.height / 2));
      copies.target = editor;
      copies.clear();
      mouseClick(row, row.width / 2, row.height / 2);
      compare(copies.count, 1);
    }

    function test_mountGlyph() {
      const slot = createTemporaryObject(glyphFixture, fixture);
      verify(slot);
      slot.mount(stubGlyph);
      const icon = findChild(slot, "stubGlyph");
      verify(icon);
      compare(icon.icon, "copy");
      slot.icon = "check";
      compare(icon.icon, "check");
      compare(icon.pointSize, 14);
      compare(icon.color, "#ff0000");
    }

    function test_storedExplanationStaysReadable() {
      const entry = createTemporaryObject(storedFixture, fixture);
      verify(entry && waitForRendering(entry));
      const note = findChild(entry, "playgroundStoredNote");
      verify(note && note.width > 0 && note.lineCount > 1);
      verify(!note.truncated);
      verify(note.contentWidth <= note.width + 1, `Stored note content is ${note.contentWidth}px in a ${note.width}px slot`);
    }

    function test_hoverPlacementAndCopy() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      copies.target = editor;
      copies.clear();
      const offset = fixture.sourceText.indexOf("answer");
      const target = editor.targetAt(offset);
      compare(target.path, "answer");
      const part = editor.partBox(target, editor);
      const card = findChild(editor, "playgroundValueCard");
      mouseMove(editor, part.x + 2, part.y + part.height / 2);
      tryCompare(card, "visible", true);
      compare(card.model.path, "answer");
      compare(card.y, part.y + part.height + EditorTestTheme.marginXS);
      compare(card.x + 2 * EditorTestTheme.marginM, part.x);
      const row = findChild(card, "playgroundValueCopy");
      verify(row);
      walk(editor, Qt.point(part.x + 2, part.y + part.height / 2), row.mapToItem(editor, row.width / 2, row.height / 2));
      tryCompare(row, "hovered", true);
      const cursor = editor.source.cursorPosition;
      mouseClick(row, row.width / 2, row.height / 2);
      compare(copies.count, 1);
      compare(copies.signalArguments[0][0], "42");
      compare(editor.source.cursorPosition, cursor);
      verify(card.visible);
      compare(editor.copiedKey, "value:42");
      mouseMove(fixture, 598, 325);
      tryCompare(card, "visible", false);
      compare(editor.lastCloseReason, "left card");
      compare(editor.copiedKey, "");
    }

    function test_ctrlIAndEscapePreserveSelection() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      copies.target = editor;
      copies.clear();
      const source = editor.source;
      const offset = fixture.sourceText.indexOf("answer");
      source.forceActiveFocus();
      source.select(offset, offset + 3);
      const cursor = source.cursorPosition;
      keyClick(Qt.Key_I, Qt.ControlModifier);
      const card = findChild(editor, "playgroundValueCard");
      tryCompare(card, "visible", true);
      const row = findChild(card, "playgroundValueCopy");
      tryCompare(row, "activeFocus", true);
      keyClick(Qt.Key_C, Qt.ControlModifier);
      compare(copies.count, 1);
      compare(copies.signalArguments[0][0], "42");
      keyClick(Qt.Key_Escape);
      tryCompare(card, "visible", false);
      verify(source.activeFocus);
      compare(source.cursorPosition, cursor);
      compare(source.selectedText, "ans");
      compare(source.text, fixture.sourceText);
    }
  }
}

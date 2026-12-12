pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/CardState.js" as Card
import "../editor/Documents.js" as Documents

Item {
  id: fixture
  width: 600
  height: 330
  readonly property string sourceText: "import QtQuick\nItem {\n  property int answer: 42\n  property int second: 17\n  property int third: 3\n}\n"
  readonly property var tab: ({request: "value", key: "clock", file: "Panel.qml", text: sourceText})

  Component {
    id: editorFixture
    Editor.CodeEditor {
      id: editor
      property bool answerAvailable: true
      width: 580
      height: 320
      theme: EditorTestTheme
      documentState: ({tabs: [fixture.tab], active: fixture.tab.request})
      diagnostic: null
      readPart: (_key, _location, target) => {
        if (target.path === "answer" && !editor.answerAvailable)
          return null;
        const value = ({answer: 42, second: 17, third: 3})[target.path];
        return value === undefined ? null : {state: "value", value, part: {declaredType: "int"}};
      }
    }
  }

  Component {
    id: linkEditorFixture
    Editor.CodeEditor {
      id: editor
      required property string destination
      width: 580
      height: 320
      theme: EditorTestTheme
      diagnostic: null
      documentState: ({tabs: [fixture.tab, {request: "flags", key: "clock", file: "Flags.qml", text: fixture.sourceText}],
        active: fixture.tab.request})
      readPart: () => ({state: "value", value: {answer: 42}, part: {
        reflectionSafe: true, declaration: {file: editor.destination, line: 3}
      }})
      onInspectFileRequested: link => {
        editor.documentState = Documents.select(editor.documentState, "clock", link.file, "Clock", 0).state;
        editor.jumpToLine(link.line);
      }
    }
  }

  Component {
    id: memberEditorFixture
    Editor.CodeEditor {
      width: 580
      height: 320
      theme: EditorTestTheme
      diagnostic: null
      documentState: ({tabs: [Object.assign({}, fixture.tab, {text: "Item { width: root.theme.width }"})], active: fixture.tab.request})
      property var reads: []
      readPart: (_key, _location, target) => {
        reads.push(target.path);
        return target.path === "root.theme" ? {state: "value", value: {width: 42, height: 14}, part: {reflectionSafe: true}}
          : {state: "value", value: 42};
      }
      onDetailsRequested: closeCard(false, "details")
    }
  }

  SignalSpy { id: copies; signalName: "valueCopied" }
  SignalSpy { id: details; signalName: "detailsRequested" }
  SignalSpy { id: codePress; signalName: "codePressed" }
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

    function test_codePressKeepsCursorPlacement() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const source = editor.source;
      codePress.target = editor;
      verify(codePress.valid);
      codePress.clear();
      source.cursorPosition = 0;
      const offset = fixture.sourceText.indexOf("answer");
      const box = source.positionToRectangle(offset);
      const x = Math.round(box.x), y = Math.round(box.y + box.height / 2);
      compare(source.positionAt(x, y), offset);
      mousePress(source, x, y);
      const atPress = codePress.count;
      mouseRelease(source, x, y);
      compare(atPress, 1);
      compare(codePress.count, 1);
      compare(source.cursorPosition, offset);
      verify(source.activeFocus);
    }

    function walk(editor, from, to, path = "answer") {
      const steps = Math.ceil(Math.hypot(to.x - from.x, to.y - from.y) / 2);
      for (let i = 1; i <= steps; ++i) {
        mouseMove(editor, from.x + (to.x - from.x) * i / steps, from.y + (to.y - from.y) * i / steps, 1);
        compare(editor.cardModel?.path, path);
      }
    }

    function partPoint(editor, path) {
      const part = editor.partBox(editor.targetAt(fixture.sourceText.indexOf(path)), editor);
      return Qt.point(Math.round(part.x + 2), Math.round(part.y + part.height / 2));
    }

    function test_sweepAfterCloseAndRest() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const card = findChild(editor, "playgroundValueCard");
      const third = partPoint(editor, "third");
      mouseMove(editor, third.x, third.y);
      tryCompare(card, "visible", true);
      mouseMove(fixture, 598, 325);
      tryCompare(card, "visible", false);

      for (const path of ["answer", "second", "third"]) {
        const point = partPoint(editor, path);
        mouseMove(editor, point.x, point.y);
        compare(card.visible, false, `A moving pointer must not open ${path}`);
      }
      wait(Card.dwell / 2);
      compare(card.visible, false);
      tryCompare(card, "visible", true);
      compare(card.model.path, "third");
    }

    function test_otherPartClosesThenWaitsForRest() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const card = findChild(editor, "playgroundValueCard");
      const second = partPoint(editor, "second");
      mouseMove(editor, second.x, second.y);
      tryCompare(card, "visible", true);
      compare(card.model.path, "second");

      const answer = partPoint(editor, "answer");
      compare(editor.pointerZone(answer), "");
      mouseMove(editor, answer.x, answer.y);
      compare(card.visible, false);
      compare(editor.lastCloseReason, Card.closeReasons.otherPart);
      wait(Card.dwell / 2);
      compare(card.visible, false);
      tryCompare(card, "visible", true);
      compare(card.model.path, "answer");
    }

    function test_returnToUnavailablePartReplacesPendingDwell() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const card = findChild(editor, "playgroundValueCard");
      const answer = partPoint(editor, "answer");
      const second = partPoint(editor, "second");
      mouseMove(fixture, 598, 325);
      mouseMove(editor, answer.x, answer.y);
      tryCompare(card, "visible", true);
      compare(card.model.path, "answer");

      editor.answerAvailable = false;
      ++editor.inspectionRevision;
      tryCompare(card, "visible", false);
      compare(editor.cardModel, null);
      compare(editor.cardTarget.path, "answer");

      const opened = [];
      editor.cardModelChanged.connect(() => {
        if (editor.cardModel)
          opened.push(editor.cardModel.path);
      });
      mouseMove(editor, second.x, second.y);
      compare(editor.pendingCard?.path, "second");
      mouseMove(editor, answer.x, answer.y);
      compare(card.visible, false);
      const pendingAfterReturn = editor.pendingCard?.path;
      editor.answerAvailable = true;
      tryCompare(card, "visible", true);
      compare(opened, ["answer"]);
      compare(card.model.path, "answer");
      compare(pendingAfterReturn, "answer");
    }

    function test_stayingOnUnavailablePartPreservesRefresh() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const card = findChild(editor, "playgroundValueCard");
      const answer = partPoint(editor, "answer");
      mouseMove(fixture, 598, 325);
      mouseMove(editor, answer.x, answer.y);
      tryCompare(card, "visible", true);
      compare(card.model.path, "answer");

      editor.answerAvailable = false;
      ++editor.inspectionRevision;
      tryCompare(card, "visible", false);
      compare(editor.cardModel, null);
      const retained = editor.cardTarget;
      compare(retained.path, "answer");
      mouseMove(editor, answer.x + 2, answer.y);
      verify(editor.cardTarget === retained);
      compare(editor.pendingCard, null);

      editor.answerAvailable = true;
      ++editor.inspectionRevision;
      tryCompare(card, "visible", true);
      verify(editor.cardTarget === retained);
      compare(card.model.path, "answer");
    }

    function test_partOfActivation_data() {
      return [{tag: "click", keyboard: false}, {tag: "enter", keyboard: true}];
    }

    function test_partOfActivation(data) {
      const editor = createTemporaryObject(memberEditorFixture, fixture);
      verify(editor && waitForRendering(editor));
      details.target = editor;
      details.clear();
      const source = editor.source;
      const offset = source.text.lastIndexOf("width");
      // The part's rectangle spans the whole chain; point at the last token.
      const letter = source.positionToRectangle(offset + 1);
      const start = source.mapToItem(editor, letter.x + 2, letter.y + letter.height / 2);
      if (data.keyboard) {
        source.forceActiveFocus();
        source.cursorPosition = offset;
        keyClick(Qt.Key_I, Qt.ControlModifier);
      } else {
        mouseMove(editor, start.x, start.y);
      }
      const card = findChild(editor, "playgroundValueCard");
      tryCompare(card, "visible", true);
      compare(editor.reads, ["root.theme.width", "root.theme"]);
      editor.refreshCard();
      compare(editor.reads, ["root.theme.width", "root.theme", "root.theme.width", "root.theme"]);
      const row = findChild(card, "playgroundValue-Part of");
      verify(row);
      if (data.keyboard) {
        tryCompare(row, "activeFocus", true);
        keyClick(Qt.Key_Tab);
        verify(!row.activeFocus);
        keyClick(Qt.Key_Tab);
        tryCompare(row, "activeFocus", true);
        keyClick(Qt.Key_Return);
      } else {
        walk(editor, start, row.mapToItem(editor, row.width / 2, row.height / 2), "root.theme.width");
        tryCompare(row, "hovered", true);
        mouseClick(row, row.width / 2, row.height / 2);
      }
      compare(details.count, 1);
      const args = details.signalArguments[0];
      compare(args[0].path, "root.theme");
      compare(args[0].key, "clock");
      compare(args[2], data.keyboard);
      compare(args[3], 'root.theme:p:"width"');
      compare(card.visible, false);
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

    function test_declaredInCloseReason_data() {
      return [
        {tag: "different-loaded-tab", destination: "Flags.qml"},
        {tag: "same-tab", destination: "Panel.qml"}
      ];
    }

    function test_declaredInCloseReason(data) {
      const editor = createTemporaryObject(linkEditorFixture, fixture, {destination: data.destination});
      verify(editor && waitForRendering(editor));
      compare(editor.source.fileName, "Panel.qml");
      editor.source.cursorPosition = 0;
      editor.openCard(editor.targetAt(fixture.sourceText.indexOf("answer")), false);
      const card = findChild(editor, "playgroundValueCard");
      tryCompare(card, "visible", true);
      compare(editor.lastCloseReason, "");
      const row = findChild(card, "playgroundValue-Declared in");
      verify(row);
      compare(row.row.link.file, data.destination);
      compare(row.row.link.line, 3);
      row.clicked();
      compare(editor.source.fileName, data.destination);
      compare(editor.source.cursorPosition, fixture.sourceText.indexOf("  property int answer"));
      compare(card.visible, false);
      compare(editor.lastCloseReason, "link");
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

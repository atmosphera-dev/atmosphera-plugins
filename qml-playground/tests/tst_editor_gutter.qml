pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/Documents.js" as Documents

Item {
  id: fixture
  width: 340
  height: 240

  readonly property string text: Array.from({length: 30}, function makeLine(_value, index) {
    return `const line${index + 1} = "${"0123456789".repeat(12)}";`;
  }).join("\n")
  readonly property var theme: ({uiScaleRatio: 1, marginL: 12, mSurface: "#212121", mOnSurface: "white",
    mOnSurfaceVariant: "lightgray", mError: "red", mPrimary: "blue", mOnPrimary: "white"})

  Component {
    id: editorFixture
    Editor.CodeEditor {
      anchors.fill: parent
      theme: fixture.theme
      readonly property var tab: ({request: Documents.issueTabToken(), file: "module.js", text: fixture.text})
      documentState: ({tabs: [tab], active: tab.request})
      diagnostic: ({line: 22})
    }
  }
  TestCase {
    name: "EditorGutter"
    when: windowShown

    function lineTop(textItem: TextEdit, line: int): real {
      const offset = Documents.lineOffset(textItem.text, line);
      const box = textItem.positionToRectangle(offset);
      return textItem.mapToItem(fixture, 0, box.y).y;
    }

    function test_sourceGutterStaysFixedAndTracksTheErrorLine() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor);
      const source = findChild(editor, "playgroundCodeText");
      const gutter = findChild(editor, "playgroundCodeGutter");
      const highlight = findChild(editor, "playgroundErrorLine");
      verify(source && gutter && highlight);
      verify(waitForRendering(source));
      const gutterXPx = gutter.mapToItem(fixture, 0, 0).x;
      const sourcePosition = source.mapToItem(fixture, 0, 0);
      compare(gutter.text.split("\n").slice(2, 5), ["3", "4", "5"]);
      compare(lineTop(gutter, 3), lineTop(source, 3));

      mouseWheel(editor, 200, 100, -480, 0);
      tryVerify(function codeScrolledHorizontally() { return source.mapToItem(fixture, 0, 0).x < sourcePosition.x; });
      compare(gutter.mapToItem(fixture, 0, 0).x, gutterXPx, "Horizontal scrolling moved the gutter");
      compare(lineTop(source, 3), lineTop(gutter, 3));

      // Keep native mouse selection after the origin of the text moves offscreen.
      mouseClick(editor, 100, 64);
      verify(source.activeFocus);
      const selectionStart = source.cursorPosition;
      mouseClick(editor, 160, 64, Qt.LeftButton, Qt.ShiftModifier);
      verify(source.selectionEnd > selectionStart);
      compare(source.selectedText, fixture.text.slice(selectionStart, source.selectionEnd));

      mouseWheel(editor, 200, 100, 0, -480);
      tryVerify(function codeScrolledVertically() { return source.mapToItem(fixture, 0, 0).y < sourcePosition.y; });
      compare(lineTop(gutter, 14), lineTop(source, 14));
      compare(gutter.mapToItem(fixture, 0, 0).x, gutterXPx);

      verify(editor.jumpToLine(22));
      compare(source.text, fixture.text);
      compare(source.cursorPosition, Documents.lineOffset(fixture.text, 22));
      verify(source.activeFocus);
      const errorYPx = highlight.mapToItem(fixture, 0, 0).y;
      compare(errorYPx, lineTop(gutter, 22));
      verify(errorYPx >= 0 && errorYPx + highlight.height <= editor.height);
      compare(source.mapToItem(fixture, 0, 0).x, sourcePosition.x);
    }
  }
}

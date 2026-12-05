import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/Documents.js" as Documents

Item {
  width: 280
  height: 160

  Component {
    id: editorFixture
    Editor.CodeEditor {
      width: 280
      height: 160
      theme: ({uiScaleRatio: 1, marginL: 12, mSurface: "#212121", mOnSurface: "white",
        mOnSurfaceVariant: "lightgray", mError: "red", mPrimary: "blue", mOnPrimary: "white"})
      fileName: "module.js"
      sourceText: Array.from({length: 80}, (_, index) => `// ${index}`).join("\n")
      diagnostic: ({line: 76})
    }
  }

  TestCase {
    id: tests
    name: "DiagnosticNavigation"
    when: windowShown

    function test_jumpToLine_revealsOffscreenErrorWithoutEditing() {
      const editor = createTemporaryObject(editorFixture, tests.parent);
      verify(editor);
      const source = findChild(editor, "playgroundCodeText");
      const highlight = findChild(editor, "playgroundErrorLine");
      const original = source.text;
      source.insert(0, "// ");
      const edited = source.text;
      verify(source.canUndo);
      verify(highlight.mapToItem(editor, 0, 0).y >= editor.height);

      verify(editor.jumpToLine(76));
      compare(source.cursorPosition, Documents.lineOffset(edited, 76));
      verify(source.activeFocus);
      verify(highlight.visible);
      const y = highlight.mapToItem(editor, 0, 0).y;
      verify(y >= 0 && y + highlight.height <= editor.height);
      compare(source.text, edited);
      source.undo();
      compare(source.text, original);
      verify(!source.canUndo);
    }

    function test_jumpToLine_refusesInvalidLocations() {
      const editor = createTemporaryObject(editorFixture, tests.parent);
      verify(editor);
      const source = findChild(editor, "playgroundCodeText");
      const before = source.text;
      compare(source.cursorPosition, 0);
      verify(!editor.jumpToLine(0));
      verify(!editor.jumpToLine(81));
      compare(source.cursorPosition, 0);
      compare(editor.contentY, 0);
      compare(source.text, before);
      verify(!source.canUndo);
    }

    function test_diagnosticTarget_usesPluginFileAndTabIdentity() {
      const tab = {key: "catalog:weather", file: "Forecast.js", request: {}};
      const error = {relativeFile: tab.file, line: 5};
      verify(Documents.diagnosticTarget(tab, tab.key, error) === tab.request);
      compare(Documents.diagnosticTarget(tab, "catalog:clock", error), null);
      compare(Documents.diagnosticTarget(tab, tab.key, {relativeFile: "Other.js"}), null);
      compare(Documents.diagnosticTarget(null, tab.key, error), null);
    }
  }
}

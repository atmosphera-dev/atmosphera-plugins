import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/Documents.js" as Documents
import "../Preview.js" as Preview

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

    function test_previewDiagnostics_promoteLinkedScriptError() {
      const root = "/candidate dir/plugin:weather";
      const panel = {relativeFile: "Panel.qml", line: 6, column: 1,
        message: "Script file:///candidate%20dir/plugin%3Aweather/modules/Forecast.js unavailable"};
      const forecast = {relativeFile: "modules/Forecast.js", line: 5, column: 44, message: "Expected token `,'"};
      const bar = Object.assign({}, panel, {relativeFile: "BarWidget.qml", line: 5});
      const feedback = Preview.feedback({generation: 1, root}, [
        {generation: 1, status: "failed", errors: [bar, forecast]},
        {generation: 1, status: "failed", errors: [panel, forecast]}
      ]);
      const error = Preview.diagnostic(feedback.errors, "Panel.qml");
      compare(error.relativeFile, forecast.relativeFile);
      compare(error.line, 5);
      compare(error.column, 44);
      compare(error.message, forecast.message);
      compare(error.importer.relativeFile, "Panel.qml");
      compare(error.importer.line, 6);
      compare(error.importer.column, 1);
      compare(Preview.diagnostic(feedback.errors, "BarWidget.qml").importer.relativeFile, "BarWidget.qml");
      compare(Preview.diagnostic(feedback.errors, forecast.relativeFile).relativeFile, forecast.relativeFile);
    }

    function test_previewDiagnostics_leaveUnlinkedErrorsAlone() {
      const root = "/candidate";
      const panel = {relativeFile: "Panel.qml", line: 6, column: 1,
        message: "Script file:///other/modules/Forecast.js unavailable"};
      const forecast = {relativeFile: "modules/Forecast.js", line: 5, column: 44, message: "Expected token `,'"};
      const fileOnly = {relativeFile: "modules/Forecast.js", message: "Could not load"};
      const own = {relativeFile: "Panel.qml", line: 16, column: 8, message: "Expected token `)'"};
      compare(Preview.parseDiagnosticChains([panel, forecast], root), [panel, forecast]);
      const importer = Object.assign({}, panel, {message: "Script file:///candidate/modules/Forecast.js unavailable"});
      compare(Preview.parseDiagnosticChains([importer, fileOnly], root), [importer, fileOnly]);
      compare(Preview.diagnostic(Preview.parseDiagnosticChains([importer], root), "Panel.qml"), importer);
      compare(Preview.diagnostic(Preview.parseDiagnosticChains([importer, forecast, own], root), "Panel.qml"), own);
    }
  }
}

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
      property var fixtureDocument: ({request: Documents.issueTabToken(), file: "module.js",
        text: Array.from({length: 80}, (_, index) => `// ${index}`).join("\n")})
      width: 280
      height: 160
      theme: EditorTestTheme
      documentState: ({tabs: [fixtureDocument], active: fixtureDocument.request})
      diagnostic: ({line: 76})
    }
  }

  Component {
    id: editFixture
    Editor.CodeEditor {
      property Item closedEditorWitness
      documentState: Documents.empty()
      property bool unwrapToken: false
      signal relayedEdit(var request, string text)
      width: 280
      height: 160
      theme: EditorTestTheme
      diagnostic: null
      // Model both QVariant signal transports without depending on the Qt patch version.
      onTextEdited: (request, text) => relayedEdit(unwrapToken ? JSON.parse(JSON.stringify(request)) : request, text)
      onRelayedEdit: (request, text) => documentState = Documents.edit(documentState, request, text)
    }
  }

  Component {
    id: diagnosticFixture
    Editor.DiagnosticButton { text: "Weather.js:5:44" }
  }

  SignalSpy { id: activated; signalName: "clicked" }

  TestCase {
    id: tests
    name: "DiagnosticNavigation"
    when: windowShown

    function test_editSignalKeepsTabModelInSync_data() {
      return [{tag: "preserved identity", unwrapToken: false}, {tag: "unwrapped copy", unwrapToken: true}];
    }

    function test_editSignalKeepsTabModelInSync(data) {
      const editor = createTemporaryObject(editFixture, tests.parent, {unwrapToken: data.unwrapToken});
      verify(editor);
      const opened = Documents.select(editor.documentState, "catalog:clock", "Panel.qml", "Clock", "installed");
      editor.documentState = opened.state;
      compare(editor.source, null);
      editor.documentState = Documents.settle(editor.documentState, opened.read, {ok: true, value: "// shipped"});
      const source = editor.source;
      verify(source);
      source.forceActiveFocus();
      keyClick(Qt.Key_Home);
      keyClick(Qt.Key_Space);
      compare(source.text, " // shipped");
      compare(editor.documentState.tabs[0].text, source.text, "a visible edit must reach the active tab model");
      compare(editor.source, source);

      source.undo();
      compare(editor.documentState.tabs[0].text, "// shipped");
      compare(editor.source, source);

      const refreshed = Documents.refresh(editor.documentState, () => "restored");
      editor.documentState = Documents.settle(refreshed.state, refreshed.reads[0].read, {ok: true, value: "// restored"});
      verify(editor.source !== source);
      source.insert(0, "retired source");
      compare(editor.documentState.tabs[0].text, "// restored");

      const oldToken = editor.documentState.active;
      editor.documentState = Documents.close(editor.documentState, oldToken);
      const reopened = Documents.select(editor.documentState, "catalog:clock", "Panel.qml", "Clock", "installed");
      editor.documentState = Documents.settle(reopened.state, reopened.read, {ok: true, value: "// reopened"});
      editor.textEdited(oldToken, "stale edit");
      compare(editor.documentState.tabs[0].text, "// reopened");
    }

    function test_switchingTabsPreservesNativeHistory() {
      const editor = createTemporaryObject(editFixture, tests.parent);
      const first = Documents.select(editor.documentState, "catalog:clock", "One.js", "Clock", "installed");
      editor.documentState = Documents.settle(first.state, first.read, {ok: true, value: "const one = 1;\n"});
      const source = editor.source;
      source.insert(0, "// edit\n");
      verify(source.canUndo);
      const second = Documents.select(editor.documentState, "catalog:clock", "Two.qml", "Clock", "installed");
      editor.documentState = Documents.settle(second.state, second.read, {ok: true, value: "import QtQuick\nItem {}\n"});
      const other = editor.source;
      verify(!source.visible && other.visible && !editor.canUndo && !editor.canRedo);
      const edit = "// edit\nconst one = 1;\n";
      other.insert(0, "/* second */\n");
      // Keep the highlighters attached to their own block queues while switching.
      for (let index = 0; index < 16; ++index) {
        wait(0);
        editor.documentState = Documents.select(editor.documentState, "catalog:clock", "One.js", "Clock", "installed").state;
        compare(editor.source, source);
        compare(source.text, edit);
        editor.documentState = Documents.select(editor.documentState, "catalog:clock", "Two.qml", "Clock", "installed").state;
        compare(editor.source, other);
        compare(other.text, "/* second */\nimport QtQuick\nItem {}\n");
      }
      editor.undo();
      compare(other.text, "import QtQuick\nItem {}\n");
      editor.documentState = Documents.select(editor.documentState, "catalog:clock", "One.js", "Clock", "installed").state;
      verify(editor.canUndo && !editor.canRedo, "switching to another open tab discarded the native Undo stack");
      editor.undo();
      compare(editor.source.text, "const one = 1;\n");
      verify(!editor.canUndo && editor.canRedo);
      editor.redo();
      compare(editor.source.text, edit);
      verify(editor.canUndo && !editor.canRedo);
      editor.closedEditorWitness = other;
      editor.documentState = Documents.close(editor.documentState, second.state.active);
      compare(other.parent, null);
      compare(editor.source, source);
      tryCompare(editor, "closedEditorWitness", null);
    }

    function test_repeatedSourceReplacementWhileHighlighting() {
      const first = {request: Documents.issueTabToken(), file: "One.js", text: "const value = 1;\n".repeat(100)};
      const second = {request: Documents.issueTabToken(), file: "Two.qml", text: "import QtQuick\nItem {\n" + "  Item {}\n".repeat(96) + "}\n"};
      const editor = createTemporaryObject(editorFixture, tests.parent, {fixtureDocument: first});
      verify(editor);
      let source = findChild(editor, "playgroundCodeText");
      for (let index = 0; index < 16; ++index) {
        // Let the highlighter populate block state, then change the state of the first
        // line and swap sources in the same turn, before queued rehighlighting drains.
        wait(0);
        source.insert(0, "/*");
        const retired = source;
        const text = retired.text;
        const target = index % 2 === 0 ? second : first;
        editor.fixtureDocument = target;
        source = findChild(editor, "playgroundCodeText");
        verify(source && source !== retired, "M9_HIGHLIGHT_LIFETIME: source swap reused its native document");
        compare(retired.text, text);
        compare(source.text, target.text);
      }
      // A same-tab source replacement (e.g. Library Restore) has the same contract.
      wait(0);
      source.insert(0, "/*");
      const previous = source;
      editor.fixtureDocument = Object.assign({}, first, {text: "const restored = true;\n"});
      source = findChild(editor, "playgroundCodeText");
      verify(source && source !== previous);
      compare(source.text, "const restored = true;\n");
      wait(0);
    }

    function test_diagnosticKeyboardSharesClick() {
      const editor = createTemporaryObject(editorFixture, tests.parent);
      const diagnostic = createTemporaryObject(diagnosticFixture, tests.parent);
      verify(editor && diagnostic);
      editor.diagnosticFocusTarget = diagnostic;
      activated.target = diagnostic;
      activated.clear();

      verify(editor.jumpToLine(1));
      const source = findChild(editor, "playgroundCodeText");
      const original = source.text;
      keyClick(Qt.Key_Tab);
      verify(diagnostic.activeFocus && diagnostic.visualFocus);
      compare(source.text, original);
      keyClick(Qt.Key_Return);
      compare(activated.count, 1);
      keyClick(Qt.Key_Enter);
      compare(activated.count, 2);

      diagnostic.enabled = false;
      verify(!diagnostic.activeFocusOnTab);
      activated.target = null;
    }

    function test_jumpToLine_revealsOffscreenErrorWithoutEditing() {
      const editor = createTemporaryObject(editorFixture, tests.parent);
      verify(editor);
      editor.textEdited.connect((request, text) => {
        verify(Documents.sameTabToken(editor.fixtureDocument.request, request));
        editor.fixtureDocument = Object.assign({}, editor.fixtureDocument, {text});
      });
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
      verify(y >= 0 && y + highlight.height <= editor.height,
        `line at ${y} + ${highlight.height} outside viewport ${editor.height} (scroll ${editor.contentY} of ${editor.contentHeight})`);
      compare(source.text, edited);
      source.undo();
      compare(source.text, original);
      compare(editor.fixtureDocument.text, original);
      compare(findChild(editor, "playgroundCodeText"), source);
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
      const tab = {key: "catalog:weather", file: "Forecast.js", request: Documents.issueTabToken()};
      const error = {relativeFile: tab.file, line: 5};
      verify(Documents.sameTabToken(tab.request, Documents.diagnosticTarget(tab, tab.key, error)));
      compare(Documents.diagnosticTarget(tab, "catalog:clock", error), null);
      compare(Documents.diagnosticTarget(tab, tab.key, {relativeFile: "Other.js"}), null);
      compare(Documents.diagnosticTarget(null, tab.key, error), null);
    }

    function test_inspectionJumpState_requiresOriginalActiveTab() {
      const key = "catalog:clock";
      const file = "Services/Clock.qml";
      const kind = "shell";
      const selection = Documents.select(Documents.empty(), key, file, "Clock", "installed", kind);
      const loading = selection.state.tabs[0];
      const request = Documents.inspectionTarget(loading, key, file, kind);
      compare(request, selection.state.active);
      compare(Documents.inspectionTarget(loading, key, file, "source"), null);
      const jump = {request, key, file, kind};
      compare(Documents.inspectionJumpState(loading, jump), "wait");
      const loaded = Documents.settle(selection.state, selection.read, {ok: true, value: "// clock"});
      compare(Documents.inspectionJumpState(loaded.tabs[0], jump), "ready");
      const other = Documents.select(loaded, key, "Other.qml", "Clock", "installed").state;
      compare(Documents.inspectionJumpState(other.tabs[Documents.activeIndex(other)], jump), "cancel");
      compare(Documents.inspectionJumpState(null, jump), "cancel");
      const reopened = Documents.select(Documents.close(loaded, request), key, file, "Clock", "installed", kind);
      compare(Documents.inspectionJumpState(reopened.state.tabs[0], jump), "cancel");
      const failed = Documents.settle(selection.state, selection.read, {ok: false});
      compare(Documents.inspectionJumpState(failed.tabs[0], jump), "cancel");
    }

    function test_diagnosticIdentity_survivesTabBindingsButRejectsStaleFeedback() {
      const key = "catalog:weather";
      const staged = {generation: 7};
      const error = {relativeFile: "Forecast.js", line: 5, column: 44, message: "Expected token `,'"};
      const state = {generation: 7, status: "failed", errors: [error]};
      const feedback = Preview.feedback(staged, [state]);
      const identity = Preview.diagnosticIdentity(key, feedback);
      verify(identity);
      compare(Preview.diagnosticIdentity(key, JSON.parse(JSON.stringify(feedback))), identity);
      verify(Preview.diagnosticIdentity("catalog:clock", feedback) !== identity);
      verify(Preview.diagnosticIdentity(key, Preview.feedback({generation: 8}, [
        Object.assign({}, state, {generation: 8})
      ])) !== identity);
      verify(Preview.diagnosticIdentity(key, Preview.feedback(staged, [
        Object.assign({}, state, {errors: [Object.assign({}, error, {line: 6})]})
      ])) !== identity);
      compare(Preview.diagnosticIdentity(key, Preview.feedback(staged, [])), "");
      compare(Preview.diagnosticIdentity(key, null), "");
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

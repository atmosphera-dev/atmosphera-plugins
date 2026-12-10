pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor
import "../editor/Documents.js" as Documents

Item {
  id: fixture
  width: 500
  height: 200

  readonly property string text: "import QtQuick\nItem {\n  Rectangle {}\n}\n" + "// outside the root\n".repeat(20)
  readonly property var first: ({request: "first", file: "First.qml", text: text})
  readonly property var second: ({request: "second", file: "Second.qml", text: text})

  Component {
    id: editorFixture
    Editor.CodeEditor {
      width: 400
      height: 140
      theme: ({uiScaleRatio: 1, marginL: 12, mSurface: "#212121", mOnSurface: "white",
        mOnSurfaceVariant: "lightgray", mError: "red", mPrimary: "blue", mOnPrimary: "white"})
      documentState: ({tabs: [fixture.first, fixture.second], active: fixture.first.request})
      diagnostic: null
    }
  }

  Component {
    id: otherWindow
    Window { width: 100; height: 100; visible: true }
  }

  TestCase {
    name: "HoverLocation"
    when: windowShown

    function sourcePoint(editor, line) {
      const source = editor.source;
      const box = source.positionToRectangle(Documents.lineOffset(source.text, line));
      return source.mapToItem(editor, box.x + 2, box.y + box.height / 2);
    }

    function test_caretDoesNotHighlightAfterLeaving() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const point = sourcePoint(editor, 3);
      mouseMove(editor, point.x, point.y);
      tryCompare(editor, "highlightLocation", "First.qml:3");
      mouseClick(editor, point.x, point.y);
      verify(editor.source.activeFocus);
      mouseMove(fixture, 450, point.y);
      tryCompare(editor, "highlightLocation", "");
      verify(editor.source.activeFocus);
    }

    function test_hoverLocation() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const point = sourcePoint(editor, 3);
      compare(editor.hoverLocation(true, point), "First.qml:3");
      compare(editor.hoverLocation(false, point), "");
      compare(editor.hoverLocation(true, Qt.point(0, point.y)), "", "The gutter is not code");
      compare(editor.hoverLocation(true, sourcePoint(editor, 1)), "", "An import has no declaration");
      compare(editor.hoverLocation(true, sourcePoint(editor, 5)), "", "Outside the root declaration");
    }

    function test_scrollChangesTheDeclarationUnderAStationaryPointer() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const point = sourcePoint(editor, 3);
      mouseMove(editor, point.x, point.y);
      tryCompare(editor, "highlightLocation", "First.qml:3");
      editor.contentY += sourcePoint(editor, 5).y - point.y;
      tryCompare(editor, "highlightLocation", "");
    }

    function test_switchingTabsClearsUntilThePointerMoves() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const point = sourcePoint(editor, 3);
      mouseMove(editor, point.x, point.y);
      tryCompare(editor, "highlightLocation", "First.qml:3");
      editor.documentState = ({tabs: editor.documentState.tabs, active: fixture.second.request});
      verify(waitForRendering(editor.source));
      compare(editor.highlightLocation, "");
      editor.documentState = ({tabs: editor.documentState.tabs, active: fixture.first.request});
      verify(waitForRendering(editor.source));
      compare(editor.highlightLocation, "", "Switching back must not restore an old hover");
      mouseMove(editor, point.x + 3, point.y);
      tryCompare(editor, "highlightLocation", "First.qml:3");
    }

    function test_windowDeactivationClears() {
      const editor = createTemporaryObject(editorFixture, fixture);
      verify(editor && waitForRendering(editor));
      const point = sourcePoint(editor, 3);
      mouseMove(editor, point.x, point.y);
      tryCompare(editor, "highlightLocation", "First.qml:3");
      const other = createTemporaryObject(otherWindow);
      verify(other);
      other.requestActivate();
      tryCompare(other, "active", true);
      verify(!fixture.Window.active);
      tryCompare(editor, "highlightLocation", "");
    }
  }
}

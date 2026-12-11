pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  width: 420
  height: 300

  Component {
    id: fixture
    Editor.ValueRows {
      id: list
      width: 400
      theme: EditorTestTheme
      codeFont: Qt.font({family: "monospace"})
      keyboard: true
      nativeTabOrder: true
      rows: [{kind: "where", key: "file", name: "Declared in", text: "Panel.qml", link: {file: "Panel.qml"}}, {kind: "filter"}].concat(matches)
      property var matches: [{kind: "member", key: "a", name: "height", copy: "1"}, {kind: "member", key: "b", name: "fontSize", copy: "2"}]
      filterControl: Component {
        TextInput {
          id: inputField
          objectName: "filterInput"
          height: 24
          activeFocusOnTab: true
          onTextEdited: list.matches = inputField.text ? [{kind: "member", key: "b", name: "fontSize", copy: "2"}] : [
            {kind: "member", key: "a", name: "height", copy: "1"}, {kind: "member", key: "b", name: "fontSize", copy: "2"}]
        }
      }
    }
  }

  TestCase {
    name: "ValueRows"
    when: windowShown

    function test_copyKey_data() {
      return [{tag: "card", nativeTabs: false}, {tag: "details", nativeTabs: true}];
    }

    function test_copyKey(row) {
      const list = createTemporaryObject(fixture, parent, {nativeTabOrder: row.nativeTabs});
      let dismissals = 0;
      let copied = "";
      list.escapeRequested.connect(() => ++dismissals);
      list.activated.connect(entry => { copied = entry.copy; });
      list.focusRow(2);
      verify(list.rowAt(2).control.activeFocus);
      keyClick(Qt.Key_C);
      compare(dismissals, row.nativeTabs ? 0 : 1);
      keyClick(Qt.Key_C, Qt.ControlModifier);
      compare(copied, "1");
      keyClick(Qt.Key_Escape);
      compare(dismissals, row.nativeTabs ? 1 : 2);
    }

    function test_foldKeepsFocusByKey_data() { return test_copyKey_data(); }

    function test_foldKeepsFocusByKey(row) {
      const list = createTemporaryObject(fixture, parent, {nativeTabOrder: row.nativeTabs});
      const folded = {kind: "member", key: "fold", name: "object", fold: true, open: false};
      const leading = {kind: "member", key: "other", name: "another", copy: "1"};
      const child = {kind: "member", key: "child", name: "value", copy: "2", depth: 1};
      list.matches = [folded];
      list.foldRequested.connect((key, open) => {
        compare(key, "fold");
        list.matches = open ? [leading, Object.assign({}, folded, {open}), child] : [folded];
      });
      list.focusRow(2);
      verify(list.rowAt(2).control.activeFocus);
      keyClick(Qt.Key_Right);
      tryVerify(() => list.rowAt(3)?.control.activeFocus === true);
      compare(list.rowAt(3).row.key, "fold");
      keyClick(Qt.Key_Left);
      tryVerify(() => list.rowAt(2)?.control.activeFocus === true);
      compare(list.rowAt(2).row.key, "fold");
    }

    function test_filterKeepsFocusAfterResultCountChanges() {
      const list = createTemporaryObject(fixture, parent);
      verify(list);
      const input = findChild(list, "filterInput");
      verify(input);
      mouseClick(input, 10, 10);
      tryCompare(input, "activeFocus", true);
      keyClick(Qt.Key_F);
      compare(list.matches.length, 1);
      compare(findChild(list, "filterInput") === input, true, "The result model must not replace the filter control");
      compare(input.activeFocus, true);
      for (const key of [Qt.Key_O, Qt.Key_N, Qt.Key_T]) {
        keyClick(key);
        compare(input.activeFocus, true);
      }
      compare(input.text, "font");
      for (let i = 0; i < 4; ++i)
        keyClick(Qt.Key_Backspace);
      compare(list.matches.length, 2);
      compare(input.activeFocus, true);
      compare(input.text, "");
    }
  }
}

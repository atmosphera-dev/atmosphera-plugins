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

    function test_copyMemberName_data() { return test_copyKey_data(); }

    function test_copyMemberName(data) {
      const list = createTemporaryObject(fixture, parent, {nativeTabOrder: data.nativeTabs});
      list.matches = [{kind: "member", key: "surface", name: "mSurface", text: '"#202124"',
        copy: '"#202124"', copyName: "root.theme.mSurface", type: "string"},
        {kind: "member", key: "lazy", name: "lazy", text: "not checked", copyName: "root.theme.lazy"}];
      verify(waitForRendering(list));
      const row = list.rowAt(2).control;
      const name = findChild(row, "playgroundMemberName");
      const value = findChild(row, "playgroundMemberValue");
      verify(name && value && name.width > 0 && value.width > 0);
      compare(row.accessibleLabel(row.row), 'Copy mSurface, "#202124", string, name root.theme.mSurface');
      const copies = [];
      list.activated.connect(entry => {
        if (entry.copy == null)
          return;
        copies.push(entry.copy);
        list.copiedKey = entry.key;
      });
      mouseMove(name, 5, name.height / 2);
      tryCompare(name, "text", "root.theme.mSurface");
      compare(row.highlight, false);
      mouseClick(name, 5, name.height / 2);
      compare(copies, ["root.theme.mSurface"]);
      verify(row.copied);
      list.copiedKey = "";
      mouseMove(value, value.width - 4, value.height / 2);
      tryCompare(name, "text", "mSurface:");
      compare(row.highlight, true);
      mouseClick(value, value.contentWidth / 2, value.height / 2);
      compare(copies, ["root.theme.mSurface", '"#202124"']);
      verify(row.copied);
      list.focusRow(2);
      keyClick(Qt.Key_Return);
      keyClick(Qt.Key_Return, Qt.ShiftModifier);
      compare(copies, ["root.theme.mSurface", '"#202124"', '"#202124"', "root.theme.mSurface"]);
      keyClick(Qt.Key_Down);
      verify(list.rowAt(3).control.activeFocus);
      keyClick(Qt.Key_Return, Qt.ShiftModifier);
      compare(copies[4], "root.theme.lazy");
    }

    function test_activateNameOnlyRow_data() {
      return [{tag: "click"}, {tag: "enter", key: Qt.Key_Return},
        {tag: "space", key: Qt.Key_Space}, {tag: "accessiblePress"}];
    }

    function test_activateNameOnlyRow(data) {
      const list = createTemporaryObject(fixture, parent);
      list.matches = [{kind: "member", key: "lazy", name: "lazy", text: "not checked", copyName: "root.theme.lazy"}];
      verify(waitForRendering(list));
      const row = list.rowAt(2).control;
      const copies = [];
      list.activated.connect(entry => copies.push([entry.key, entry.copy]));

      if (data.key) {
        list.focusRow(2);
        verify(row.activeFocus);
        keyClick(data.key);
      } else if (data.tag === "accessiblePress") {
        compare(row.Accessible.role, Accessible.Button);
        row.Accessible.pressAction();
      } else {
        const value = findChild(row, "playgroundMemberValue");
        mouseClick(value, value.width - 4, value.height / 2);
      }
      compare(copies, [["lazy", "root.theme.lazy"]]);
    }

    function test_fractionalMemberNameOnHover() {
      const list = createTemporaryObject(fixture, parent);
      const path = "root.theme.mSurface";
      list.matches = [{kind: "member", key: "surface", name: "mSurface", text: '"#202124"',
        copy: '"#202124"', copyName: path, type: "color"}];
      verify(waitForRendering(list));
      const row = list.rowAt(2).control;
      const name = findChild(row, "playgroundMemberName");
      name.font.pointSize = 10;
      mouseMove(parent, parent.width - 2, parent.height - 2);
      tryCompare(name, "text", "mSurface:");
      const compactWidth = name.width;

      mouseMove(name, 5, name.height / 2);
      tryCompare(name, "text", path);
      tryVerify(() => name.width > compactWidth && Number.isInteger(name.width));
      const implicit = name.implicitWidth;
      verify(!Number.isInteger(implicit), `Expected fractional implicit width, got ${implicit}`);
      tryCompare(name, "truncated", false, 5000, `Name needs ${implicit} px, got ${name.width}`);
    }

    function test_longMemberPathOnHover() {
      const list = createTemporaryObject(fixture, parent);
      const path = "root.appearance.theme.mSurface";
      const literal = '"a long value"';
      list.matches = [{kind: "member", key: "surface", name: "mSurface", text: literal,
        copy: literal, copyName: path, type: "string"}];
      verify(waitForRendering(list));
      const row = list.rowAt(2).control;
      const name = findChild(row, "playgroundMemberName");
      const value = findChild(row, "playgroundMemberValue");
      mouseMove(parent, parent.width - 2, parent.height - 2);
      tryCompare(name, "text", "mSurface:");
      const compactWidth = name.width;

      mouseMove(name, 5, name.height / 2);
      tryCompare(name, "text", path);
      verify(name.implicitWidth > 185 * row.unit);
      verify(waitForRendering(list));
      compare(name.text, path);
      tryCompare(name, "truncated", false);
      tryCompare(value, "truncated", true);

      list.width = 260;
      tryCompare(name, "truncated", true);
      verify(name.mapToItem(row, name.width, 0).x <= row.width - row.iconSlot);

      mouseMove(parent, parent.width - 2, parent.height - 2);
      tryCompare(name, "text", "mSurface:");
      tryCompare(name, "width", compactWidth);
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

import QtQuick
import QtQuick.Controls.Basic as Basic
import QtTest
import "../editor/PreviewFocus.js" as PreviewFocus

// Islands wired like IslandFrame. In "disabled" mode the content is disabled
// and the frame has no boundary handling: that Tab order is the baseline.
Item {
  id: root
  width: 600
  height: 200
  property string mode: "disabled"
  readonly property bool boundary: mode === "boundary"
  property int contentClicks: 0
  property int opened: 0
  property string typed: ""

  component Island: FocusScope {
    id: frame
    width: 120
    height: 60
    activeFocusOnTab: true
    property alias surface: surface
    property alias backSeat: backSeat
    property Item content: null
    Keys.onReturnPressed: ++root.opened
    Keys.onSpacePressed: ++root.opened
    Keys.onTabPressed: event => {
      if (root.boundary)
        PreviewFocus.forwardTab(event, frame, backSeat);
      else
        event.accepted = false;
    }

    Connections {
      target: frame.Window.window
      enabled: root.boundary
      function onActiveFocusItemChanged() {
        PreviewFocus.redirectFocus(target.activeFocusItem, surface, frame);
      }
    }

    Item {
      id: surface
      objectName: frame.objectName + ".surface"
      anchors.fill: parent
      enabled: root.boundary
    }

    Item {
      id: backSeat
      objectName: frame.objectName + ".seat"
      activeFocusOnTab: root.boundary
      Accessible.ignored: true
      onActiveFocusChanged: if (activeFocus) PreviewFocus.leaveBackSeat(backSeat, frame)
    }

    function mount() {
      content = contentComponent.createObject(null, {parent: surface, tag: objectName});
    }
  }

  Component {
    id: contentComponent

    Item {
      id: contentRoot
      property string tag
      property alias button: button
      property alias field: field
      property alias inner: inner
      width: 120
      height: 60

      Row {
        Basic.Button {
          id: button
          objectName: contentRoot.tag + ".button"
          text: "b"
          focusPolicy: Qt.StrongFocus
          onClicked: ++root.contentClicks
        }
        Basic.TextField {
          id: field
          objectName: contentRoot.tag + ".field"
          focus: true
          width: 30
          onTextEdited: root.typed += text
        }
        FocusScope {
          objectName: contentRoot.tag + ".scope"
          activeFocusOnTab: true
          width: 30
          height: 20

          Basic.TextField {
            id: inner
            objectName: contentRoot.tag + ".inner"
            focus: true
            width: 30
            onTextEdited: root.typed += text
          }
        }
      }
    }
  }

  Component {
    id: subtree

    FocusScope {
      property alias content: content
      property alias field: field

      Item {
        id: content

        FocusScope {
          activeFocusOnTab: true

          Basic.TextField {
            id: field
            focusPolicy: Qt.StrongFocus
          }
        }
      }
    }
  }

  Component {
    id: lateComponent

    Basic.Button {
      objectName: "late"
      text: "l"
      focusPolicy: Qt.StrongFocus
      onClicked: ++root.contentClicks
    }
  }

  Component {
    id: churnComponent

    Item {
      Loader {
        id: churn
        sourceComponent: Row {
          Repeater {
            model: 30
            Item {}
          }
        }
      }
      function churnOnce() {
        churn.active = false;
        churn.active = true;
      }
    }
  }

  Row {
    spacing: 4
    Basic.Button { id: before; objectName: "before"; text: "before"; focusPolicy: Qt.StrongFocus }
    Island { id: a; objectName: "A" }
    Basic.Button { objectName: "middle"; text: "middle"; focusPolicy: Qt.StrongFocus }
    Island { id: b; objectName: "B" }
    Basic.Button { id: after; objectName: "after"; text: "after"; focusPolicy: Qt.StrongFocus }
  }

  TestCase {
    name: "PlaygroundPreviewFocus"
    when: windowShown

    function focused() {
      const item = root.Window.window.activeFocusItem;
      return item ? (item.objectName || String(item)) : "null";
    }

    function sequence(start, key, modifiers, count) {
      start.forceActiveFocus(Qt.OtherFocusReason);
      const seen = [focused()];
      for (let i = 0; i < count; ++i) {
        keyClick(key, modifiers);
        seen.push(focused());
        keyClick(Qt.Key_X);
      }
      return seen;
    }

    function run(mode) {
      root.mode = mode;
      a.mount();
      b.mount();
      lateComponent.createObject(a.content);
      wait(20);
      root.typed = "";
      root.contentClicks = 0;
      root.opened = 0;
      const result = {
        forward: sequence(before, Qt.Key_Tab, Qt.NoModifier, 6),
        backward: sequence(after, Qt.Key_Tab, Qt.ShiftModifier, 6),
        backtab: sequence(after, Qt.Key_Backtab, Qt.NoModifier, 6)
      };
      // A plugin forcing focus on its own control.
      a.content.button.forceActiveFocus();
      result.forced = focused();
      a.forceActiveFocus(Qt.TabFocusReason);
      keyClick(Qt.Key_Space);
      keyClick(Qt.Key_Return);
      Object.assign(result, {typed: root.typed, contentClicks: root.contentClicks, opened: root.opened,
        contentEnabled: a.content.field.enabled, contentTabStop: a.content.field.activeFocusOnTab});
      a.content.destroy();
      b.content.destroy();
      wait(20);
      return result;
    }

    function init() {
      root.typed = "";
      root.contentClicks = 0;
      root.opened = 0;
    }

    function cleanup() {
      root.mode = "disabled";
    }

    function test_pathToContent() {
      root.mode = "boundary";
      a.mount();
      const field = a.content.field;
      compare(PreviewFocus.pathToContent(field, a.surface), [field, field.parent, a.content, a.surface]);
      compare(PreviewFocus.pathToContent(before, a.surface), []);
      a.content.destroy();
    }

    function test_forwardTarget() {
      root.mode = "boundary";
      compare(PreviewFocus.forwardTarget(a, a.backSeat).objectName, "middle");
      compare(PreviewFocus.forwardTarget(b, b.backSeat).objectName, "after");
    }

    function test_forwardTab() {
      root.mode = "boundary";
      a.forceActiveFocus(Qt.OtherFocusReason);
      const shifted = {modifiers: Qt.ShiftModifier, accepted: true};
      PreviewFocus.forwardTab(shifted, a, a.backSeat);
      compare(shifted.accepted, false);
      compare(focused(), "A");
      const plain = {modifiers: Qt.NoModifier, accepted: false};
      PreviewFocus.forwardTab(plain, a, a.backSeat);
      compare(plain.accepted, true);
      compare(focused(), "middle");
    }

    function test_leaveBackSeat() {
      root.mode = "boundary";
      a.backSeat.forceActiveFocus(Qt.BacktabFocusReason);
      compare(focused(), "A");
      compare(a.backSeat.focus, false);
    }

    function test_redirectFocus() {
      const frame = createTemporaryObject(subtree, root);
      for (const reason of [Qt.OtherFocusReason, Qt.TabFocusReason, Qt.BacktabFocusReason]) {
        frame.field.forceActiveFocus(reason);
        compare(root.Window.window.activeFocusItem, frame.field);
        PreviewFocus.redirectFocus(frame.field, frame.content, frame);
        compare(root.Window.window.activeFocusItem, frame);
        compare(frame.field.focus, false);
        compare(frame.field.parent.focus, false);
        compare(frame.content.focus, false);
      }
      before.forceActiveFocus(Qt.OtherFocusReason);
      PreviewFocus.redirectFocus(before, frame.content, frame);
      compare(root.Window.window.activeFocusItem, before);
    }

    function test_declaredContentFocus() {
      root.mode = "boundary";
      a.mount();
      // Content declaring focus: true would take the keyboard with the frame.
      a.forceActiveFocus(Qt.TabFocusReason);
      compare(focused(), "A");
      compare(a.content.field.focus, false);
      keyClick(Qt.Key_X);
      compare(root.typed, "");
      a.content.destroy();
    }

    function test_boundaryContract() {
      const baseline = run("disabled");
      const result = run("boundary");
      compare(result.forward, baseline.forward, "forward Tab order");
      compare(result.backward, baseline.backward, "Shift+Tab order");
      compare(result.backtab, baseline.backtab, "Backtab order");
      compare(result.forward, ["before", "A", "middle", "B", "after", "before", "A"]);
      compare(result.forced, "A", "forced content focus goes to the frame");
      compare(result.typed, "", "no key reaches content");
      compare(result.contentClicks, 0, "Space/Return never click content");
      compare(result.opened, 2, "Space/Return open the island");
      verify(result.contentEnabled, "content stays enabled");
      verify(result.contentTabStop, "content items are not changed");
    }

    function test_contentChurn() {
      root.mode = "boundary";
      const made = [];
      for (let round = 0; round < 60; ++round) {
        for (const item of made)
          item.churnOnce();
        gc();
        made.push(churnComponent.createObject(null, {parent: a.surface}));
        wait(1);
      }
      a.mount();
      compare(sequence(before, Qt.Key_Tab, Qt.NoModifier, 2), ["before", "A", "middle"]);
      compare(root.typed, "");
      a.content.destroy();
      for (const item of made)
        item.destroy();
      wait(20);
    }
  }
}

import QtQuick
import QtQuick.Controls.Basic as Basic
import QtTest
import "../editor/PreviewFocus.js" as PreviewFocus

Item {
  id: root

  Component {
    id: subtree

    FocusScope {
      property alias content: content
      property alias scope: scope
      property alias field: field

      Item {
        id: content

        FocusScope {
          id: scope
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
    id: delegate

    Basic.Button {
      focusPolicy: Qt.StrongFocus
    }
  }

  TestCase {
    name: "PlaygroundPreviewFocus"
    when: windowShown

    function test_omitTabStops() {
      const frame = createTemporaryObject(subtree, root);
      verify(frame.field.activeFocusOnTab);
      PreviewFocus.omitTabStops(frame.content);
      const late = createTemporaryObject(delegate, frame.scope);
      for (const item of [frame.scope, frame.field, late]) {
        verify(item.enabled);
        compare(item.activeFocusOnTab, false);
        compare(item.focusPolicy, Qt.NoFocus);
      }
    }

    function test_redirectFocus() {
      const frame = createTemporaryObject(subtree, root);
      frame.field.forceActiveFocus(Qt.OtherFocusReason);
      compare(root.Window.window.activeFocusItem, frame.field);
      PreviewFocus.redirectFocus(frame.field, frame.content, frame);
      compare(root.Window.window.activeFocusItem, frame);
      compare(frame.field.focus, false);
      compare(frame.scope.focus, false);
      compare(frame.content.focus, false);

      root.forceActiveFocus();
      PreviewFocus.redirectFocus(root, frame.content, frame);
      compare(root.Window.window.activeFocusItem, root);
      for (const reason of [Qt.TabFocusReason, Qt.BacktabFocusReason]) {
        frame.field.forceActiveFocus(reason);
        PreviewFocus.redirectFocus(frame.field, frame.content, frame);
        compare(root.Window.window.activeFocusItem, frame.field);
      }
    }
  }
}

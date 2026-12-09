import QtQuick
import QtTest
import "../../playground-example-clock" as Clock

Item {
  width: 100
  height: 40

  Clock.ExampleButton {
    id: button
    anchors.fill: parent
    contextMenuEnabled: true
  }

  SignalSpy { id: activated; target: button; signalName: "clicked" }
  SignalSpy { id: contextMenu; target: button; signalName: "rightClicked" }

  TestCase {
    name: "ClockButton"
    when: windowShown

    function init() {
      activated.clear();
      contextMenu.clear();
      button.forceActiveFocus(Qt.TabFocusReason);
      tryCompare(button, "visualFocus", true);
    }

    function test_keyActivation_data() {
      return [{tag: "Space", key: Qt.Key_Space}, {tag: "Return", key: Qt.Key_Return}, {tag: "Enter", key: Qt.Key_Enter}];
    }

    function test_keyActivation(data) {
      verify(button.activeFocusOnTab);
      keyPress(data.key);
      compare(activated.count, 0);
      verify(button.down);
      keyRelease(data.key);
      compare(activated.count, 1);
      verify(!button.down);
      compare(contextMenu.count, 0);
    }

    function test_pointerAndAccessibleActivation() {
      compare(button.Accessible.role, Accessible.Button);
      button.Accessible.pressAction();
      mouseClick(button, 20, 20, Qt.LeftButton);
      mouseClick(button, 20, 20, Qt.RightButton);
      compare(activated.count, 2);
      compare(contextMenu.count, 1);
    }
  }
}

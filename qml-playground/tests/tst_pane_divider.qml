pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  width: 480
  height: 200

  Component {
    id: fixture
    Item {
      id: plane
      anchors.fill: parent
      property alias divider: divider
      property alias startFocus: startFocus
      property real split: 240

      Item {
        id: startFocus
        activeFocusOnTab: true
        width: 20
        height: 20
      }

      Editor.PaneDivider {
        id: divider
        x: plane.split
        width: implicitWidth
        height: plane.height
        theme: ({uiScaleRatio: 1, borderS: 1, radiusXS: 3, mOutline: "#3f454d", mPrimary: "#a8c7fa"})
        movementPlane: plane
        span: plane.width
        share: (span - plane.split) / span
        minimumX: 120
        maximumX: 300
        onMoved: x => { plane.split = x; }
        onResetRequested: plane.split = 240
      }
    }
  }

  TestCase {
    name: "PlaygroundPaneDivider"
    when: windowShown
    SignalSpy { id: releases; signalName: "released" }
    SignalSpy { id: resets; signalName: "resetRequested" }

    function test_dragAndReset() {
      const plane = createTemporaryObject(fixture, this.parent);
      releases.target = plane.divider;
      resets.target = plane.divider;
      releases.clear();
      resets.clear();
      const hit = findChild(plane.divider, "playgroundPaneDividerInput");
      const line = findChild(plane.divider, "playgroundPaneDividerLine");
      compare(hit.width, 8);
      compare(hit.x + hit.width / 2, line.x + line.width / 2);
      compare(line.width, 1);
      // Press two pixels to the left, outside the resting line itself.
      mouseMove(plane, 238, 60);
      tryCompare(line, "width", 2);
      compare(line.color.toString(), "#a8c7fa");
      compare(hit.cursorShape, Qt.SplitHCursor);
      mousePress(plane, 238, 60);
      mouseMove(plane, 218, 60);
      mouseMove(plane, 178, 60);
      tryCompare(plane, "split", 180);
      compare(releases.count, 0);
      mouseRelease(plane, 178, 60);
      compare(releases.count, 1);
      mouseDoubleClickSequence(plane, 180, 60);
      compare(resets.count, 1);
      compare(plane.split, 240);
    }

    function test_keyboard() {
      const plane = createTemporaryObject(fixture, this.parent);
      releases.target = plane.divider;
      resets.target = plane.divider;
      releases.clear();
      resets.clear();
      plane.startFocus.forceActiveFocus();
      keyClick(Qt.Key_Tab);
      tryCompare(plane.divider, "activeFocus", true);
      keyClick(Qt.Key_Left);
      compare(plane.split, 216);
      keyClick(Qt.Key_Right);
      compare(plane.split, 240);
      keyClick(Qt.Key_Right);
      compare(plane.split, 264);
      compare(releases.count, 3);
      keyClick(Qt.Key_Return);
      compare(resets.count, 1);
      compare(plane.split, 240);
    }
  }
}

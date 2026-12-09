import QtQuick

Item {
  id: root

  required property string edge
  required property var orderedFrames
  property alias spacing: flow.spacing
  readonly property alias seatParent: flow
  readonly property var frames: orderedFrames.filter(frame => frame.edge === edge)
  readonly property bool vertical: edge === "left" || edge === "right"
  readonly property bool canvas: !edge
  property int seatRevision: 0

  enabled: false
  width: parent.width
  height: canvas ? Math.max(parent.height, flow.implicitHeight) : parent.height

  Flow {
    id: flow
    anchors.centerIn: parent
    flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight

    // Only the canvas wraps. Edge lanes keep their single centered row/column.
    Binding on width { when: root.canvas; value: root.width }

    Repeater {
      id: seats
      model: root.frames
      onItemAdded: root.seatRevision++
      onItemRemoved: root.seatRevision++

      // Replacing this ordered seat model never recreates a preview host.
      Item {
        required property var modelData
        width: modelData?.width ?? 0
        height: modelData?.height ?? 0
      }
    }
  }

  // Seats are in Flow coordinates; frames share this item's origin.
  function rectFor(index: int): rect {
    // Observe delegate replacement even when the same index still applies.
    const seat = seatRevision > 0 && index >= 0 ? seats.itemAt(index) : null;
    return seat ? Qt.rect(flow.x + seat.x, flow.y + seat.y, seat.width, seat.height) : Qt.rect(0, 0, 0, 0);
  }
}

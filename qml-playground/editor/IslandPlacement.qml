pragma ComponentBehavior: Bound
import QtQuick

Item {
  id: root

  required property string edge
  required property var orderedFrames
  property real spacing: 0
  property real canvasMargin: 0
  property real ringOutset: 0
  readonly property SeatFlow seatParent: canvas && insetLayout.fits ? insetLayout : originalLayout
  readonly property var frames: orderedFrames.filter(frame => frame.edge === edge)
  readonly property bool vertical: edge === "left" || edge === "right"
  readonly property bool canvas: !edge

  enabled: false
  width: parent.width
  height: canvas ? Math.max(parent.height, seatParent.implicitHeight) : parent.height

  function seatInset(): real {
    return canvasMargin + ringOutset;
  }

  // Use the inset only if the whole layout fits. Otherwise keep the exact
  // original wrap and overflow coordinates, rather than clamping any seat.
  SeatFlow { id: originalLayout }

  SeatFlow { id: insetLayout; inset: true }

  component SeatFlow: Flow {
    id: flow
    property bool inset: false
    readonly property bool fits: implicitWidth <= width && implicitHeight <= root.parent.height
    property int seatRevision: 0

    anchors.centerIn: parent
    spacing: root.spacing
    padding: inset ? root.seatInset() : 0
    flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight

    // Only the canvas wraps. Edge lanes keep their single centered row/column.
    Binding on width { when: root.canvas; value: root.width }

    Repeater {
      id: seats
      model: !flow.inset || root.canvas ? root.frames : []
      onItemAdded: flow.seatRevision++
      onItemRemoved: flow.seatRevision++

      // Replacing this ordered seat model never recreates a preview host.
      Item {
        required property var modelData
        width: modelData?.width ?? 0
        height: modelData?.height ?? 0
      }
    }

    function seatFor(index: int): Item {
      // Observe delegate replacement even when the same index still applies.
      return seatRevision > 0 && index >= 0 ? seats.itemAt(index) : null;
    }
  }

  // Seats are in Flow coordinates; frames share this item's origin.
  function rectFor(index: int): rect {
    const flow = seatParent;
    const seat = flow.seatFor(index);
    return seat ? Qt.rect(flow.x + seat.x, flow.y + seat.y, seat.width, seat.height) : Qt.rect(0, 0, 0, 0);
  }
}

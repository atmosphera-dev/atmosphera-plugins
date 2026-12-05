import QtQuick

Item {
  id: root

  readonly property alias seatParent: flow
  property alias spacing: flow.spacing

  enabled: false
  width: parent.width
  height: Math.max(parent.height, flow.implicitHeight)

  Flow {
    id: flow
    anchors.centerIn: parent
    // Wrapping depends on the viewport, not on the width of already wrapped rows.
    width: parent.width
  }

  // Seats are in Flow coordinates; frames share this item's origin.
  function rectFor(seat: Item): rect {
    return Qt.rect(flow.x + seat.x, flow.y + seat.y, seat.width, seat.height);
  }
}

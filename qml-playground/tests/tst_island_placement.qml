pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  id: viewport
  width: 400
  height: 260
  readonly property rect firstSeat: placement.rectFor(0)

  Editor.IslandPlacement {
    id: placement
    edge: ""
    orderedFrames: []
    spacing: 6
    canvasMargin: 6
    ringOutset: 4
  }

  TestCase {
    name: "IslandPlacement"
    when: windowShown

    function test_seats_data() {
      return [
        {tag: "empty", sizes: []},
        {tag: "first-seat", sizes: [[120, 70]]},
        {tag: "right-and-bottom", sizes: [[180, 240], [194, 240]]},
        {tag: "one-row", sizes: [[125, 45], [65, 80], [80, 55], [90, 70]]},
        {tag: "wrapped", sizes: [[220, 90], [80, 65], [165, 70], [110, 60]]},
        {tag: "viewport-overflow", sizes: [[400, 260], [400, 260], [90, 35]]}
      ];
    }

    function test_seats(data) {
      placement.orderedFrames = data.sizes.map(([width, height]) => ({edge: "", width, height}));
      placement.seatParent.forceLayout();
      if (data.sizes.length) {
        tryVerify(() => (placement.rectFor(0).y > 0) === (data.tag !== "viewport-overflow"),
           2000, "centers fitted rows and starts overflow at the top");
      }
      const rects = data.sizes.map((_, i) => placement.rectFor(i));
      compare(placement.rectFor(rects.length).width, 0);
      for (let i = 0; i < rects.length; i++) {
        const a = rects[i];
        compare([a.width, a.height], data.sizes[i]);
        verify(a.x >= 0 && a.y >= 0 && a.x + a.width <= viewport.width, JSON.stringify(a));
        for (const b of rects.slice(0, i)) {
          verify(a.x >= b.x + b.width || b.x >= a.x + a.width ||
            a.y >= b.y + b.height || b.y >= a.y + a.height, `${a} overlaps ${b}`);
        }
      }
      if (data.tag === "one-row")
        compare(rects[3].y, rects[0].y, "all four seats fit on one row with clearance");
      if (data.tag === "wrapped")
        verify(rects[2].y > rects[0].y, "the third island wraps to the next row");
      if (data.tag === "first-seat")
        tryCompare(viewport, "firstSeat", Qt.rect(10, 95, 120, 70));
      if (data.tag === "right-and-bottom")
        compare(rects[1], Qt.rect(196, 10, 194, 240));
      if (data.tag === "viewport-overflow")
        compare(rects, [Qt.rect(0, 0, 400, 260), Qt.rect(0, 266, 400, 260), Qt.rect(0, 532, 90, 35)]);
    }
  }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../editor" as Editor

Item {
  id: viewport
  width: 400
  height: 260

  Editor.IslandPlacement {
    id: placement
    spacing: 6
  }

  Repeater {
    id: seats
    parent: placement.seatParent

    Item {
      required property var modelData
      width: modelData[0]
      height: modelData[1]
    }
  }

  TestCase {
    name: "IslandPlacement"
    when: windowShown

    function test_seats_data() {
      return [
        {tag: "empty", sizes: []},
        {tag: "one", sizes: [[120, 70]]},
        {tag: "one-row", sizes: [[125, 45], [65, 80], [80, 55], [90, 70]]},
        {tag: "wrapped", sizes: [[220, 90], [80, 65], [165, 70], [110, 60]]},
        {tag: "viewport-overflow", sizes: [[400, 260], [400, 260], [90, 35]]}
      ];
    }

    function test_seats(data) {
      seats.model = data.sizes;
      placement.seatParent.forceLayout();
      if (data.sizes.length) {
        tryVerify(() => (placement.rectFor(seats.itemAt(0)).y > 0) === (data.tag !== "viewport-overflow"),
          2000, "centers fitted rows and starts overflow at the top");
      }
      const rects = data.sizes.map((_, i) => placement.rectFor(seats.itemAt(i)));
      compare(rects.length, seats.count);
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
        compare(rects[3].y, rects[0].y, "all four seats use the width of the viewport");
      if (data.tag === "wrapped")
        verify(rects[2].y > rects[0].y, "the third island wraps to the next row");
    }
  }
}

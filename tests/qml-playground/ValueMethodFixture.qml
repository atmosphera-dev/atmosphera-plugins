import QtQuick

Item {
  id: root
  width: 280
  height: 120
  property int a: 2
  property int b: 3
  property int count: 0
  function total() { return a + b }
  function bump() { count += 1 }
  function scaled(f) { return a * f }
  function stamp() { console.log(a) }
  Text { text: "Count: " + root.count }
}

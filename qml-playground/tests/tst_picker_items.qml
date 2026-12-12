import QtQuick
import QtTest
import "../editor/PickerItems.js" as PickerItems

TestCase {
  name: "PlaygroundPickerItems"

  property url chosen: "file:///home/tester/Desk/Rain%20%231%20%25.qml"

  function test_search() {
    const gauge = {name: "Gauge.qml", path: "/home/tester/Desk/Gauge.qml"};
    const weather = {name: "Weather", previewDirectory: "/data/installs/rain"};
    const choices = [gauge, weather];
    compare(PickerItems.search(choices, "  GAUGE "), [gauge]);
    compare(PickerItems.search(choices, "desk/"), [gauge]);
    compare(PickerItems.search(choices, "installs/rain"), [weather]);
    compare(PickerItems.search(choices, "weather"), [weather]);
    compare(PickerItems.search(choices, ""), choices);
    compare(PickerItems.search(choices, "Clock"), []);
  }

  function test_dialogFile() {
    const file = PickerItems.dialogFile(chosen);
    compare(file.path, "/home/tester/Desk/Rain #1 %.qml");
    compare(file.name, "Rain #1 %.qml");
    compare(PickerItems.dialogFile("file:///Desk/Rain%0Z.qml"), null);
    compare(PickerItems.dialogFile("file:///Desk/Rain.js"), null);
    compare(PickerItems.dialogFile("https://example.com/Rain.qml"), null);
  }
}

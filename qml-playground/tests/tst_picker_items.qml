import QtQuick
import QtTest
import "../editor/PickerItems.js" as PickerItems
import "../FileItems.js" as FileItems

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

  function test_installedOffer_addable() {
    const weather = {pluginId: "catalog:weather", name: "Weather", directory: "/plugins/weather/1.0.0"};
    const row = {pluginId: weather.pluginId, name: weather.name};
    compare(FileItems.installedOffer(weather.directory + "/parts/Gauge.qml", [weather], [row]),
      {name: "Weather", plugin: row});
    compare(FileItems.installedOffer(weather.directory + "-backup/Gauge.qml", [weather], [row]), null);
  }

  function test_installedOffer_notAddable() {
    const weather = {pluginId: "direct:weather", name: "Weather", directory: "/plugins/weather/1.0.0"};
    const row = {pluginId: "catalog:weather", name: weather.name};
    compare(FileItems.installedOffer(weather.directory + "/Gauge.qml", [weather], [row]),
      {name: "Weather", plugin: null});
  }
}

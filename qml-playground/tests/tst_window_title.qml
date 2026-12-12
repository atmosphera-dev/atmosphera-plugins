import QtQuick
import QtTest
import "../editor/WindowTitle.js" as WindowTitle

TestCase {
  name: "PlaygroundWindowTitle"

  function test_versionLabel() {
    compare(WindowTitle.versionLabel({version: "1.2.3"}), "v1.2.3");
    compare(WindowTitle.versionLabel({version: ""}), "");
    compare(WindowTitle.versionLabel({}), "");
    compare(WindowTitle.versionLabel(null), "");
  }
}

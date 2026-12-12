import QtQuick
import QtTest
import "../Preview.js" as Preview

TestCase {
  function test_inspectionSources() {
    const admissions = {
      panel: {admitted: true, sources: ["Panel.qml"], inspectionScripts: ["Calendar.js"]},
      barWidget: {admitted: true, sources: ["Bar.qml"], inspectionScripts: ["Calendar.js"]},
      desktopWidget: {admitted: false, sources: ["Ignored.qml"], inspectionScripts: ["Ignored.js"]}
    };
    compare(Preview.admittedSources(admissions), ["Panel.qml", "Bar.qml"]);
    compare(Preview.inspectionSources(admissions), ["Panel.qml", "Bar.qml", "Calendar.js"]);
  }

  name: "PlaygroundPreviewNotices"

  function test_latestNoticeNamesThePart() {
    const failed = {pluginName: "Weather", file: "Panel.qml", text: "Previous preview"};
    const blocked = {pluginName: "Clock", file: "BarWidget.qml", text: "Cannot preview this edit"};
    const attempts = new Map([["weather/panel", failed], ["clock/barWidget/top", blocked]]);
    compare(Preview.noticeFor(attempts), "Clock (BarWidget.qml): Cannot preview this edit");
    const updated = Preview.updateNotices(attempts, "weather/panel", failed);
    compare(Preview.noticeFor(updated), "Weather (Panel.qml): Previous preview");
    compare(Preview.noticeFor(attempts), "Clock (BarWidget.qml): Cannot preview this edit");
    const retired = Preview.updateNotices(updated, "weather/panel", null);
    compare(Preview.noticeFor(retired), "Clock (BarWidget.qml): Cannot preview this edit");
    compare(Preview.noticeFor(Preview.updateNotices(retired, "clock/barWidget/top", null)), "");
  }

  function test_noNoticeWithoutLastGoodStatus() {
    compare(Preview.noticeFor(new Map()), "");
  }
}

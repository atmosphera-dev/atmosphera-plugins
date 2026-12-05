import QtQuick
import QtTest
import "../Preview.js" as Preview

TestCase {
  name: "PlaygroundPreviewNotices"

  function test_deduplicateMirroredViewsWithoutLosingOtherStates() {
    const failed = {pluginName: "Weather", previewNotice: "Previous preview"};
    const blocked = {pluginName: "Weather", previewNotice: "Cannot preview this edit"};
    const healthy = {pluginName: "Clock", previewNotice: ""};
    const frames = new Map([
      ["catalog:weather", new Map([["top", failed], ["left", failed], ["panel", blocked]])],
      ["other:weather", new Map([["bottom", failed]])],
      ["catalog:clock", new Map([["panel", healthy]])]
    ]);
    compare(Preview.noticeRows(frames), ["Weather: Previous preview", "Weather: Cannot preview this edit", "Weather: Previous preview"]);
  }

  function test_noNoticeWithoutLastGoodStatus() {
    const frames = new Map([["catalog:clock", new Map([["panel", {pluginName: "Clock", previewNotice: ""}]])]]);
    compare(Preview.noticeRows(frames), []);
    compare(Preview.noticeRows(new Map()), []);
  }
}

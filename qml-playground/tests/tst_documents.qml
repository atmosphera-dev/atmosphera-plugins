import QtTest
import "../editor/Documents.js" as Documents

TestCase {
  name: "EditorDocuments"

  function test_refreshCleanTabsKeepsIdentity() {
    const opened = Documents.select(Documents.empty(), "clock", "Panel.qml", "Clock", "fork-new");
    const loaded = Documents.settle(opened.state, opened.read, {ok: true, value: "new"});
    const unchanged = Documents.refresh(loaded, () => "fork-new");
    verify(unchanged.state === loaded);
    compare(unchanged.reads.length, 0);

    const other = Documents.select(loaded, "weather", "Panel.qml", "Weather", "installed");
    const refreshed = Documents.refresh(other.state, key => key === "clock" ? "fork-old" : "installed");
    compare(refreshed.reads.length, 1);
    verify(refreshed.state.active === other.state.active);
    verify(refreshed.state.tabs[0].request === loaded.active);
    verify(refreshed.state.tabs[1] === other.state.tabs[1]);
    const settled = Documents.settle(refreshed.state, refreshed.reads[0].read, {ok: true, value: "old"});
    compare(settled.tabs[0].text, "old");
    verify(settled.active === other.state.active);
  }

  function test_refreshRejectsSupersededReads() {
    const opened = Documents.select(Documents.empty(), "clock", "Panel.qml", "Clock", "installed");
    const updated = Documents.refresh(opened.state, () => "updated");
    verify(Documents.settle(updated.state, opened.read, {ok: true, value: "old"}) === updated.state);
    const loaded = Documents.settle(updated.state, updated.reads[0].read, {ok: true, value: "new"});
    const restored = Documents.refresh(loaded, () => "restored");
    const edited = Documents.edit(restored.state, loaded.active, "draft");
    verify(Documents.settle(edited, restored.reads[0].read, {ok: true, value: "old"}) === edited);
    compare(edited.tabs[0].text, "draft");

    const again = Documents.refresh(edited, () => "next");
    const cleared = Documents.removePlugin(again.state, "clock");
    const reopened = Documents.select(cleared, "clock", "Panel.qml", "Clock", "installed");
    verify(reopened.state.active !== loaded.active);
    verify(Documents.settle(reopened.state, again.reads[0].read, {ok: true, value: "stale"}) === reopened.state);
  }
}

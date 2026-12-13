import QtTest
import "../editor/Documents.js" as Documents

TestCase {
  function test_markedGutterNumbers() {
    compare(Documents.markedLineNumbers(3, [2], "#aaaaaa"), '1<br/><span style="color:#aaaaaa">2</span><br/>3');
  }
  name: "EditorDocuments"

  function test_tokenContract() {
    const token = Documents.issueTabToken();
    compare(typeof token, "string");
    verify(Documents.sameTabToken(token, JSON.parse(JSON.stringify(token))));
    verify(!Documents.sameTabToken(token, Documents.issueTabToken()));
    verify(!Documents.sameTabToken(token, {token}));
    verify(!Documents.sameTabToken(null, null));
    verify(!Documents.sameTabToken("", ""));
  }

  function test_staleTokensAfterSwitchCloseAndReset() {
    const clock = state => Documents.select(state, "clock", "Panel.qml", "Clock", "installed");
    const load = (opened, value) => Documents.settle(opened.state, opened.read, {ok: true, value});
    const first = load(clock(Documents.empty()), "clock");
    const second = load(Documents.select(first, "weather", "Panel.qml", "Weather", "installed"), "weather");
    verify(Documents.edit(second, first.active, "stale") === second);
    const reselected = clock(second).state;
    verify(Documents.sameTabToken(first.active, reselected.active));

    const closed = Documents.close(reselected, first.active);
    compare(closed.tabs.length, 1);
    verify(Documents.sameTabToken(second.active, closed.active));
    const reopened = load(clock(closed), "clock");
    verify(Documents.edit(reopened, first.active, "stale") === reopened);
    compare(Documents.close(reopened, first.active).tabs.length, 2);

    const reset = load(clock(Documents.empty()), "clock");
    verify(Documents.edit(reset, reopened.active, "stale") === reset);
    compare(Documents.close(reset, reopened.active).tabs.length, 1);
  }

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

  function test_externalSourceTabStaysEditable() {
    const open = state => Documents.select(state, "file:abc", "Gauge.qml", "Gauge.qml", "/home/tester/Code/desk", "source", true);
    const first = open(Documents.empty());
    const loaded = Documents.settle(first.state, first.read, {ok: true, value: "original"});
    const opened = open(loaded).state;
    const edited = Documents.edit(opened, opened.active, "changed");
    compare(edited.tabs.length, 1);
    verify(edited.tabs[0].fileItem);
    verify(!edited.tabs[0].readOnly);
    compare(edited.tabs[0].text, "changed");
  }

  function test_neighbourRefreshKeepsTabLockedAndIdentity() {
    const selected = Documents.select(Documents.empty(), "file:abc", "Needle.qml", "Gauge.qml", "/desk", "neighbour", true);
    const loaded = Documents.settle(selected.state, selected.read, {ok: true, value: "before"});
    verify(loaded.tabs[0].readOnly);
    verify(Documents.edit(loaded, loaded.active, "blocked") === loaded);
    compare(Documents.diagnosticTarget(loaded.tabs[0], "file:abc", {relativeFile: "Needle.qml"}), loaded.active);
    compare(Documents.refresh(loaded, () => "/desk", () => true).reads.length, 0);
    const refreshed = Documents.refresh(loaded, () => "/desk", () => true, "neighbour");
    compare(refreshed.reads.length, 1);
    const settled = Documents.settle(refreshed.state, refreshed.reads[0].read, {ok: true, value: "after"});
    compare(settled.tabs[0].text, "after");
    compare(settled.active, loaded.active);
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

  function test_refreshAffectedFileAtSameRevision() {
    const opened = Documents.select(Documents.empty(), "clock", "Panel.qml", "Clock", "applied");
    const loaded = Documents.settle(opened.state, opened.read, {ok: true, value: "draft"});
    const sibling = Documents.select(loaded, "clock", "Main.qml", "Clock", "applied");
    const other = Documents.select(sibling.state, "weather", "Panel.qml", "Weather", "applied");
    const active = Documents.select(other.state, "clock", "Panel.qml", "Clock", "applied").state;
    const refreshed = Documents.refresh(active, () => "applied", tab => tab.key === "clock" && tab.file === "Panel.qml");
    compare(refreshed.reads.length, 1);
    verify(refreshed.state.active === active.active);
    verify(refreshed.state.tabs[1] === active.tabs[1]);
    verify(refreshed.state.tabs[2] === active.tabs[2]);
    const settled = Documents.settle(refreshed.state, refreshed.reads[0].read, {ok: true, value: "incoming"});
    compare(settled.tabs[0].text, "incoming");
    verify(settled.tabs[0].request === active.active);
  }
}

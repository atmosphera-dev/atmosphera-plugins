import QtTest
import "LibraryRenameTrace.js" as RenameTrace

TestCase {
  name: "LibraryRenameTrace"

  function test_watchSave() {
    const events = [];
    const args = ["source:fixture", "old-revision", "My older edit", () => {}];
    let forwarded;
    let finish;
    const pending = new Promise(resolve => { finish = resolve; });
    const original = (...values) => { forwarded = values; return pending; };
    const actions = {rename: original};
    const stop = RenameTrace.watchSave(actions, (step, value) => events.push([step, value]));

    verify(actions.rename(...args) === pending);
    compare(forwarded, args);
    compare(events, [["Save received", {commit: args[1], name: args[2]}]]);
    const result = {ok: false, error: "fixture error"};
    finish(result);
    tryVerify(() => events.length === 2);
    compare(events[1], ["rename result", result]);
    stop();
    verify(actions.rename === original);
  }
}

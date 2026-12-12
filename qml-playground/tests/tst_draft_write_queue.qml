import QtQuick
import QtTest
import "../DraftWriteQueue.js" as DraftWriteQueue

TestCase {
  name: "PlaygroundDraftWriteQueue"

  readonly property string clock: "id:clock"
  readonly property string weather: "id:weather"
  readonly property string panel: "Panel.qml"

  function test_replaceWaitingWriteInPlace() {
    const first = DraftWriteQueue.queueDraftWrite([], clock, panel, "first");
    const receipt = {};
    first[0].receipt = receipt;
    const otherKey = {key: weather, kind: "apply"};
    const waiting = first.concat(otherKey);
    const next = DraftWriteQueue.queueDraftWrite(waiting, clock, panel, "second");
    compare(next.length, 2);
    compare(next[0].snapshot, "second");
    verify(next[0].receipt === receipt);
    verify(next[1] === otherKey);
    compare(waiting[0].snapshot, "first");
  }

  function test_runningWriteIsNotWaiting() {
    const waiting = DraftWriteQueue.queueDraftWrite([], clock, panel, "running");
    const running = waiting.shift();
    const second = DraftWriteQueue.queueDraftWrite(waiting, clock, panel, "second");
    const third = DraftWriteQueue.queueDraftWrite(second, clock, panel, "third");
    compare(running.snapshot, "running");
    compare(third.length, 1);
    compare(third[0].snapshot, "third");
  }

  function test_differentFilesAndKeysQueueSeparately() {
    const first = DraftWriteQueue.queueDraftWrite([], clock, panel, "clock panel");
    const second = DraftWriteQueue.queueDraftWrite(first, clock, "Desktop.qml", "clock desktop");
    const third = DraftWriteQueue.queueDraftWrite(second, weather, panel, "weather panel");
    const fourth = DraftWriteQueue.queueDraftWrite(third, clock, panel, "another clock panel");
    compare(fourth.map(entry => entry.snapshot), ["clock panel", "clock desktop", "weather panel", "another clock panel"]);
  }

  function test_applyIsABarrier() {
    const first = DraftWriteQueue.queueDraftWrite([], clock, panel, "first");
    const apply = {key: clock, kind: "apply"};
    const next = DraftWriteQueue.queueDraftWrite(first.concat(apply), clock, panel, "second");
    compare(next.length, 3);
    compare(next[0].snapshot, "first");
    verify(next[1] === apply);
    compare(next[2].snapshot, "second");
  }

  function test_deleteAndCreateAreBarriers() {
    const first = DraftWriteQueue.queueDraftWrite([], clock, panel, "first");
    const remove = {key: clock, kind: "delete", file: panel};
    const create = {key: clock, kind: "create", file: panel, snapshot: "initial"};
    const next = DraftWriteQueue.queueDraftWrite(first.concat(remove, create), clock, panel, "second");
    compare(next.map(entry => entry.kind), ["draft-write", "delete", "create", "draft-write"]);
    compare(next[0].snapshot, "first");
    verify(next[1] === remove);
    verify(next[2] === create);
    compare(next[3].snapshot, "second");
  }
}

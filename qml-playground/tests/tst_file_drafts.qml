import QtQuick
import QtTest
import "../FileDrafts.js" as FileDrafts
import "../FileItems.js" as FileItems
import "../editor/Drafts.js" as EditorDrafts

TestCase {
  name: "PlaygroundFileDrafts"

  function fixture() {
    const item = FileItems.fileItem("/home/tester/Code/Gauge.qml");
    const slot = "/workspace/files/" + item.key;
    const files = new Map();
    const state = {head: "a".repeat(40), path: item.path, sequence: 0, disk: "original"};
    const blobs = new Map([[state.head, state.disk]]);
    function fs(argv, data) {
      const [operation, path, file] = argv;
      switch (operation) {
      case "user-file-snapshot":
        compare(path, state.path);
        return Promise.resolve({text: JSON.stringify({content: state.disk, hash: state.disk})});
      case "user-file-digest":
        compare(path, slot);
        return Promise.resolve({text: data});
      case "write-user-file": {
        compare(path, item.path);
        compare(file, state.path);
        const payload = JSON.parse(data);
        compare(payload.before, state.disk);
        if (state.interrupt === "before")
          return Promise.reject(new Error("interrupted"));
        state.disk = payload.content;
        if (state.interrupt)
          return Promise.reject(new Error("interrupted"));
        return Promise.resolve({text: "{}"});
      }
      case "write-sidecar": files.set(path, data); break;
      case "read-sidecar": return Promise.resolve({text: files.get(path) ?? "null"});
      case "clear-sidecar": files.delete(path); break;
      case "sequence": return Promise.resolve({text: String(++state.sequence)});
      case "mkdir": break;
      case "write": files.set(path + "/" + file, data); break;
      default: fail(operation);
      }
      return Promise.resolve({text: ""});
    }
    const repo = {
      head: () => Promise.resolve(state.head),
      snapshot: () => Promise.resolve(state.head ? {hash: state.head, content: blobs.get(state.head)} : null),
      blob: hash => Promise.resolve(blobs.get(hash)),
      create: read => state.head ? Promise.resolve(state.head) : Promise.resolve(read()).then(content => {
        state.head = "b".repeat(40);
        blobs.set(state.head, content);
        return state.head;
      }),
      prepareSave: content => {
        const candidate = {parent: state.head, hash: String(++state.sequence).padStart(40, "0")};
        blobs.set(candidate.hash, content);
        return Promise.resolve(candidate);
      },
      accept: candidate => { state.head = candidate.hash; return Promise.resolve(state.head); }
    };
    function open() {
      return FileDrafts.open(fs, "/workspace", item, () => Promise.resolve(state.path), repo, inputs => {
        compare(inputs, state.mergeInputs);
        return Promise.resolve(state.mergeResult);
      });
    }
    return {files, state, item, slot, repo, open};
  }

  function settled(promise) {
    let done = false, failure;
    promise.then(() => { done = true; }, error => { failure = String(error); done = true; });
    tryVerify(() => done);
    compare(failure, undefined);
  }

  function test_classify() {
    compare(FileDrafts.classify({content: "old\n"}, {content: "old\n"}), "unchanged");
    compare(FileDrafts.classify({content: "old\n"}, {content: "old\r\n"}), "outside");
    compare(FileDrafts.classify({content: ""}, {content: null}), "missing");
    compare(FileDrafts.classify({content: ""}, {content: ""}), "unchanged");
  }

  function test_intentIdentity() {
    const intent = {path: "/a.qml", before: null, after: "new"};
    compare(FileDrafts.intentOutcome(intent, {path: "/a.qml", hash: "new"}), "finish");
    compare(FileDrafts.intentOutcome(intent, {path: "/a.qml", hash: null}), "discard");
    compare(FileDrafts.intentOutcome(intent, {path: "/b.qml", hash: "new"}), "unmatched");
    compare(FileDrafts.intentOutcome(intent, {path: "/a.qml", hash: "other"}), "unmatched");
  }

  function test_draftAndIsolatedStage() {
    const f = fixture();
    const store = f.open();
    settled(store.recover().then(journal => {
      compare(journal, null);
      return store.document(journal);
    }).then(document => {
      compare(document.text, "original");
      compare(document.base.hash, f.state.head);
      return store.write("draft", document.base);
    }).then(({draft}) => {
      compare(draft.changes, {"Gauge.qml": "draft"});
      compare(draft.generation, 1);
      return f.open().recover();
    }).then(store.stage).then(path => {
      compare(f.files.get(path + "/Gauge.qml"), JSON.stringify("draft"));
      verify(!f.files.has(f.item.path));
      return store.write("revised");
    }).then(({draft}) => {
      compare(draft.generation, 2);
      return store.write("original");
    }).then(({draft}) => {
      compare(draft, null);
      return store.recover();
    }).then(journal => compare(journal, null)));
  }

  function test_captureCleanAndQueuedTyping() {
    const f = fixture();
    const store = f.open();
    let observed;
    settled(store.document(null).then(document => {
      observed = document.base;
      return store.write("first edit", observed);
    }).then(({draft}) => {
      f.state.disk = "outside";
      f.state.mergeInputs = ["first edit", "original", "outside"];
      f.state.mergeResult = {clean: true, parts: [{text: "merged\r\n"}, {text: "no newline"}]};
      return store.disk().then(store.capture).then(change => {
        compare(change.kind, "outside");
        compare(change.draft.changes[f.item.name], "merged\r\nno newline");
        verify(!FileDrafts.sameDraft(change.draft, draft));
      });
    }).then(() => {
      f.state.mergeInputs = ["more typing", "original", "outside"];
      f.state.mergeResult = {clean: true, parts: [{text: "more typing and outside"}]};
      return store.write("more typing", observed);
    }).then(({draft, replaced, clash}) => {
      verify(replaced);
      verify(!clash);
      compare(draft.changes[f.item.name], "more typing and outside");
      compare(draft.base, f.state.head);
    }));
  }

  function test_inspectPersistedConflictUsesPinnedBase() {
    const f = fixture();
    const store = f.open();
    f.state.disk = "outside";
    const parts = [{mine: "draft", base: "original", incoming: "outside"}];
    f.state.mergeInputs = ["draft", "original", "outside"];
    f.state.mergeResult = {clean: false, parts};
    settled(store.write("draft").then(() => store.disk()).then(snapshot => store.capture(snapshot).then(change =>
      store.syncConflict(snapshot, change).then(receipt => {
        const choices = {selected: [[0, "mine"]]};
        return store.writeConflict(Object.assign({}, receipt, {choices})).then(() => f.open().readConflict()).then(saved =>
          f.open().inspectConflict(saved, change.draft, snapshot.content)).then(file =>
            compare(file, {mine: "draft", incoming: "outside", parts, choices}));
      }))));
  }

  function test_clashPinsLegacyBaseAndKeepsDraft() {
    const f = fixture();
    const base = f.state.head;
    const store = f.open();
    const legacy = {id: f.item.key, generation: 1, changes: {[f.item.name]: "draft"}};
    compare(FileDrafts.draftBase(legacy, {hash: base}), base);
    f.files.set(f.slot + "/draft", JSON.stringify(legacy));
    f.state.disk = "outside";
    f.state.mergeInputs = ["draft", "original", "outside"];
    f.state.mergeResult = {clean: false, parts: [{mine: "draft", base: "original", incoming: "outside"}]};
    settled(store.disk().then(store.capture).then(change => {
      verify(change.clash);
      compare(change.draft.base, base);
      compare(change.draft.changes, legacy.changes);
      return store.accepted();
    }).then(snapshot => compare(snapshot.content, "outside")).then(() => {
      const reopened = f.open();
      return reopened.disk().then(reopened.capture);
    }).then(change => {
      verify(change.clash);
      compare(change.draft.base, base);
      compare(change.kind, "unchanged");
    }));
  }

  function test_recoverOwnWriteBeforeCapture() {
    const f = fixture();
    const store = f.open();
    let before;
    settled(store.disk().then(snapshot => {
      before = snapshot;
      return store.write("draft");
    }).then(({draft}) => f.repo.prepareSave("draft").then(candidate => {
      f.state.interrupt = true;
      return store.publish(before, candidate, "draft", draft).then(() => fail("expected interruption"),
        error => compare(error.message, "interrupted"));
    })).then(() => {
      const reopened = f.open();
      return reopened.disk().then(snapshot => reopened.recoverWrite(snapshot).then(recovered => {
        verify(recovered);
        return reopened.capture(snapshot);
      }));
    }).then(change => {
      compare(change.kind, "unchanged");
      compare(change.draft, null);
      verify(!f.files.has(f.slot + "/write-intent"));
    }));
  }

  function test_recoverUnprovenWrite_data() {
    return [{tag: "before still present", disk: "original", retargeted: false, landed: false},
      {tag: "different bytes", disk: "outside", retargeted: false, landed: false},
      {tag: "different target", disk: "draft", retargeted: true, landed: false},
      {tag: "history already accepted", disk: "outside", retargeted: false, landed: true},
      {tag: "history accepted before retarget", disk: "outside", retargeted: true, landed: true}];
  }

  function test_recoverUnprovenWrite(data) {
    const f = fixture();
    const initialHead = f.state.head;
    const store = f.open();
    let pending;
    settled(store.disk().then(snapshot => store.write("draft").then(({draft}) =>
      f.repo.prepareSave("draft").then(candidate => {
        pending = candidate;
        f.state.interrupt = data.landed ? "after" : "before";
        return store.publish(snapshot, candidate, "draft", draft).then(() => fail("expected interruption"),
          error => compare(error.message, "interrupted"));
      }))).then(() => data.landed ? f.repo.accept(pending) : null).then(() => {
      f.state.disk = data.disk;
      if (data.retargeted)
        f.state.path = "/home/tester/Elsewhere/Gauge.qml";
      const reopened = f.open();
      return reopened.disk().then(snapshot => reopened.recoverWrite(snapshot).then(written => {
        compare(written, data.landed);
        compare(f.state.head, data.landed ? pending.hash : initialHead);
        verify(!f.files.has(f.slot + "/write-intent"));
        return reopened.recover().then(draft => {
          compare(draft?.changes[f.item.name] ?? null, data.landed ? null : "draft");
          f.state.mergeInputs = ["draft", "original", data.disk];
          f.state.mergeResult = {clean: false, parts: []};
          return reopened.capture(snapshot);
        });
      })).then(change => {
        compare(change.kind, data.disk === "original" ? "unchanged" : "outside");
        compare(change.clash, data.disk === "outside" && !data.landed);
        return reopened.accepted().then(version => compare(version.content, data.disk));
      });
    }));
  }

  function test_conflictReceiptSurvivesReopenAndRejectsNewDiskIdentity() {
    const f = fixture();
    const store = f.open();
    const draft = {id: "23", generation: 4, base: f.state.head, changes: {[f.item.name]: "draft"}};
    const firstDisk = {path: f.item.path, hash: "outside"};
    const choice = {selected: [[1, "mine"]], edits: [[1, [["mine", "local change"]]]]};
    settled(store.syncConflict(firstDisk, {draft, clash: true}).then(first => {
      compare(FileDrafts.conflictStatus(first, f.item.name).files, [f.item.name]);
      verify(FileDrafts.matchesConflict(first, firstDisk, draft));
      return store.writeConflict(Object.assign({}, first, {waiting: true, choices: choice}));
    }).then(() => f.open().syncConflict(firstDisk, {draft, clash: true})).then(waiting => {
      verify(waiting.waiting);
      compare(waiting.choices, choice);
      return f.open().syncConflict({path: f.item.path, hash: "different"}, {draft, clash: true}).then(renewed => {
        verify(renewed.tip !== waiting.tip);
        verify(renewed.renewed);
        compare(renewed.choices, undefined);
      });
    }));
  }

  function test_missingKeepsAcceptedBytesAndReturningFileIsCaptured() {
    const f = fixture();
    const store = f.open();
    f.state.disk = null;
    settled(store.disk().then(store.capture).then(change => {
      compare(change.kind, "missing");
      return store.document(change.draft);
    }).then(document => {
      compare(document.text, "original");
      f.state.disk = "returned";
      return store.disk().then(store.capture);
    }).then(change => {
      compare(change.kind, "outside");
      return store.document(change.draft);
    }).then(document => compare(document.text, "returned")));
  }

  function test_cleanApplyIsOnlyAvailableToRecreateAMissingFile() {
    const unloaded = EditorDrafts.empty();
    const loaded = EditorDrafts.withFeedback(unloaded, {ready: true});
    verify(!EditorDrafts.canApply(unloaded, true));
    verify(!EditorDrafts.canApply(loaded));
    compare(EditorDrafts.startApply(loaded), loaded);
    verify(EditorDrafts.canApply(loaded, true));
    const applying = EditorDrafts.startApply(loaded, true);
    compare(applying.applying, {id: null, generation: 0});
    verify(!EditorDrafts.canApply(applying, true));
  }
}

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
        if (state.failRead)
          return Promise.reject(new Error("disk read failed"));
        return Promise.resolve({text: JSON.stringify({content: state.disk, hash: state.disk})});
      case "user-file-digest":
        compare(path, slot);
        return Promise.resolve({text: data});
      case "write-user-file": {
        state.writes = (state.writes ?? 0) + 1;
        compare(path, item.path);
        compare(file, state.path);
        const payload = JSON.parse(data);
        compare(payload.before, state.disk);
        if (state.interrupt === "before")
          return Promise.reject(new Error("interrupted"));
        state.disk = payload.content;
        if (state.interrupt) {
          if (state.later !== undefined)
            state.disk = state.later;
          return Promise.reject(new Error("interrupted"));
        }
        return Promise.resolve({text: "{}"});
      }
      case "write-sidecar":
        if (state.failDraft && path === slot + "/draft")
          return Promise.reject(new Error("draft write failed"));
        files.set(path, data);
        break;
      case "read-sidecar": return Promise.resolve({text: files.get(path) ?? "null"});
      case "clear-sidecar":
        if (state.failConflictClear && path === slot + "/disk-conflict")
          return Promise.reject(new Error("conflict clear failed"));
        files.delete(path);
        break;
      case "sequence": return Promise.resolve({text: String(++state.sequence)});
      case "mkdir": break;
      case "stage-user-file":
        compare(file, item.path);
        files.set(path + "/" + item.name, data);
        return Promise.resolve({text: JSON.stringify([item.folder + "/Needle.qml"]), error: ""});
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
      accept: candidate => {
        if (state.failRef)
          return Promise.reject(new Error("ref update failed"));
        state.head = candidate.hash;
        return Promise.resolve(state.head);
      },
      forget: () => {
        state.head = null;
        files.delete(slot + "/draft");
        return Promise.resolve();
      }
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

  function test_refreshFollowsAcceptedSnapshotEvenWithUnchangedDisk() {
    const change = {kind: "unchanged", replaced: false};
    verify(FileDrafts.shouldRefreshCapture("old", "new", change, false));
    verify(!FileDrafts.shouldRefreshCapture("new", "new", change, false));
  }

  function test_neighbourRefreshDoesNotReplaceVersionRefresh() {
    verify(FileDrafts.shouldRefreshNeighbours(true, false, {missing: false}));
    verify(!FileDrafts.shouldRefreshNeighbours(false, false, {missing: false}));
    verify(!FileDrafts.shouldRefreshNeighbours(true, true, {missing: false}));
    verify(!FileDrafts.shouldRefreshNeighbours(true, false, {missing: true}));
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
    }).then(store.stage).then(({path, neighbours}) => {
      compare(neighbours, [f.item.folder + "/Needle.qml"]);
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

  function test_legacyOutsideReceipt_data() {
    return [{tag: "ref update failed", error: "ref update failed", failRef: true},
      {tag: "landed ref, draft write failed", error: "draft write failed", failRef: false}];
  }

  function test_legacyOutsideReceipt(data) {
    const f = fixture();
    const original = f.state.head;
    const path = f.slot + "/draft";
    const raw = JSON.stringify({id: "legacy", generation: 1, changes: {[f.item.name]: "draft"}});
    f.files.set(path, raw);
    f.state.disk = "outside";
    f.state.mergeInputs = ["draft", "original", "outside"];
    f.state.mergeResult = {clean: true, parts: [{text: "merged"}]};
    f.state.failRef = data.failRef;
    f.state.failDraft = !data.failRef;
    const store = f.open();
    settled(store.disk().then(store.capture).then(() => fail("expected failure"), error => {
      compare(error.message, data.error);
      compare(f.files.get(path), raw);
      compare(f.state.head === original, data.failRef);
      f.state.failRef = f.state.failDraft = false;
      const retry = f.open();
      return retry.disk().then(retry.capture);
    }).then(change => {
      compare(change.draft.changes[f.item.name], "merged");
      compare(change.draft.base, f.state.head);
      verify(!change.clash);
    }));
  }

  function test_equalBytesPublishWithoutIntentOrWrite() {
    const f = fixture();
    const store = f.open();
    settled(store.disk().then(snapshot => f.repo.prepareSave("original").then(candidate =>
      store.publish(snapshot, candidate, "original", null).then(() => {
        compare(f.state.head, candidate.hash);
        compare(f.state.writes ?? 0, 0);
        verify(!f.files.has(f.slot + "/write-intent"));
      }))));
  }

  function test_equalBytesPublishStillRefusesStaleSnapshot() {
    const f = fixture();
    const store = f.open();
    const head = f.state.head;
    settled(store.disk().then(snapshot => f.repo.prepareSave("original").then(candidate => {
      f.state.disk = "outside";
      return store.publish(snapshot, candidate, "original", null).then(() => fail("expected stale write"), error => {
        compare(error.message, "The file changed on disk");
        compare(f.state.head, head);
        verify(!f.files.has(f.slot + "/write-intent"));
      });
    })));
  }

  function test_equalByteFinishReplaysOnlyWhenHeadLanded_data() {
    return [{tag: "ref failed", landed: false}, {tag: "cleanup failed", landed: true}];
  }

  function test_equalByteFinishReplaysOnlyWhenHeadLanded(data) {
    const f = fixture();
    const store = f.open();
    const conflict = {tip: "test-resolution", resolved: "original"};
    const head = f.state.head;
    let candidate;
    settled(store.writeConflict(conflict).then(() => store.disk()).then(snapshot =>
      f.repo.prepareSave("original").then(prepared => {
        candidate = prepared;
        f.state.failRef = !data.landed;
        f.state.failConflictClear = data.landed;
        return store.publish(snapshot, candidate, "original", null, false, conflict.tip);
      })).then(result => {
        verify(data.landed);
        compare(result.error.message, "conflict clear failed");
      }, error => {
        verify(!data.landed);
        compare(error.message, "ref update failed");
      }).then(() => {
        verify(f.files.has(f.slot + "/write-intent"));
        verify(f.files.has(f.slot + "/disk-conflict"));
        compare(f.state.head, data.landed ? candidate.hash : head);
        compare(f.state.writes ?? 0, 0);
        f.state.failConflictClear = f.state.failRef = false;
        return store.disk().then(f.open().recoverWrite);
      }).then(recovered => {
        compare(recovered, data.landed);
        compare(f.state.head, data.landed ? candidate.hash : head);
        compare(f.files.has(f.slot + "/disk-conflict"), !data.landed);
        verify(!f.files.has(f.slot + "/write-intent"));
      }));
  }

  function test_postPublicationFailureDoesNotRejectTheWrite() {
    const f = fixture();
    const store = f.open();
    let candidate;
    settled(store.disk().then(before => store.write("draft").then(({draft}) =>
      f.repo.prepareSave("draft").then(prepared => {
        candidate = prepared;
        f.state.failRef = true;
        return store.publish(before, candidate, "draft", draft);
      }))).then(({error}) => {
      compare(error.message, "ref update failed");
      compare(f.state.disk, "draft");
      verify(f.files.has(f.slot + "/write-intent"));
      verify(f.files.has(f.slot + "/draft"));
      f.state.failRef = false;
      return store.disk().then(store.recoverWrite);
    }).then(written => {
      verify(written);
      compare(f.state.head, candidate.hash);
      verify(!f.files.has(f.slot + "/draft"));
    }));
  }

  function test_restoreToMissingPathKeepsAndRebasesDraft() {
    const f = fixture();
    const store = f.open();
    f.state.disk = null;
    settled(store.disk().then(missing => store.write("draft").then(({draft}) =>
      f.repo.prepareSave("restored").then(candidate => store.publish(missing, candidate, "restored", draft, true))
    )).then(result => {
      compare(result.error, undefined);
      compare(f.state.disk, "restored");
      return store.recover();
    }).then(draft => {
      compare(draft.changes[f.item.name], "draft");
      compare(draft.base, f.state.head);
    }));
  }

  function test_rememberAcceptedBytesWithoutDiskRead() {
    const f = fixture();
    const store = f.open();
    f.state.disk = null;
    settled(store.accepted().then(store.acceptForgotten).then(() => {
      f.state.head = null;
      return store.accepted();
    }).then(snapshot => compare(snapshot, {hash: "disk:original", content: "original"})));
  }

  function test_forgetRecoversPendingMissingFilePublish() {
    const f = fixture();
    const store = f.open();
    f.state.disk = null;
    function captureFile() {
      return store.disk().then(snapshot => store.recoverWrite(snapshot).then(() => ({snapshot})));
    }
    settled(store.disk().then(missing => f.repo.prepareSave("requested").then(candidate => {
      f.state.failRef = true;
      return store.publish(missing, candidate, "requested", null);
    })).then(result => {
      compare(result.error.message, "ref update failed");
      verify(f.files.has(f.slot + "/write-intent"));
      return store.forget(captureFile).then(() => fail("Forget must not strand the pending intent"), error => {
        compare(error.message, "ref update failed");
        verify(f.state.head);
        verify(f.files.has(f.slot + "/write-intent"));
      });
    }).then(() => {
      f.state.failRef = false;
      return store.forget(captureFile);
    }).then(() => {
      compare(f.state.head, null);
      verify(!f.files.has(f.slot + "/write-intent"));
      return store.accepted();
    }).then(snapshot => compare(snapshot.content, "requested")));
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
      {tag: "history accepted before old bytes returned", disk: "original", retargeted: false, landed: true},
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
        compare(change.kind, data.disk === "original" && !data.landed ? "unchanged" : "outside");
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
      verify(FileDrafts.matchesConflict(first, firstDisk));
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

  function test_pendingConflictSurvivesTyping_data() {
    return [{tag: "not opened", waiting: false, text: "revised"},
      {tag: "after Cancel", waiting: true, text: "revised"},
      {tag: "draft equals disk", waiting: true, text: "outside"}];
  }

  function test_pendingConflictSurvivesTyping(data) {
    const f = fixture();
    const store = f.open();
    f.state.mergeInputs = ["draft", "original", "outside"];
    f.state.mergeResult = {clean: false, parts: []};
    let previous;
    settled(store.write("draft").then(() => {
      f.state.disk = "outside";
      return store.disk();
    }).then(snapshot => store.capture(snapshot).then(change => store.syncConflict(snapshot, change)))
      .then(receipt => {
        previous = receipt;
        return store.writeConflict(Object.assign({}, receipt, {waiting: data.waiting,
          choices: {selected: [[0, "mine"]], edits: []}, resolved: "draft"}));
      }).then(() => store.write(data.text)).then(change =>
        store.disk().then(snapshot => store.syncConflict(snapshot, change))).then(receipt => {
        verify(!!receipt);
        verify(receipt.waiting);
        compare(receipt.disk, previous.disk);
        compare(receipt.base, previous.base);
        verify(receipt.tip !== previous.tip);
        compare(receipt.choices, undefined);
        compare(receipt.resolved, undefined);
        const reopened = f.open();
        return reopened.disk().then(snapshot => reopened.capture(snapshot)).then(change => {
          verify(change.clash);
          f.state.mergeInputs = [data.text, "original", "outside"];
          f.state.mergeResult = data.text === "outside" ? {clean: true, parts: [{text: "outside"}]}
            : {clean: false, parts: [{mine: data.text, incoming: "outside"}]};
          return reopened.resumeConflict(receipt).then(resumed => {
            verify(!resumed.waiting);
            return reopened.inspectConflict(resumed, change.draft, "outside");
          });
        });
      }).then(view => {
        compare(view.mine, data.text);
        compare(view.incoming, "outside");
        compare(view.parts, [{mine: data.text, incoming: "outside"}]);
      }));
  }

  function test_deletionEndsConflictButKeepsDraft() {
    const f = fixture();
    const store = f.open();
    f.state.mergeInputs = ["draft", "original", "outside"];
    f.state.mergeResult = {clean: false, parts: []};
    function capture() {
      return store.disk().then(snapshot => store.capture(snapshot).then(change =>
        store.syncConflict(snapshot, change).then(receipt => ({change, receipt}))));
    }
    settled(store.write("draft").then(() => {
      f.state.disk = "outside";
      return capture();
    }).then(({receipt}) => {
      verify(!!receipt);
      f.state.disk = null;
      return capture();
    }).then(({change, receipt}) => {
      compare(receipt, null);
      verify(!change.clash);
      compare(change.draft.changes[f.item.name], "draft");
      f.state.disk = "returned";
      f.state.mergeInputs = ["draft", "original", "returned"];
      return capture();
    }).then(({change, receipt}) => {
      compare(change.kind, "outside");
      verify(!!receipt);
    }));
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

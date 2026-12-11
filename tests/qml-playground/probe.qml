import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services
import qs.Services.Plugins
import qs.Services.UI
import qs.Widgets
import "LibraryRenameTrace.js" as RenameTrace

ShellRoot {
  id: root

  readonly property string phase: Quickshell.env("PLAYGROUND_PHASE")
  readonly property string binaryAsset: Quickshell.env("PLAYGROUND_BINARY_ASSET")
  readonly property string source: Quickshell.env("PLAYGROUND_CATALOG")
  readonly property string owner: Registry.generateCompositeKey("qml-playground", source)
  readonly property string clean: Registry.generateCompositeKey("playground-clean", source)
  readonly property string collide: Registry.generateCompositeKey("playground-conflict", source)
  readonly property string other: Registry.generateCompositeKey("playground-other", source)
  property var toasts: []
  property var waiting: []

  SettingsBootstrap {}

  Window {
    id: surface
    width: 840
    height: 640
    visible: true
    title: "QML Playground integration fixture"
    NPluginSettingsPopup { id: popup; parent: surface.contentItem }
    Loader { id: panel; anchors.fill: parent; active: false }
  }

  Component {
    id: fixtureProcess
    Process {
      id: process
      required property var finish
      stdout: StdioCollector { id: output }
      onExited: (code, status) => {
        finish(code, status, output.text.trim());
        process.destroy();
      }
    }
  }

  Connections {
    target: ToastService.host
    function onRequested(toast) {
      root.toasts.push({title: toast.title, description: toast.description, type: toast.type});
    }
  }

  Component.onCompleted: {
    Version.currentVersion = Quickshell.env("PLAYGROUND_SHELL_VERSION");
    Version.versionKnown = true;
    Service.pluginContainer = surface.contentItem;
    waitFor(() => {
      const engine = backend();
      if (engine && !engine.supported)
        throw new Error("Shell lacks owner-aware working-copy completion");
      return Settings.isLoaded && engine?.ready && main(clean) && main(collide) && main(other);
    }, "initial shell load").then(() => {
      if (phase === "prepare")
        return prepare();
      if (phase === "exercise")
        return exercise();
      if (phase === "remove")
        return removeOwner();
      if (phase === "import-retry" || phase === "library-retry")
        return importRetry(phase === "library-retry");
      if (phase === "library-restore")
        return libraryRestore();
      if (phase === "library-clear-reopen")
        return libraryClearReopen();
      if (phase === "editor-draft-resolve")
        return editorDraftResolve(false);
      if (phase === "editor-draft-binary")
        return editorDraftResolve(true);
      if (phase === "clean-publication" || phase === "conflict-publication")
        return rejectPublication(phase === "conflict-publication");
      if (phase === "clean-publication-resume" || phase === "conflict-publication-resume")
        return resumePublication(phase === "conflict-publication-resume");
      if (phase === "unfork-retry")
        return unforkRetry();
      if (phase === "capture-replay")
        return captureReplay();
      if (phase === "version-names" || phase === "version-names-resume")
        return versionNames(phase === "version-names-resume");
      if (phase === "drafts" || phase === "drafts-resume" || phase === "drafts-applied")
        return drafts(phase);
      if (phase === "draft-refusal")
        return draftRefusal();
      if (phase === "draft-refusal-resume")
        return resumeRefusedDraft();
      if (phase === "draft-catch-up")
        return draftCatchUp();
      if (phase === "conflict-inspection" || phase === "conflict-waiting" || phase === "conflict-resume" || phase === "conflict-regions")
        return prepareConflict().then(current => checkConflictFlow(phase, current));
      if (phase === "conflict-waiting-reopen")
        return restoreWaitingConflict();
      if (phase === "merge-file-read")
        return mergeFileRead();
      if (phase === "queued-admission")
        return queuedAdmission();
      if (phase === "accepted-draft-cleanup")
        return acceptedDraftCleanup();
      if (phase === "carry-ancestor")
        return carryAncestor();
      if (phase === "fork-capture")
        return forkCapture();
      if (phase === "overlap-selected-apply")
        return overlapRecovery(true, false, 32, "M9_OVERLAP_SELECTED_APPLY");
      if (phase === "overlap-selected-edit")
        return overlapRecovery(true, true, 33, "M9_OVERLAP_SELECTED_EDIT");
      if (phase === "overlap-local-apply")
        return overlapRecovery(false, false, 34, "M9_OVERLAP_LOCAL_APPLY");
      if (phase === "overlap-original-text" || phase === "overlap-binary")
        return overlapWholeFile(phase === "overlap-binary");
      if (phase === "review-units")
        return reviewUnits();
      throw new Error("Unknown phase " + phase);
    }).then(() => Qt.exit(0), error => {
      console.error("PLAYGROUND_FAIL: " + error.message);
      Qt.exit(2);
    });
  }

  Timer {
    interval: 35
    running: true
    repeat: true
    onTriggered: {
      const jobs = root.waiting;
      root.waiting = [];
      for (const job of jobs) {
        try {
          if (job.condition())
            job.resolve();
          else if (Date.now() > job.until)
            job.reject(new Error("Timed out: " + job.message));
          else
            root.waiting.push(job);
        } catch (error) {
          job.reject(error);
        }
      }
    }
  }

  function check(condition, message) { if (!condition) throw new Error(message); }
  function pass(number) { console.log("PLAYGROUND_PASS: " + number); }
  function waitFor(condition, message) {
    return new Promise((resolve, reject) => waiting.push({condition, message, resolve, reject, until: Date.now() + 10000}));
  }
  function main(key) { return Service.getPluginAPI(key)?.mainInstance; }
  function backend() { return main(owner)?.backend; }
  function dir(key) { return main(key)?.pluginApi.pluginDir; }
  function value(key) { return main(key)?.value; }
  function upstream(key) { return main(key)?.upstream; }
  function installed(key, version) { return Registry.getPluginManifest(key)?.version === version; }
  function revision(number, path) {
    return new RegExp("/rev/[^/]+/" + number + "-[0-9a-f]{12}$").test(path || "");
  }
  function qml(text) { return "import QtQuick\nQtObject { readonly property string label: " + JSON.stringify(text) + " }\n"; }
  function drafts(stage) {
    const engine = backend();
    check(typeof engine.recordDraft === "function", "Draft editing unavailable");
    const path = Registry.getInstalledPluginDir(clean);
    const composed = "import QtQuick\nQtObject { readonly property QtObject sun: Sun {}\nreadonly property string label: sun.label }\n";
    if (stage === "drafts")
      return prepareDraft(engine, path, composed);
    if (stage === "drafts-resume")
      return applyRecoveredDraft(engine, path, composed);
    return result(engine.recoverDraft(clean)).then(draft => {
      check(value(clean) === "after deletion" && dir(clean) !== path && !draft, "cold load did not preserve the applied deletion");
      pass(22);
    });
  }

  function prepareDraft(engine, path, composed) {
    return result(engine.readFile(clean, "Value.qml")).then(text => {
      check(text === qml("shipped"), "baseline file did not read from install");
      return optionalRef(branch(clean));
    }).then(head => {
      check(!head && !Registry.workingCopySelection(clean), "baseline read forked the install");
      return engine.deleteAddedFile(clean, "Value.qml");
    }).then(receipt => optionalRef(branch(clean)).then(head => {
      check(!receipt.ok && !head, "deleting a shipped file created a fork");
    })).then(() => result(engine.newFile(clean, "Sun.qml", qml("draft sun"))))
      .then(() => result(engine.newFile(clean, "Discard.qml", qml("discard"))))
      .then(() => result(engine.deleteAddedFile(clean, "Discard.qml")))
      .then(() => result(engine.recordDraft(clean, "Value.qml", composed)))
      .then(draft => {
        check(Object.keys(draft.changes).sort().join(",") === "Sun.qml,Value.qml", "add then delete left a change");
        return Promise.all([ref(branch(clean)), ref(tag(clean, "1.0.0"))]).then(([head, shipped]) => {
          check(head === shipped, "draft added a history row");
          return checkDraftRoots(engine, draft);
        });
      }).then(() => {
        check(!Registry.workingCopySelection(clean) && dir(clean) === path && value(clean) === "shipped", "draft reached native loading");
        pass(20);
      });
  }

  function checkDraftRoots(engine, draft) {
    const stage = () => result(engine.stageDraftGeneration(clean, draft.id, draft.generation));
    return stage().then(first => stage().then(second => {
      check(first.root !== second.root, "preview URL was reused");
      const component = Qt.createComponent("file://" + second.root + "/Value.qml", Component.PreferSynchronous);
      check(component.status === Component.Ready, component.errorString());
      const sample = component.createObject(root);
      check(sample && sample.label === "draft sun", "preview did not read the draft sibling");
      sample.destroy();
      return first.release().then(() => second.release());
    }));
  }

  function applyRecoveredDraft(engine, path, composed) {
    return result(engine.recoverDraft(clean)).then(draft => {
      check(draft?.changes["Value.qml"] === composed && !Registry.workingCopySelection(clean), "cold recovery lost draft or altered native selection");
      return result(engine.applyDraft(clean, draft.id, draft.generation));
    }).then(applied => {
      check(applied !== path && dir(clean) === applied && value(clean) === "draft sun", "native Main did not load the applied sibling");
      return result(engine.recoverDraft(clean));
    }).then(draft => {
      check(!draft, "applied draft remained dirty");
      return git(["rev-list", "--count", branch(clean)]);
    }).then(log => {
      check(log.text === "2", "multi-file Apply did not append one version");
      return result(engine.deleteAddedFile(clean, "Sun.qml"));
    }).then(() => result(engine.recordDraft(clean, "Value.qml", qml("after deletion"))))
      .then(deletion => {
        check(deletion.changes["Sun.qml"] === null, "deletion of an applied addition is not a tombstone");
        return result(engine.applyDraft(clean, deletion.id, deletion.generation));
      }).then(() => result(engine.files(clean))).then(files => {
        check(value(clean) === "after deletion" && !files.some(row => row.path === "Sun.qml" || row === "Sun.qml"), "applied deletion did not remove the file");
        pass(21);
      });
  }
  function result(promise) {
    return promise.then(receipt => {
      check(receipt.ok, receipt.error || "Backend operation failed");
      return receipt.value;
    });
  }

  function draftCandidateRef(key) { return "refs/playground/draft/" + slot(key); }

  function draftRefusal() {
    const engine = backend();
    const path = dir(clean);
    let draft;
    return result(engine.recordDraft(clean, "Value.qml", qml("retry me"))).then(value => {
      draft = value;
      return dirtySettings(clean);
    }).then(() => {
      const apply = engine.applyDraft(clean, draft.id, draft.generation);
      return waitFor(() => popup.discardPending, "draft Apply prompts for dirty Settings").then(() => {
        popup.keepEditing();
        return apply;
      });
    }).then(receipt => {
      check(!receipt.ok && dir(clean) === path && value(clean) === "shipped" && !Registry.workingCopySelection(clean),
        "refused Apply changed native selection");
      return Promise.all([ref(branch(clean)), ref(draftCandidateRef(clean)), result(engine.recoverDraft(clean))]);
    }).then(([head, candidate, recovered]) => {
      check(head === draft.base && candidate !== head && recovered?.generation === draft.generation,
        "refused candidate advanced history or lost its durable generation");
      console.log("PLAYGROUND_BOUNDARY: refused draft " + candidate);
      pass(23);
    });
  }

  function resumeRefusedDraft() {
    const engine = backend();
    const expected = Quickshell.env("PLAYGROUND_EXPECTED_MERGE");
    const journal = oldApi().dataDir + "/drafts/" + slot(clean);
    let draft;
    check(!Registry.workingCopySelection(clean) && value(clean) === "shipped", "cold load published the refused draft");
    return result(engine.recoverDraft(clean)).then(recovered => {
      check(recovered?.changes["Value.qml"] === qml("retry me"), "cold load lost the refused draft");
      draft = recovered;
      return fixture(["/usr/bin/chmod", "500", journal]);
    }).then(() => engine.applyDraft(clean, draft.id, draft.generation)).then(receipt => {
      check(dir(clean).endsWith(expected.slice(0, 12)) && value(clean) === "retry me", "retry did not serve the exact refused commit");
      check(receipt.ok, "Accepted draft reported as failed after journal clear refusal");
      return result(engine.recoverDraft(clean));
    }).then(recovered => {
      check(!recovered, "accepted generation reappeared after journal clear refusal");
      return Promise.all([ref(branch(clean)), git(["rev-list", "--count", branch(clean)])]);
    }).then(([head, count]) => {
      check(head === expected && count.text === "2", "retry duplicated the history row");
    }).then(() => fixture(["/usr/bin/chmod", "700", journal]), error =>
      fixture(["/usr/bin/chmod", "700", journal]).then(() => { throw error; })).then(() => {
      pass(24);
    });
  }

  function draftCatchUp() {
    const engine = backend();
    let draft;
    return result(engine.recordDraft(clean, "Value.qml", qml("local text"))).then(value => {
      draft = value;
      return update(clean);
    }).then(() => waitFor(() => upstream(clean) === "new" && !engine.busyPlugins[clean], "unclaimed installed update"))
      .then(() => {
        check(!Registry.workingCopySelection(clean) && value(clean) === "shipped", "local-only edit claimed a native selection");
        return engine.applyDraft(clean, draft.id, draft.generation);
      }).then(receipt => {
        check(receipt.ok, "Disjoint installed update blocked first Apply");
        check(value(clean) === "local text" && upstream(clean) === "new" && dir(clean) === receipt.value,
          "first Apply lost local text or installed upstream bytes");
        return Promise.all([ref(branch(clean)), ref(tag(clean, "1.1.0"))]);
      }).then(([head, shipped]) => git(["merge-base", "--is-ancestor", shipped, head]))
      .then(() => result(engine.recordDraft(collide, "Value.qml", qml("keep my text"))))
      .then(value => {
        draft = value;
        return update(collide);
      }).then(() => waitFor(() => value(collide) === "shipped conflict", "overlapping installed update"))
      .then(() => engine.applyDraft(collide, draft.id, draft.generation)).then(receipt => {
        check(!receipt.ok && !Registry.workingCopySelection(collide) && value(collide) === "shipped conflict",
          "overlapping update was silently overwritten");
        return result(engine.recoverDraft(collide));
      }).then(recovered => {
        check(recovered?.changes["Value.qml"] === qml("keep my text"), "overlapping update lost draft text");
        pass(25);
      });
  }
  function mergeFileRead() {
    const engine = backend();
    const rel = "Value.qml";
    const edit = oldApi().dataDir + "/edit/" + slot(collide) + "/" + rel;
    return editedFork(collide).then(() => update(collide))
      .then(() => waitFor(() => engine.conflict(collide)?.files.includes(rel) && !engine.busyPlugins[collide], "editable conflict"))
      .then(() => fixture(["/usr/bin/cat", edit])).then(actual => {
        check(actual.text.includes("<<<<<<<") && actual.text.includes("shipped conflict"), "fixture did not create conflict text");
        return result(engine.recordDraft(collide, rel, qml("journal text"))).then(() =>
          result(engine.readFile(collide, rel))).then(draftText => {
          check(draftText === qml("journal text"), "normal editor read did not return the draft");
          const mergeRead = typeof engine.readMergeFile === "function" ? engine.readMergeFile(collide, rel) : engine.readFile(collide, rel);
          return result(mergeRead).then(mergeText => {
            check(mergeText.trim() === actual.text, "Merge read did not return the editable conflict file");
            pass(26);
          });
        });
      });
  }

  function queuedAdmission() {
    const engine = backend();
    let release, first, second;
    const blocked = new Promise(resolve => { release = resolve; });
    const holder = engine._operation(clean, () => blocked, false, true);
    engine.files(clean).then(receipt => { first = receipt; });
    engine.readFile(clean, "Value.qml").then(receipt => { second = receipt; });
    check(engine.busyPlugins[clean], "queue fixture did not hold operation ownership");
    // Stop normal admission at a deterministic boundary while retaining the owner.
    engine.ready = false;
    release();
    return result(holder).then(() => waitFor(() => first, "first declined admission"))
      .then(() => waitFor(() => second, "settling the next queued request").catch(() => {
        throw new Error("A refused queue head stranded the next request");
      })).then(() => {
        check(!first.ok && !second.ok && !engine._operationQueue.has(clean), "queue did not settle both unavailable receipts");
        engine.ready = true;
        return result(engine.readFile(clean, "Value.qml"));
      }).then(text => {
        check(text === qml("shipped"), "newly admitted read did not run after invalidation");
        pass(27);
      });
  }

  function acceptedDraftCleanup() {
    const engine = backend();
    const journal = oldApi().dataDir + "/drafts/" + slot(clean);
    let accepted;
    return result(engine.recordDraft(clean, "Value.qml", qml("applied draft"))).then(draft =>
      fixture(["/usr/bin/chmod", "500", journal]).then(() => result(engine.applyDraft(clean, draft.id, draft.generation))))
      .then(() => ref(branch(clean))).then(head => {
        accepted = head;
        check(value(clean) === "applied draft" && dir(clean).endsWith(head.slice(0, 12)), "draft was not served and accepted");
        return readJson(journal + "/draft.json");
      }).then(draft => {
        check(draft.changes["Value.qml"] === qml("applied draft"), "fixture failed to retain journal after successful Apply");
        return engine.saveFile(clean, "Value.qml", qml("newer branch"));
      }).then(receipt => ref(branch(clean)).then(head => {
        check(head !== accepted, "fixture did not advance the editable branch");
        check(receipt.ok && value(clean) === "newer branch" && dir(clean).endsWith(head.slice(0, 12)),
          "An accepted journal blocked publication after HEAD advanced");
      })).then(() => fixture(["/usr/bin/chmod", "700", journal]), error =>
        fixture(["/usr/bin/chmod", "700", journal]).then(() => { throw error; })).then(() => result(engine.recoverDraft(clean)))
      .then(recovered => {
        check(!recovered, "accepted journal reappeared after a newer revision was served");
        pass(28);
      });
  }

  function carryAncestor() {
    const engine = backend();
    const rel = "Group/Sun.qml";
    let draft;
    return result(engine.newFile(clean, rel, qml("local component"))).then(recorded => {
      draft = recorded;
      return update(clean);
    }).then(() => waitFor(() => upstream(clean) === "new", "installed ancestor change"))
      .then(() => engine.applyDraft(clean, draft.id, draft.generation)).then(receipt => {
        check(!receipt.ok && !Registry.workingCopySelection(clean), "ancestor collision did not refuse Apply");
        return Promise.all([ref(branch(clean)), result(engine.recoverDraft(clean)), ref(capture(clean))]);
      }).then(([head, recovered, tip]) => {
        check(tip !== draft.base && recovered?.changes[rel] === qml("local component"), "fixture did not capture update or lost draft bytes");
        check(head === draft.base && recovered.base === draft.base, "Carrying a draft advanced HEAD past a non-directory ancestor");
        pass(29);
      });
  }

  function forkCapture() {
    const engine = backend();
    const rel = "Value.qml";
    let draft;
    return result(engine.recordDraft(collide, rel, qml("my text"))).then(recorded => {
      draft = recorded;
      return update(collide);
    }).then(() => waitFor(() => value(collide) === "shipped conflict", "unclaimed conflicting install"))
      .then(() => engine.applyDraft(collide, draft.id, draft.generation)).then(receipt => {
        check(!receipt.ok && !Registry.workingCopySelection(collide), "fixture unexpectedly applied an overlapping draft");
        return Promise.all([ref(branch(collide)), ref(capture(collide))]);
      }).then(([head, tip]) => {
        check(head === draft.base && tip !== head, "fixture did not leave a newer capture off the editable branch");
        return engine.fork(collide);
      }).then(receipt => {
        check(!receipt.ok && !Registry.workingCopySelection(collide), "Fork served a capture not incorporated in the editable branch");
        return result(engine.recoverDraft(collide));
      }).then(recovered => {
        check(recovered?.changes[rel] === qml("my text") && recovered.base === draft.base, "refused Fork lost or rebased the draft");
        pass(30);
      });
  }

  function overlapRecovery(selected, editAfterUpdate, number, red) {
    const engine = backend(), key = collide, rel = "Value.qml";
    const expected = ["Options.qml", "Shipped.qml", rel];
    const mine = qml(editAfterUpdate ? "most recent edit" : "saved draft text");
    const manual = qml("manual resolution");
    const journalPath = id => oldApi().dataDir + "/drafts/" + slot(id) + "/draft.json";
    const journal = id => fixture(["/usr/bin/cat", journalPath(id)]).then(output => output.text);
    let original, running, head, captured, oldToken, before, otherDraft, rebased;
    const start = selected ? result(engine.fork(key)).then(() =>
      result(engine.saveFile(key, "Retained.qml", qml("saved history")))) : Promise.resolve();
    function nativeUnchanged() {
      check(dir(key) === running && value(key) === "shipped conflict"
        && !!Registry.workingCopySelection(key) === selected, "Resolver published a native revision");
    }
    function activate(draft) {
      return (editAfterUpdate ? engine.recordDraft(key, rel, mine) : engine.applyDraft(key, draft.id, draft.generation))
        .then(receipt => {
          nativeUnchanged();
          check(engine.conflict(key)?.files.slice().sort().join() === expected.join(), red);
          if (!editAfterUpdate)
            check(!receipt.ok, "Opening a resolver reported a native Apply");
        });
    }
    return start.then(() => result(engine.recordDraft(key, rel, qml("saved draft text"))))
      .then(() => result(engine.recordDraft(key, "Shipped.qml", qml("local shipped"))))
      .then(() => result(engine.recordDraft(key, "Options.qml", qml("local options"))))
      .then(() => result(engine.newFile(key, "Sibling.qml", qml("unrelated file"))))
      .then(draft => { original = draft; return result(engine.recordDraft(other, rel, qml("other plugin"))); })
      .then(() => journal(other)).then(bytes => { otherDraft = bytes; return update(key); })
      .then(() => waitFor(() => value(key) === "shipped conflict" && !engine.busyPlugins[key], "clean installed update"))
      .then(() => {
        running = dir(key);
        check(!engine.conflict(key), "Fixture created an actual Git merge conflict");
        return ref(branch(key));
      }).then(current => {
        head = current;
        check((head !== original.base) === selected, "Wrong applied base for overlap");
        return activate(original);
      }).then(() => Promise.all([ref(capture(key)), journal(key), result(engine.recoverDraft(key))]))
      .then(([tip, bytes, draft]) => {
        captured = tip;
        before = bytes;
        check(captured !== original.base && draft.base === original.base && draft.changes[rel] === mine,
          "Resolver lost the current draft or rebased it before Finish");
        oldToken = engine.conflict(key).incomingTip;
        check(!!oldToken, "Missing resolver request identity");
        return engine.completeMerge(key, undefined, oldToken);
      }).then(receipt => {
        check(!receipt.ok, "Finish accepted unresolved draft files");
        return result(engine.conflictFile(key, rel, oldToken));
      }).then(file => {
        check(file.mine === mine && file.incoming === qml("shipped conflict"), "Resolver exposed wrong sides");
        return result(engine.resolveFile(key, rel, file.incoming, undefined, oldToken));
      }).then(() => result(engine.abortMerge(key, undefined, oldToken)))
      .then(() => Promise.all([journal(key), ref(branch(key)), ref(capture(key)), result(engine.recoverDraft(key))]))
      .then(([bytes, current, tip, draft]) => {
        nativeUnchanged();
        check(bytes === before && current === head && tip === captured && !engine.conflict(key),
          "Cancel mutated the journal, Git refs or conflict state");
        return engine.applyDraft(key, draft.id, draft.generation);
      }).then(receipt => {
        check(!receipt.ok && engine.conflict(key)?.files.length === 3, "Apply did not reopen the resolver");
        const token = engine.conflict(key).incomingTip;
        check(token !== oldToken, "Reopened resolver reused a stale request identity");
        return engine.resolveFile(key, rel, mine, undefined, oldToken).then(stale => {
          check(!stale.ok, "A stale resolution changed the reopened resolver");
          return result(engine.resolveFile(key, rel, mine, undefined, token));
        }).then(() => result(engine.conflictFile(key, "Shipped.qml", token)))
          .then(file => result(engine.resolveFile(key, "Shipped.qml", file.incoming, undefined, token)))
          .then(() => result(engine.resolveFile(key, "Options.qml", manual, undefined, token)))
          .then(() => result(engine.completeMerge(key, undefined, token)));
      }).then(() => Promise.all([result(engine.recoverDraft(key)), optionalRef(draftCandidateRef(key)), journal(other)]))
      .then(([draft, candidate, otherBytes]) => {
        nativeUnchanged();
        rebased = draft;
        check(!candidate && !engine.conflict(key) && otherBytes === otherDraft,
          "Finish created an Apply candidate or changed an unrelated journal");
        check(draft.id === original.id && draft.generation > original.generation && draft.base === (selected ? head : captured)
          && Object.keys(draft.changes).sort().join() === "Options.qml,Sibling.qml,Value.qml"
          && draft.changes[rel] === mine && draft.changes["Options.qml"] === manual
          && draft.changes["Sibling.qml"] === qml("unrelated file"), "Finish did not record the chosen draft on the applied/captured base");
        return engine.applyDraft(key, original.id, original.generation);
      }).then(stale => {
        check(!stale.ok, "Apply admitted an old draft generation");
        return result(engine.applyDraft(key, rebased.id, rebased.generation));
      }).then(path => {
        check(dir(key) === path && dir(key) !== running && value(key) === (editAfterUpdate ? "most recent edit" : "saved draft text")
          && upstream(key) === "new", "Later Apply did not load the resolved draft natively");
        return Promise.all([ref(branch(key)), result(engine.history(key)), journal(other), result(engine.recoverDraft(key))]);
      }).then(([current, history, otherBytes, draft]) => {
        check(!draft && otherBytes === otherDraft, "Apply disturbed the unrelated draft or left its own journal behind");
        check(history.some(row => row.commit === current && row.current)
          && history.some(row => row.commit === head) && history.some(row => row.commit === captured)
          && (!selected || history.some(row => row.commit === original.base)), "Apply lost fork history");
        return git(["show", current + ":Options.qml"]);
      }).then(output => {
        check(output.text === manual.trim(), "Applied tree lost the manually edited resolution");
        pass(number);
      });
  }

  function overlapWholeFile(binary) {
    const engine = backend(), key = collide, rel = binary ? binaryAsset : "Value.qml";
    const original = qml("shipped"), mine = binary ? "saved draft\n" : qml("saved draft");
    let running, head, token;
    return result(engine.fork(key)).then(() => result(engine.recordDraft(key, rel, mine)))
      .then(draft => update(key).then(() => waitFor(() => value(key) === "shipped conflict"
        && !engine.busyPlugins[key], "clean update under draft")).then(() => draft))
      .then(draft => {
        check(!engine.conflict(key), "Fixture created a Git conflict");
        running = dir(key);
        return ref(branch(key)).then(current => {
          head = current;
          check(head !== draft.base, "Fixture did not advance the applied base");
          return binary ? engine.applyDraft(key, draft.id, draft.generation) : engine.recordDraft(key, rel, original);
        });
      }).then(receipt => {
        token = engine.conflict(key)?.incomingTip;
        if (binary)
          check(!receipt.ok && token === receipt.draftConflict, "Apply did not flag the overlapping blob");
        else
          check(receipt.ok && receipt.value?.changes[rel] === original && !!token && receipt.value.resolveTip === token,
            "Retyping the original bytes erased an overlapping edit");
        return engine.conflictFile(key, rel, token);
      }).then(receipt => {
        if (binary) {
          check(receipt.ok && receipt.value.mine === mine && receipt.value.incoming === undefined,
            "Resolver could not offer whole-file incoming for an undecodable blob");
          return result(engine.resolveFile(key, rel, receipt.value.wholeIncoming, undefined, token));
        }
        check(receipt.ok && receipt.value.mine === original, "Resolver did not expose the retained edit");
        return result(engine.resolveFile(key, rel, original, undefined, token));
      }).then(() => result(engine.completeMerge(key, undefined, token)))
      .then(() => Promise.all([result(engine.recoverDraft(key)), ref(branch(key))]))
      .then(([draft, current]) => {
        check(current === head && dir(key) === running, "Finish changed applied history or native selection");
        if (binary) {
          check(!draft, "Taking the undecodable blob retained a draft overlay");
          return git(["rev-parse", head + ":" + rel]).then(blob =>
            fixture(["/usr/bin/git", "hash-object", running + "/" + rel]).then(bytes => {
              check(blob.text === bytes.text, "Taking incoming changed the installed blob bytes");
              pass(40);
            }));
        }
        check(draft.base === head && draft.changes[rel] === original, "Finish lost the restored text");
        return result(engine.applyDraft(key, draft.id, draft.generation)).then(() => {
          check(value(key) === "shipped", "Explicit Apply did not load the preserved edit");
          pass(39);
        });
      });
  }

  function unitMergePath(engine) {
    const selection = engine._selection, alerts = engine._alerts;
    const conflict = {files: ["Value.qml"]};
    try {
      engine._selection = {[clean]: "test-selection"};
      engine._setConflict(clean, conflict);
      check(engine._activeConflict(clean, "Value.qml") === conflict, "merge gate rejected an unresolved path");
      let rejected = false;
      try { engine._activeConflict(clean, "Shipped.qml"); } catch (error) { rejected = true; }
      check(rejected, "merge gate admitted an unrelated file");
    } finally {
      engine._selection = selection;
      engine._alerts = alerts;
    }
  }

  function unitOperationOrder(engine) {
    const order = [];
    const run = n => engine._operation(clean, () => {
      check(engine.busyPlugins[clean], "queue let go of ownership during a request");
      order.push(n);
      return n;
    }, false, true, undefined, true);
    return Promise.all([result(run(1)), result(run(2)), result(run(3))]).then(values => {
      check(order.join() === "1,2,3" && order.join() === values.join(), "queued requests lost FIFO order");
      check(!engine.busyPlugins[clean] && !engine._operationQueue.has(clean), "queue kept ownership after settling");
      const rejected = engine._operation(clean, () => { throw new Error("unit action refusal"); },
        false, true, () => { throw new Error("unit feedback refusal"); });
      return Promise.all([rejected.then(() => {
        throw new Error("expected the feedback error to propagate");
      }, error => check(error.message === "unit feedback refusal", "unexpected feedback rejection")), result(run(4))]);
    }).then(([, value]) => {
      check(value === 4 && !engine.busyPlugins[clean], "feedback rejection stranded a queued request");
    });
  }

  function unitAcceptedDraft(engine) {
    const draft = {id: "1", generation: 1};
    let landed = false, cleanupAttempts = 0;
    const hash = "a".repeat(40);
    const repo = {
      draftCandidate: journal => Promise.resolve(journal === draft ? hash : ""),
      contains: value => Promise.resolve(landed && value === hash),
      recordDraft: value => {
        check(value === null, "cleanup tried to write draft text");
        cleanupAttempts++;
        return cleanupAttempts === 1 ? Promise.reject(new Error("unit cleanup refusal")) : Promise.resolve();
      }
    };
    return engine._recoverAcceptedDraft(clean, repo, draft).then(pending => {
      check(pending === draft && cleanupAttempts === 0, "detached candidate was treated as accepted");
      landed = true;
      return engine._recoverAcceptedDraft(clean, repo, draft);
    }).then(accepted => {
      check(accepted === null && cleanupAttempts === 1, "cleanup refusal resurrected an accepted draft");
      return engine._recoverAcceptedDraft(clean, repo, draft);
    }).then(accepted => {
      check(accepted === null && cleanupAttempts === 2, "accepted cleanup was not retried");
    });
  }

  function unitLocalDraftBase(engine) {
    const order = [], draft = {id: "1", generation: 1, base: "old", changes: {"Value.qml": "mine"}};
    const target = {base: "incoming", head: "old", receipt: {tip: "incoming", version: "1.1.0", activationId: 0},
      selected: "", directory: "installed", advance: true};
    let overlap = true;
    const repo = {
      compareDraft: (value, base) => {
        check(value === draft && base === target.base, "carry did not inspect the target capture");
        order.push("compare");
        return Promise.resolve({files: overlap ? ["Value.qml"] : []});
      },
      validateDraftChanges: () => Promise.resolve(),
      recordDraft: value => {
        order.push("write:" + value.base);
        return Promise.reject(new Error("unit write refusal"));
      }
    };
    return engine._prepareDraft(clean, repo, draft, target).then(prepared => {
      const token = prepared.conflict.incomingTip;
      check(order.join() === "compare" && engine.conflict(clean).files[0] === "Value.qml",
        "overlap touched the checkout/journal or lost the conflicted path");
      check(engine._activeDraftConflict(clean, "Value.qml", token).draft === draft, "resolver rejected its own token");
      engine._abortDraftConflict(clean, token);
      overlap = false;
      return engine._prepareDraft(clean, repo, draft, target);
    }).then(() => {
      throw new Error("unit write unexpectedly succeeded");
    }, error => {
      check(error.message === "unit write refusal" && order.join() === "compare,compare,write:incoming"
        && !engine._draftBuffers.has(clean), "failed reconciliation shadowed the previous durable journal");
    });
  }

  function unitDraftEditNormalization(engine) {
    const rel = "Value.qml";
    let head = "old", files = [], available = true, comparisons = 0;
    const repo = {
      captureTip: () => available ? Promise.resolve({tip: head, version: Registry.getPluginManifest(clean).version})
        : Promise.reject(new Error("unit capture unavailable")),
      contains: () => Promise.resolve(true), head: () => Promise.resolve(head),
      revisionHash: () => Promise.resolve(head),
      compareDraft: (draft, base) => {
        ++comparisons;
        check(draft.base === "old" && base === head && draft.changes[rel] === "old text", "wrong equality comparison");
        return Promise.resolve({files});
      }
    };
    const selection = engine._selection;
    // Target lookup takes the old/capture branches through production code;
    // use the actual selected fork so the serving receipt guard still runs.
    return result(engine.fork(clean)).then(() => {
      const canDrop = text => engine._canDropDraftEdit(clean, repo, "old", rel, text, "old text");
      return canDrop("new text").then(drop => {
        check(!drop && comparisons === 0, "normalization erased different text");
        return canDrop("old text");
      }).then(drop => {
        check(drop && comparisons === 0, "same target did not cancel an unchanged edit");
        head = "new";
        return canDrop("old text");
      }).then(drop => {
        check(drop && comparisons === 1, "disjoint target did not cancel an unchanged path");
        files = [rel];
        return canDrop("old text");
      }).then(drop => {
        check(!drop && comparisons === 2, "normalization erased an overlapping edit");
        available = false;
        return canDrop("old text");
      }).then(drop => {
        check(!drop && comparisons === 2, "unavailable target erased the edit");
      });
    }).then(() => result(engine.unfork(clean))).then(() => {
      check(engine._selection[clean] === selection[clean], "unit left fixture selected");
    });
  }

  function reviewUnits() {
    const engine = backend();
    unitMergePath(engine);
    return unitOperationOrder(engine).then(() => unitAcceptedDraft(engine))
      .then(() => unitLocalDraftBase(engine)).then(() => unitDraftEditNormalization(engine)).then(() => pass(31));
  }

  function update(key) {
    return waitFor(() => Service.findAvailablePlugin(key), "catalog update entry").then(() =>
      new Promise((resolve, reject) => {
        Service.updatePlugin(key, (ok, error) => ok ? resolve() : reject(new Error(error || "Update refused")));
      }));
  }
  function uninstall() {
    return new Promise(resolve => Service.uninstallPlugin(owner, (ok, error) => resolve({ok, error})));
  }

  function fixture(args, allowed) {
    return new Promise((resolve, reject) => {
      const process = fixtureProcess.createObject(root, {command: args, finish: (code, status, text) => {
        if (!status && (code === 0 || code === allowed))
          resolve({code, text});
        else
          reject(new Error(args.join(" ") + " exited " + code));
      }});
      check(process, "could not create fixture process");
      process.running = true;
    });
  }

  function slot(key) { return key.slice(7) + "-" + key.slice(0, 6); }
  function branch(key) { return "refs/heads/plugin/" + slot(key); }
  function tag(key, version) { return "refs/tags/upstream/" + slot(key) + "/" + version; }
  function capture(key) { return "refs/playground/capture/" + slot(key); }
  function repoDir() { return oldApi().dataDir + "/repo.git"; }
  function git(args, allowed) {
    return fixture(["/usr/bin/env", "GIT_CONFIG_GLOBAL=/dev/null", "GIT_CONFIG_NOSYSTEM=1", "/usr/bin/git",
      "--git-dir=" + repoDir()].concat(args), allowed);
  }
  function ref(name) { return git(["rev-parse", name]).then(result => result.text); }
  function optionalRef(name) { return git(["for-each-ref", "--format=%(objectname)", name]).then(result => result.text); }
  function readJson(path, missing) {
    return fixture(["/usr/bin/cat", path], missing ? 1 : undefined).then(result => result.code ? {} : JSON.parse(result.text));
  }
  function captures(key) {
    const file = Registry.getInstalledPluginDir(key).replace(/\/[^/]+$/, "/.versions.json");
    return readJson(file).then(state => Object.values(state.captures || {}).sort((a, b) => a.activationId - b.activationId));
  }
  function waitForFile(condition, message) {
    let result, failure, busy;
    return waitFor(() => {
      if (failure)
        throw failure;
      if (!busy && !result) {
        busy = true;
        condition().then(value => { result = value; busy = false; }, error => { failure = error; });
      }
      return result;
    }, message);
  }
  function waitForAcks(key) {
    return waitForFile(() => captures(key).then(records => !records.length), "store capture acknowledgement");
  }
  function lock(name) { return fixture(["/usr/bin/touch", repoDir() + "/" + name + ".lock"]); }
  function unlock(name) { return fixture(["/usr/bin/rm", repoDir() + "/" + name + ".lock"]); }
  function editedFork(key) {
    return result(backend().fork(key)).then(() => result(backend().saveFile(key, "Value.qml", qml("kid"))));
  }

  function prepareConflict() {
    const engine = backend();
    return editedFork(collide)
      .then(() => result(engine.saveFile(collide, "[Literal].qml", qml("kid kept it"))))
      .then(() => result(engine.recordDraft(collide, "Shipped.qml", qml("unapplied"))))
      .then(() => update(collide))
      .then(() => waitFor(() => engine.conflict(collide) && !engine.busyPlugins[collide], "editable update conflict"))
      .then(() => waitForAcks(collide))
      .then(() => ref(capture(collide))).then(tip => {
        check(installed(collide, "1.1.0") && value(collide) === "kid" && upstream(collide) === "old",
          "installed update displaced the serving fork before Finish");
        check(engine.conflict(collide).files.slice().sort().join(",") === "Value.qml,[Literal].qml", "expected both conflicts");
        return {tip, path: dir(collide)};
      });
  }

  function checkConflictFlow(stage, current) {
    const engine = backend();
    if (stage === "conflict-regions") {
      return result(engine.conflictFile(collide, "Value.qml")).then(file => {
        check(Array.isArray(file.parts), "Conflict regions unavailable");
        const reconstruct = side => file.parts.map(part => part.text ?? part[side]).join("");
        const blocks = file.parts.filter(part => part.text === undefined);
        check(blocks.length === 1 && blocks[0].mine.includes('"kid"') && blocks[0].incoming.includes('"shipped conflict"')
          && file.parts.some(part => part.text?.includes("import QtQuick")), "Expected a real edit region and common source");
        check(reconstruct("mine") === file.mine && reconstruct("incoming") === file.incoming,
          "Conflict region text did not round-trip both sides");
        check(dir(collide) === current.path && value(collide) === "kid", "Inspection changed native selection");
        return result(engine.conflictFile(collide, "[Literal].qml"));
      }).then(file => {
        check(file.parts === null && file.incoming === null, "Deletion must be selected as a whole file");
        pass(34);
      });
    }
    if (stage === "conflict-inspection") {
      check(typeof engine.conflictFile === "function", "Conflict side inspection unavailable");
      return result(engine.conflictFile(collide, "Value.qml")).then(file => {
        check(file.mine === qml("kid") && file.incoming === qml("shipped conflict"), "inspection did not read both exact index blobs");
        return result(engine.conflictFile(collide, "[Literal].qml"));
      }).then(file => {
        check(file.mine === qml("kid kept it") && file.incoming === null, "missing side was not distinct from text");
        return engine.conflictFile(collide, ":(glob)*");
      }).then(receipt => {
        check(!receipt.ok, "inspection accepted a nonexistent literal path");
        pass(26);
      });
    }
    if (stage === "conflict-resume") {
      check(typeof engine.resumeMerge === "function", "Explicit conflict resume unavailable");
      return engine.resumeMerge(collide).then(receipt => {
        check(!receipt.ok && engine.conflict(collide)?.files.length === 2, "resumed an already active merge");
        pass(29);
      });
    }
    return engine.completeMerge(collide).then(receipt => {
      check(!receipt.ok, "Finish accepted unresolved files");
      return result(engine.resolveFile(collide, "Value.qml", qml("mixed")));
    }).then(() => result(engine.abortMerge(collide))).then(() => {
      const waiting = engine.conflict(collide);
      check(waiting?.waiting === true && waiting.incomingTip === current.tip, "Cancel lost the exact waiting update");
      check(dir(collide) === current.path && value(collide) === "kid", "Cancel changed the native selection");
      return waitForFile(() => readJson(Registry.getPluginStateFile(owner), true).then(state => state[collide] === current.path), "persisted old selection");
    }).then(() => pass(27));
  }

  function restoreWaitingConflict() {
    const engine = backend();
    return ref(capture(collide)).then(tip => {
      const waiting = engine.conflict(collide);
      check(waiting?.waiting && waiting.incomingTip === tip && value(collide) === "kid",
        "cold start did not keep the same update waiting");
      const pathBefore = dir(collide);
      let later;
      return update(collide).then(() => waitFor(() => installed(collide, "1.2.0"), "newer update installed"))
        .then(() => waitForAcks(collide)).then(() => ref(capture(collide))).then(captured => {
          later = captured;
          check(later !== tip && engine.conflict(collide)?.incomingTip === tip && dir(collide) === pathBefore,
            "new capture displaced the waiting update or the old selection");
          return result(engine.retryUpdate(collide));
        }).then(() => {
          check(engine.conflict(collide)?.waiting && dir(collide) === pathBefore, "Retry reopened a cancelled merge");
        }).then(() => {
        return result(engine.resumeMerge(collide));
      }).then(() => {
        const active = engine.conflict(collide);
        check(!active.waiting && active.incomingTip === tip && active.files.join(",") === "[Literal].qml",
          "Resume changed the capture or lost matching resolution text");
        return result(engine.resolveFile(collide, "[Literal].qml", null));
      }).then(() => result(engine.completeMerge(collide))).then(path => {
        check(dir(collide) === path && value(collide) === "mixed" && upstream(collide) === "later" && !engine.conflict(collide),
          "Finish did not serve the resolution followed by the later update");
        return Promise.all([ref(branch(collide) + "^2"), ref(branch(collide) + "^1^2"), ref(later + "^"),
          result(engine.recoverDraft(collide))]);
      }).then(([latestParent, resumedParent, latestCaptureParent, draft]) => {
        check(latestParent === later && resumedParent === tip && latestCaptureParent === tip
          && draft?.changes["Shipped.qml"] === qml("unapplied"), "Finish misordered merge/capture parents or lost the draft");
        pass(28);
      });
    });
  }
  function safeRetryToast() {
    const errors = toasts.filter(toast => toast.type === "error");
    return errors.length === 1 && errors[0].title === "playground-clean"
      && errors[0].description === "That change didn't finish. Try again.";
  }

  function findItem(item, name) {
    if (item?.objectName === name)
      return item;
    for (const child of item?.children || []) {
      const match = findItem(child, name);
      if (match)
        return match;
    }
    return null;
  }

  function libraryCard(key) {
    const drawer = findItem(main(owner)?.editorWindow?.contentItem, "playgroundLibraryDrawer");
    return drawer?.visible ? findItem(drawer, "libraryCard:" + key) : null;
  }

  function canClick(item) {
    return item?.visible && item.enabled && item.width > 0 && item.height > 0;
  }

  function openFixtureLibrary() {
    main(owner).toggleEditor();
    return waitFor(() => main(owner).editorWindow?.visible, "editor window").then(() => {
      const tool = findItem(main(owner).editorWindow.contentItem, "playgroundLibraryButton");
      check(canClick(tool), "Library tool not visible");
      tool.clicked();
    });
  }

  function clickLibraryRetry() {
    const control = () => findItem(libraryCard(clean), "libraryRetry");
    return waitFor(() => canClick(control()), "visible Retry update").then(() => {
      check(control().text === "Retry update", "Retry label not rendered");
      control().clicked();
    });
  }

  function captureRetryFrame(name) {
    const output = Quickshell.env("PLAYGROUND_CAPTURE");
    if (!output)
      return Promise.resolve();
    // Capture after the drawer and card have finished laying out on the VM output.
    return fixture(["/usr/bin/timeout", "6", "/usr/bin/bash", "-ec",
      'sleep .4; exec grim "$1"', "bash", output + "/" + name + ".png"]);
  }

  function checkFailedLibraryRetry(beforePath) {
    const feedback = () => findItem(libraryCard(clean), "libraryFeedback");
    return openFixtureLibrary().then(() => clickLibraryRetry()).then(() => waitFor(() => {
      const card = libraryCard(clean);
      const label = feedback();
      return card && !card.busy && label?.visible && label.text && label.height > 0;
    }, "failed Retry feedback")).then(() => {
      check(dir(clean) === beforePath && upstream(clean) === "old" && backend().updatePaused(clean),
        "failed Retry changed the native selection or cleared its paused state");
      return captures(clean);
    }).then(records => {
      check(records.length === 1 && records[0].held, "failed Retry released the payload");
      return captureRetryFrame("retry-failed");
    }).then(() => {
      const text = feedback().text;
      console.log("PLAYGROUND_BOUNDARY: Library Retry feedback " + JSON.stringify(text));
      check(!text.includes(".lock") && !text.includes("refs/"), "Library Retry showed technical command output");
      check(text === "That change didn't finish. Try again.", "Retry did not show the localized failure");
      check(safeRetryToast(), "Background Retry leaked technical output or showed duplicate feedback");
    });
  }

  function importRetry(useLibrary) {
    const blocked = tag(clean, "1.1.0");
    let path, before, previousCapture;
    return editedFork(clean).then(served => {
      path = served;
      return Promise.all([ref(branch(clean)), optionalRef(capture(clean))]);
    }).then(([head, tip]) => {
      before = head;
      previousCapture = tip;
      return lock(blocked);
    }).then(() => update(clean))
      .then(() => waitFor(() => backend().updatePaused(clean) && !backend().busyPlugins[clean], "Git tag lock rejection"))
      .then(() => git(["show-ref", "--verify", "--quiet", blocked], 1))
      .then(missing => {
        check(missing.code === 1 && installed(clean, "1.1.0") && dir(clean) === path && upstream(clean) === "old",
          "rejected Git tag changed the serving revision or was actually recorded");
        return Promise.all([ref(branch(clean)), optionalRef(capture(clean)), captures(clean)]);
      }).then(([head, tip, records]) => {
        check(head === before && tip === previousCapture, "rejected Git tag advanced the fork or capture ref");
        check(records.length === 1 && records[0].held, "rejected Git transaction released the payload");
        console.log("PLAYGROUND_BOUNDARY: installed 1.1.0, Git tag rejected, old fork still serving");
        return useLibrary ? checkFailedLibraryRetry(path) : undefined;
      }).then(() => unlock(blocked))
      .then(() => useLibrary ? clickLibraryRetry() : result(backend().retryUpdate(clean)))
      .then(() => waitFor(() => upstream(clean) === "new" && !backend().busyPlugins[clean], "capture retry must serve installed 1.1.0"))
      .then(() => Promise.all([ref(blocked), ref(blocked + "^"), ref(tag(clean, "1.0.0")),
        git(["rev-list", "--parents", "-n1", branch(clean)]), optionalRef(capture(clean))]))
      .then(([captured, parent, first, merge, receipt]) => {
        check(parent === first && merge.text.split(" ").slice(1).join(" ") === before + " " + captured
          && dir(clean).endsWith(merge.text.slice(0, 12)) && value(clean) === "kid", "retry did not capture and serve exactly the original update");
        check(receipt === captured, "retry never persisted the Git capture receipt");
        return waitForAcks(clean);
      }).then(() => {
        if (!useLibrary) {
          pass(13);
          return;
        }
        return waitFor(() => {
          const card = libraryCard(clean);
          const version = findItem(card, "libraryInstalled");
          return card && !card.busy && !findItem(card, "libraryRetry")?.visible
            && version?.visible && version.text.includes("1.1.0") && !findItem(card, "libraryFeedback")?.visible;
        }, "completed Retry and installed version in Library")
          .then(() => captureRetryFrame("retry-recovered")).then(() => pass(35));
      });
  }

  function clickVisibleItem(locate, description) {
    return waitFor(() => canClick(locate()), description).then(() => locate().clicked());
  }

  function libraryVersion(commit) {
    return findItem(libraryCard(clean), "libraryVersion:" + commit);
  }

  function clickVersionAction(commit, action) {
    return waitFor(() => libraryVersion(commit), "Library history row").then(() => {
      const focus = libraryVersion(commit).children.find(item => item.activeFocusOnTab);
      check(focus?.visible, "Library version has no visible keyboard focus target");
      focus.forceActiveFocus(Qt.TabFocusReason);
      return clickVisibleItem(() => findItem(libraryVersion(commit), action), action);
    });
  }

  function journalPath() { return oldApi().dataDir + "/drafts/" + slot(clean) + "/draft.json"; }
  function namesPath() { return oldApi().dataDir + "/names/" + slot(clean) + ".json"; }
  function journalDigest() {
    return fixture(["/usr/bin/sha256sum", journalPath()]).then(result => result.text.split(" ")[0]);
  }

  function restoreFixtureSource(label) {
    return "import QtQuick\nQtObject {\n  property string label: " + JSON.stringify(label) + "\n}\n";
  }

  function sourceTab(win, file) {
    const view = findItem(win.contentItem, "playgroundSourceTabs");
    return findItem(view?.itemAtIndex(win.documents.tabs.findIndex(tab => tab.key === clean && tab.file === file)),
      "playgroundSourceTab");
  }

  function sourceTabDirty(win, file) {
    return findItem(sourceTab(win, file), "playgroundSourceTabDirty")?.visible;
  }

  function visibleSource(win, file) {
    const text = findItem(win.contentItem, "playgroundCodeText");
    return win.openedFile?.file === file && canClick(text) ? text : null;
  }

  function editorDraftResolve(binary) {
    const engine = backend(), key = collide, file = binary ? binaryAsset : "Value.qml";
    const initial = binary ? "old artwork" : "shipped";
    function contents(label) {
      return binary ? label + "\n" : qml(label);
    }
    const typed = contents(initial + " draft"), latest = contents(initial + " draft revised");
    const incoming = binary ? undefined : qml("shipped conflict");
    const journal = oldApi().dataDir + "/drafts/" + slot(key) + "/draft.json";
    let win, running, request, revision, firstTip;
    const item = name => findItem(win.contentItem, name);
    const source = () => visibleSource(win, file);
    const resolver = () => item("playgroundEditorPane").activeConflict;
    const click = name => clickVisibleItem(() => item(name), name);
    function unchanged() {
      check(dir(key) === running && Registry.workingCopySelection(key) && value(key) === "shipped conflict",
        "Editor reconciliation changed the native selection");
    }
    return result(engine.fork(key)).then(() => {
      main(owner).toggleEditor();
      return waitFor(() => main(owner).editorWindow?.visible, "editor window for the overlap test");
    }).then(() => {
      win = main(owner).editorWindow;
      const plugin = engine.editorPlugins().find(row => row.pluginId === key);
      check(plugin, "The overlap fixture lacks an editor preview role");
      check(win.addPlugin(plugin), "Could not add the overlap fixture to the editor");
      win.openFile(key, file);
      return waitFor(() => source()?.text === contents(initial), "fork text in the open tab");
    }).then(() => {
      const editor = source();
      editor.insert(editor.text.indexOf(initial) + initial.length, " draft");
      check(editor.text === typed, "Fixture did not edit the open document");
      return waitForFile(() => readJson(journal, true).then(draft => draft.changes?.[file] === typed),
        "editor persisted the draft before the installed update");
    }).then(() => update(key))
      .then(() => waitFor(() => source()?.text === typed && value(key) === "shipped conflict"
        && win.openedFile.revision === engine.appliedDirectory(key)
        && !engine.busyPlugins[key], "updated fork text in the open tab"))
      .then(() => {
        check(!engine.conflict(key), "Fixture update created a Git conflict");
        running = dir(key);
        request = win.openedFile.request;
        revision = win.openedFile.revision;
        return click("playgroundApply");
      }).then(() => waitFor(() => resolver()?.draft, "draft resolver after Apply")
        .catch(() => { throw new Error(binary ? "Editor did not offer Take Incoming for the undecodable file"
          : "Editor did not open the overlapping draft resolver"); })).then(() => {
        unchanged();
        for (const name of ["playgroundUndo", "playgroundRedo"]) {
          const button = item(name);
          check(button && !button.visible && !button.visualFocus, `${name} was not hidden during conflict resolution`);
        }
        firstTip = resolver().session.tip;
        check(resolver().current.kind === "draft" && resolver().draft.file.mine === typed
          && resolver().draft.file.incoming === incoming, "Existing resolver displayed the wrong sides");
        return click("conflictCancel");
      }).then(() => waitFor(() => !resolver() && source()?.text === typed, "Cancel restored the draft tab"))
      .then(() => {
        const editor = source();
        editor.insert(editor.text.indexOf("draft") + "draft".length, " revised");
        check(editor.text === latest, "Fixture did not edit the stale draft");
        return waitFor(() => resolver()?.draft?.file.mine === latest && resolver().session.tip !== firstTip,
          "editing the stale draft reopened the resolver with the latest text");
      })
      .then(() => click("conflictTakeIncoming"))
      .then(() => waitFor(() => resolver()?.files.length === 0, "Take incoming resolved the file"))
      .then(() => click("conflictFinish"))
      .then(() => waitFor(() => !resolver() && (binary || source()?.text === incoming), "Finish refreshed the visible tab"))
      .then(() => {
        unchanged();
        check(win.openedFile.request === request && win.openedFile.revision === revision,
          "Finish re-opened the tab or changed its native revision");
        if (!binary) {
          pass(38);
          return;
        }
        return result(engine.recoverDraft(key)).then(draft => {
          check(!draft, "Take Incoming kept a draft overlay over the original bytes");
          pass(41);
        });
      });
  }

  function libraryRestore() {
    const engine = backend();
    const name = "My older edit";
    const draftText = qml("unapplied");
    let win, older, before, beforePath, restored, draftDigest, cleanRequest, dirtyRequest, stopRenameTrace;
    const valueSource = () => visibleSource(win, "Value.qml");
    const cleanSource = () => visibleSource(win, "Shipped.qml");
    const clear = () => findItem(libraryCard(clean), "libraryClear");
    const confirm = () => findItem(libraryCard(clean), "libraryConfirmText");
    const traceRename = (step, value) => console.log("PLAYGROUND_RENAME:", step, JSON.stringify(value));
    return editedFork(clean).then(() => ref(branch(clean))).then(head => {
      older = head;
      return update(clean);
    }).then(() => waitFor(() => upstream(clean) === "new" && !engine.busyPlugins[clean], "merged update serving"))
      .then(() => waitForAcks(clean)).then(() => ref(branch(clean))).then(head => {
        before = head;
        beforePath = dir(clean);
        check(before !== older && installed(clean, "1.1.0") && value(clean) === "kid", "Library fixture did not serve the merged fork");
        main(owner).toggleEditor();
        win = main(owner).editorWindow;
        const plugin = engine.editorPlugins().find(row => row.pluginId === clean);
        check(win?.visible && plugin && win.addPlugin(plugin), "could not add the updated fork to the editor");
        win.openFile(clean, "Shipped.qml");
        return waitFor(() => cleanSource()?.text === restoreFixtureSource("new"), "clean editor tab displays the merged source");
      }).then(() => {
        cleanRequest = win.openedFile.request;
        win.openFile(clean, "Value.qml");
        return waitFor(() => valueSource()?.text === qml("kid"), "second editor tab displays the saved edit");
      }).then(() => {
        dirtyRequest = win.openedFile.request;
        const editor = valueSource();
        const start = editor.text.indexOf("kid");
        // Use one insertion event on the real control, just like ordinary typing.
        editor.insert(start + 3, " (draft)");
        const typed = qml("kid (draft)");
        check(editor.text === typed, "fixture did not edit the real text control");
        return waitForFile(() => readJson(journalPath(), true).then(draft => draft.changes?.["Value.qml"] === typed),
          "typed draft persisted");
      }).then(() => waitFor(() => sourceTabDirty(win, "Value.qml") === true
          && sourceTabDirty(win, "Shipped.qml") === false && !engine.busyPlugins[clean],
          "dirty marker only on the edited tab"))
      .then(() => journalDigest()).then(digest => {
        draftDigest = digest;
        return clickVisibleItem(() => findItem(win.contentItem, "playgroundLibraryButton"), "Library button");
      }).then(() => clickVersionAction(older, "libraryRename"))
      .then(() => waitFor(() => canClick(findItem(libraryVersion(older), "libraryNameInput")), "rename input"))
      .then(() => {
        const input = findItem(libraryVersion(older), "libraryNameInput");
        const initial = input.text;
        input.text = name;
        traceRename("field", {commit: older, initial, expected: name, actual: input.text});
        stopRenameTrace = RenameTrace.watchSave(libraryCard(clean).actions, traceRename);
        return clickVisibleItem(() => findItem(libraryVersion(older), "librarySaveName"), "Save name");
      }).then(() => waitFor(() => findItem(libraryVersion(older), "libraryVersionLabel")?.text === name
        && !libraryCard(clean).busy, "renamed Library row"))
      .then(() => {
        stopRenameTrace();
        traceRename("history label", name);
      }, error => {
        stopRenameTrace?.();
        const row = libraryVersion(older);
        const card = libraryCard(clean);
        traceRename("snapshot on failure", {commit: older, error: String(error), row: !!row,
          field: findItem(row, "libraryNameInput")?.text, label: findItem(row, "libraryVersionLabel")?.text,
          busy: card?.busy, feedback: card?.feedback, historyError: card?.historyError});
        throw error;
      })
      .then(() => Promise.all([readJson(namesPath()), ref(branch(clean))])).then(([names, head]) => {
        check(names[older] === name && head === before && dir(clean) === beforePath,
          "naming changed selection/history or failed to persist the name");
        return clickVersionAction(older, "libraryRestore");
      }).then(() => waitFor(() => upstream(clean) === "old" && !libraryCard(clean)?.busy, "restored native version"))
      .then(() => Promise.all([ref(branch(clean)), ref(branch(clean) + "^"), ref(branch(clean) + "^{tree}"),
        ref(older + "^{tree}"), journalDigest(), result(engine.readFile(clean, "Shipped.qml"))]))
      .then(([head, parent, tree, olderTree, digest, readback]) => {
        restored = head;
        const selection = Registry.workingCopySelection(clean);
        check(head !== older && parent === before && tree === olderTree && dir(clean) !== beforePath
          && selection?.owner === owner && Registry.pluginWorkingCopy(clean) === dir(clean)
          && dir(clean).endsWith(head.slice(0, 12)) && installed(clean, "1.1.0") && value(clean) === "kid",
          "Restore did not append and serve the exact older tree");
        check(readback === restoreFixtureSource("old") && digest === draftDigest && win.openedFile.request === dirtyRequest
          && valueSource()?.text === qml("kid (draft)") && sourceTabDirty(win, "Value.qml") === true,
          "Restore changed the dirty tab or journal, or readFile serves the wrong text");
        return clickVisibleItem(() => sourceTab(win, "Shipped.qml"), "already-open clean tab");
      }).then(() => waitFor(() => cleanSource() && !win.openedFile.loading && !win.openedFile.read,
        "clean tab settled after restore"))
      .then(() => captureRetryFrame("restore-readback")).then(() => {
        console.log("PLAYGROUND_BOUNDARY: installed=1.1.0 native upstream=old, backend source=old, visible source="
          + JSON.stringify(cleanSource()?.text) + ", journal unchanged");
        check(cleanSource()?.text === restoreFixtureSource("old"), "Library Restore left stale text in the open clean tab");
        check(win.openedFile.request === cleanRequest, "Library Restore replaced the open clean tab");
        // Opening a document dismisses the drawer. Reopen it for the Clear flow.
        if (!libraryCard(clean))
          return clickVisibleItem(() => findItem(win.contentItem, "playgroundLibraryButton"), "Library button after Restore");
      }).then(() => clickVisibleItem(clear, "Clear completely"))
      .then(() => waitFor(() => confirm()?.visible && clear()?.text === "Discard my changes", "clear confirmation"))
      .then(() => captureRetryFrame("clear-confirm"))
      .then(() => clickVisibleItem(() => findItem(libraryCard(clean), "libraryCancelClear"), "Cancel Clear"))
      .then(() => waitFor(() => !confirm()?.visible && clear()?.text === "Clear completely", "canceled confirmation"))
      .then(() => Promise.all([ref(branch(clean)), readJson(namesPath()), journalDigest()])).then(([head, names, digest]) => {
        check(head === restored && dir(clean).endsWith(restored.slice(0, 12)) && names[older] === name && digest === draftDigest,
          "Cancel Clear changed the selected revision or persisted edits");
        return captureRetryFrame("clear-canceled");
      }).then(() => clickVisibleItem(clear, "Clear completely again"))
      .then(() => waitFor(() => confirm()?.visible && clear()?.text === "Discard my changes", "second clear confirmation"))
      .then(() => clickVisibleItem(clear, "Discard my changes"))
      .then(() => waitFor(() => !engine.isForked(clean) && !engine.busyPlugins[clean]
        && !win.documents.tabs.some(tab => tab.key === clean), "clear removed the fork and editor tabs"))
      .then(() => checkClearedLibrary()).then(() => captureRetryFrame("clear-completed")).then(() => pass(36));
  }

  function checkClearedLibrary() {
    check(installed(clean, "1.1.0") && dir(clean) === Registry.getInstalledPluginDir(clean)
      && !Registry.workingCopySelection(clean) && !backend().isForked(clean)
      && value(clean) === "shipped" && upstream(clean) === "new", "Clear did not leave the exact installed runtime serving");
    return Promise.all([git(["for-each-ref", "--format=%(refname)", branch(clean), capture(clean), "refs/tags/upstream/" + slot(clean)]),
      fixture(["/usr/bin/test", "!", "-e", namesPath()]), fixture(["/usr/bin/test", "!", "-e", journalPath()])])
      .then(([refs]) => check(!refs.text, "Clear retained fork refs"));
  }

  function libraryClearReopen() {
    return checkClearedLibrary().then(() => pass(37));
  }

  function captureReplay() {
    const originalApi = oldApi();
    const work = Quickshell.env("PLAYGROUND_WORK");
    let stale, initial, first, firstId, branchBeforeReload;
    return editedFork(clean).then(() => {
      stale = JSON.parse(JSON.stringify(oldApi().state));
      // Only hide the first ack from the real store. Do not change the event's
      // other fields or short-circuit the owner's Git or publish operations.
      const handler = Service._updateInterceptor.handler;
      const updated = handler.updated;
      handler.updated = event => {
        check(event.pluginId === clean && !firstId, "unexpected event on first registration");
        firstId = event.activationId;
        updated(Object.assign({}, event, {acknowledge: () => {}}));
      };
      return update(clean);
    }).then(() => waitFor(() => upstream(clean) === "new" && !backend().busyPlugins[clean], "first capture serving"))
      .then(() => Promise.all([ref(tag(clean, "1.0.0")), ref(tag(clean, "1.1.0")), ref(branch(clean)), captures(clean)]))
      .then(([a, b, head, records]) => {
        initial = a;
        first = b;
        branchBeforeReload = head;
        check(records.length === 1 && records[0].activationId === firstId && records[0].held, "first capture was not retained for replay");
        stale[clean] = dir(clean);
        oldApi().state = stale;
        oldApi().saveState();
        return waitForFile(() => readJson(Registry.getPluginStateFile(owner), true).then(state =>
          state[clean] === stale[clean] && state._upstream?.[clean]?.version === "1.0.0"), "stale metadata was written");
      }).then(() => new Promise((resolve, reject) => {
        check(Service.reloadPlugin(owner, receipt => receipt.status === "completed" ? resolve()
          : reject(new Error("owner reload did not replace the runtime: " + JSON.stringify(receipt)))),
          "owner reload not admitted");
      })).then(() => waitFor(() => main(owner) && oldApi() !== originalApi && backend()?.ready, "new owner restored"))
      .then(() => waitForFile(() => fixture(["/usr/bin/test", "-f", work + "/hold-started"], 1).then(result => !result.code), "replay hold barrier"))
      .then(() => waitFor(() => Service.canPresentPlugin(clean) && !backend().busyPlugins[clean], "target idle before rollback"))
      .then(() => {
        check(Service.rollbackPlugin(clean), "rollback not admitted: previous=" + Registry.previousVersions[clean]);
        return waitFor(() => installed(clean, "1.0.0") && Service.canPresentPlugin(clean), "rollback activation");
      }).then(() => update(clean))
      .then(() => Promise.all([ref(branch(clean)), captures(clean)]))
      .then(([head, records]) => {
        check(records.map(record => record.activationId).join() === [firstId, firstId + 1, firstId + 2].join(), "store did not record replay, rollback and fresh reselect");
        check(head === branchBeforeReload && dir(clean) === stale[clean], "synthetic catch-up overtook the held replay");
        console.log("PLAYGROUND_BOUNDARY: three activations admitted with replay held and stale UI metadata");
        return fixture(["/usr/bin/touch", work + "/release-hold"]);
      }).then(() => optionalRef(capture(clean))).then(receipt => {
        check(receipt, "durable Git capture ref missing on owner reload");
        return waitForAcks(clean);
      }).then(() => waitFor(() => !backend().busyPlugins[clean] && upstream(clean) === "new" && value(clean) === "kid",
        "reselected upstream with kid's edits serving"))
      .then(() => Promise.all([git(["rev-list", "--reverse", capture(clean)]), ref(tag(clean, "1.0.0")),
        ref(tag(clean, "1.1.0")), ref(branch(clean))]))
      .then(([lineage, a, b, head]) => {
        const commits = lineage.text.split("\n");
        check(commits.length === 4 && commits[0] === initial && commits[1] === first && a === initial && b === first,
          "replay was recaptured, fresh activation lost, or a version tag moved");
        check(dir(clean).endsWith(head.slice(0, 12)), "served worktree is not on the final Git branch");
        return Promise.all([ref(commits[2] + "^{tree}"), ref(commits[3] + "^{tree}"), ref(a + "^{tree}"), ref(b + "^{tree}"),
          git(["merge-base", "--is-ancestor", commits[3], head])]);
      }).then(([rollback, reselect, a, b]) => {
        check(rollback === a && reselect === b, "rollback and reselect did not use the immutable shipped trees in order");
        pass(17);
      });
  }

  function dirtySettings(key) {
    check(popup.openPluginSettings(Registry.getPluginManifest(key), "settings"), "could not open real target Settings");
    return waitFor(() => popup.visible && popup.loadedPage(), "target Settings page").then(() => {
      popup.loadedPage().edit();
      check(popup.dirty, "fixture did not create pending settings input");
    });
  }

  function rejectPublication(conflicting) {
    const key = conflicting ? collide : clean;
    let path, before;
    return editedFork(key).then(served => {
      path = served;
      return ref(branch(key));
    }).then(head => {
      before = head;
      if (!conflicting)
        return;
      return update(key).then(() => waitFor(() => backend().conflict(key) && !backend().busyPlugins[key], "conflict before completing"))
        .then(() => result(backend().resolveFile(key, "Value.qml", qml("resolved"))));
    }).then(() => dirtySettings(key)).then(() => {
      const publish = conflicting ? backend().completeMerge(key) : update(key);
      return waitFor(() => popup.discardPending, "publishing a Git merge prompts for dirty target Settings").then(() => {
        popup.keepEditing();
        return publish;
      });
    }).then(receipt => {
      if (conflicting)
        check(receipt?.ok === false, "completeMerge accepted a refused selection");
      return waitFor(() => !backend().busyPlugins[key] && !popup.discardPending, "publication rejection settled");
    }).then(() => git(["rev-list", "--parents", "-n1", branch(key)]))
      .then(merge => {
        const [head, first, second] = merge.text.split(" ");
        check(first === before && second && installed(key, "1.1.0") && dir(key) === path && upstream(key) === "old" && popup.dirty,
          "refused publication did not leave a committed merge and the old runtime");
        console.log("PLAYGROUND_BOUNDARY: Git merge " + head + " committed, old runtime still serving after Keep Editing");
        popup.requestClose();
        popup.confirmDiscard();
        return waitFor(() => !popup.visible && Service.canPresentPlugin(key), "dirty Settings closed");
      });
  }

  function resumePublication(conflicting) {
    const key = conflicting ? collide : clean;
    const committed = Quickshell.env("PLAYGROUND_EXPECTED_MERGE");
    check(/^[0-9a-f]{40}$/.test(committed), "missing pre-restart merge witness");
    return waitFor(() => dir(key)?.endsWith(committed.slice(0, 12)) && upstream(key) === "new"
        && !backend().busyPlugins[key], "restart must serve the exact pending Git merge")
      .then(() => ref(branch(key))).then(head => {
        check(head === committed && value(key) === (conflicting ? "resolved" : "kid"), "retry reran the merge or served the wrong bytes");
        pass(conflicting ? 15 : 14);
      });
  }

  function unforkRetry() {
    const blocked = branch(clean);
    let installedMain;
    return editedFork(clean).then(() => lock(blocked)).then(() => backend().unfork(clean)).then(receipt => {
      check(!receipt.ok && receipt.error.includes(blocked + ".lock"), "did not hit the Git cleanup failure");
      installedMain = main(clean);
      check(installedMain && dir(clean) === Registry.getInstalledPluginDir(clean) && !Registry.pluginWorkingCopy(clean)
        && value(clean) === "shipped", "Git cleanup failed without an installed selection receipt");
      console.log("PLAYGROUND_BOUNDARY: installed runtime serving, Git branch deletion rejected");
      check(backend().isForked(clean) && backend().forkablePlugins().some(row => row.pluginId === clean),
        "failed cleanup hid the fork before Git deletion succeeded");
      return unlock(blocked);
    }).then(() => result(backend().unfork(clean))).then(() => git(["for-each-ref", "--format=%(refname)", blocked,
       capture(clean), "refs/tags/upstream/" + slot(clean)])).then(refs => {
      check(!refs.text && !backend().isForked(clean) && main(clean) === installedMain && !Registry.pluginWorkingCopy(clean),
        "cleanup retry retained Git refs or replaced the installed runtime");
      pass(16);
    });
  }

  function versionNames(reopened) {
    const engine = backend();
    const name = "Purple clock";
    if (reopened) {
      return result(engine.history(clean)).then(rows => {
        check(rows[0]?.name === name && rows[0].label === name && rows[0].current && value(clean) === "violet",
          "cold restart lost the name or selected edit");
        return result(engine.unfork(clean));
      }).then(() => fixture(["/usr/bin/test", "!", "-e", oldApi().dataDir + "/names/" + slot(clean) + ".json"])).then(() => {
        pass(19);
      });
    }

    let original, head, path;
    return result(engine.fork(clean)).then(() => result(engine.history(clean))).then(rows => {
      check(typeof engine.setVersionName === "function", "Version naming unavailable");
      check(rows.length === 1 && rows[0].kind === "original" && rows[0].label === "Original, version 1.0.0",
        "original version lacks a plain history label");
      original = rows[0].commit;
      return result(engine.saveFile(clean, "Value.qml", qml("violet")));
    }).then(served => {
      path = served;
      return result(engine.history(clean));
    }).then(rows => {
      check(rows.length === 2 && rows[0].kind === "edit" && rows[0].current && !rows[1].current, "wrong applied history row");
      head = rows[0].commit;
      const now = new Date(2026, 11, 4, 22, 0);
      check(engine.formatVersionLabel({kind: "edit", date: new Date(2026, 11, 4, 14, 2)}, now) === "Today 14:02"
        && engine.formatVersionLabel({kind: "edit", date: new Date(2026, 11, 3, 18, 30)}, now) === "Yesterday 18:30"
        && engine.formatVersionLabel({kind: "restore"}, now, {date: new Date(2026, 11, 4, 14, 2)}) === "Went back to Today 14:02",
        "relative versions did not use local calendar days");
      return engine.setVersionName(clean, head.slice(0, 12), "Short hash");
    }).then(outcome => {
      check(!outcome.ok, "version name accepted an abbreviated hash");
      return result(engine.fork(other));
    }).then(() => engine.setVersionName(other, head, "Wrong fork")).then(outcome => {
      check(!outcome.ok, "version name accepted an unreachable full hash");
      return result(engine.setVersionName(clean, original, "The original"));
    }).then(() => result(engine.setVersionName(clean, head, name))).then(() => result(engine.history(clean))).then(rows => {
      check(rows.length === 2 && rows[0].commit === head && rows[0].name === name && rows[0].label === name
        && rows[1].label === "The original" && dir(clean) === path, "naming rewrote history or replaced the serving revision");
      pass(18);
    });
  }

  function prepare() {
    const engine = backend();
    const oldClean = main(clean);
    const oldCollide = main(collide);
    const oldOther = main(other);
    let first = "";
    const eligible = engine.forkablePlugins().map(row => row.pluginId).sort();
    check(JSON.stringify(eligible) === JSON.stringify([clean, collide, other].sort()), "wrong catalog eligibility");
    panel.setSource(Registry.pluginFileUrl(owner, "Panel.qml"), {pluginApi: oldApi()});
    panel.active = true;
    return waitFor(() => panel.status === Loader.Ready, "playground panel entry point").then(() => result(engine.fork(clean)))
      .then(path => {
        check(revision(1, path) && dir(clean) === path && value(clean) === "shipped" && main(clean) !== oldClean,
          "fork did not serve revision 1");
        check(main(collide) === oldCollide && main(other) === oldOther && !Registry.pluginWorkingCopy(other), "fork changed another plugin");
        return result(engine.history(clean));
      }).then(history => {
        check(history.length === 1 && history[0].upstream[0] === "1.0.0", "fork history lacks shipped tag");
        first = history[0].commit;
        pass(1);
        return result(engine.files(clean));
      }).then(files => {
        check(files.includes("Value.qml"), "editable sibling missing from file list");
        return result(engine.readFile(clean, "Value.qml"));
      }).then(text => {
        check(text === qml("shipped"), "editable tree differs from installed tree");
        return result(engine.saveFile(clean, "Value.qml", qml("kid")));
      }).then(path => {
        check(revision(2, path) && dir(clean) === path && value(clean) === "kid", "live sibling change not served from revision 2");
        pass(2);
        return result(engine.history(clean));
      }).then(history => {
        check(history.length === 2 && history[1].commit === first, "history did not retain initial commit");
        return result(engine.revertTo(clean, first));
      }).then(path => {
        check(revision(3, path) && dir(clean) === path && value(clean) === "shipped", "revert did not serve original content at a fresh URL");
        return result(engine.history(clean));
      }).then(history => {
         check(history.length === 3 && history[0].kind === "restore" && history[0].label.startsWith("Went back to ")
           && history[2].commit === first, "revert rewrote history or lost its restored version label");
        pass(3);
        return result(engine.saveFile(clean, "Value.qml", qml("kid")));
      }).then(path => {
        check(revision(4, path) && dir(clean) === path && value(clean) === "kid", "no saved revision to restore across restart");
      });
  }

  function oldApi() { return Service.getPluginAPI(owner); }

  function exercise() {
    check(revision(4, dir(clean)) && value(clean) === "kid", "restart did not reapply selection");
    pass(4);
    let path = dir(clean);
    Service.disablePlugin(owner);
    return waitFor(() => !main(owner) && !Registry.pluginWorkingCopy(clean) && value(clean) === "shipped", "disable clears working copy")
      .then(() => {
        check(dir(clean) === Registry.getInstalledPluginDir(clean) && installed(clean, "1.0.0"), "disable did not select installed copy");
        pass(5);
        Service.enablePlugin(owner, true);
        return waitFor(() => backend()?.ready && dir(clean) === path && value(clean) === "kid", "reenable restores the fork");
      }).then(() => update(clean))
      .then(() => waitFor(() => installed(clean, "1.1.0") && dir(clean) !== path && upstream(clean) === "new"
        && !backend().busyPlugins[clean], "clean merge runtime"))
      .then(() => {
        check(value(clean) === "kid" && revision(5, dir(clean)), "clean update lost the edited sibling");
        return result(backend().history(clean));
      }).then(history => {
         check(history[0].kind === "merge" && history[0].label === "Update to 1.1.0 mixed in"
           && history.some(row => row.upstream.includes("1.1.0")), "clean update did not create a labelled merge and upstream tag");
        pass(6);
        return result(backend().fork(collide));
      }).then(() => result(backend().saveFile(collide, "Value.qml", qml("kid conflict"))))
      .then(saved => {
        path = saved;
        return update(collide);
      }).then(() => waitFor(() => backend().conflict(collide) && !backend().busyPlugins[collide], "overlapping update conflict"))
      .then(() => {
        const conflict = backend().conflict(collide);
        check(installed(collide, "1.1.0") && dir(collide) === path && value(collide) === "kid conflict", "conflict replaced live fork");
        check(conflict.upstreamVersion === "1.1.0" && conflict.files.includes("Value.qml"), "conflict files or version missing");
        check(toasts.some(toast => toast.type === "warning" && toast.title === "QML Playground" && toast.description.includes("conflicts with your fork")), "conflict did not post a toast");
        return result(backend().resolveFile(collide, "Value.qml", qml("resolved")));
      }).then(files => {
        check(files.length === 0, "resolveFile did not stage the resolution");
        return result(backend().completeMerge(collide));
      }).then(saved => {
        check(revision(3, saved) && dir(collide) === saved && value(collide) === "resolved" && !backend().conflict(collide), "resolved merge not served");
        pass(7);
        return result(backend().unfork(clean));
      }).then(() => {
        check(!Registry.pluginWorkingCopy(clean) && dir(clean) === Registry.getInstalledPluginDir(clean) && upstream(clean) === "new" && value(clean) === "shipped", "unfork did not serve the installed update");
        pass(8);
        return keepEditing();
      }).then(() => busyTarget());
  }

  function keepEditing() {
    const live = main(collide);
    const data = oldApi().dataDir;
    check(popup.openPluginSettings(Registry.getPluginManifest(collide), "settings"), "could not open real target Settings");
    return waitFor(() => popup.visible && popup.loadedPage(), "target Settings page").then(() => {
      popup.loadedPage().edit();
      check(popup.dirty, "fixture did not create pending settings input");
      const removal = uninstall();
      return waitFor(() => popup.discardPending, "removal prompts to discard target Settings").then(() => {
        popup.keepEditing();
        return removal;
      });
    }).then(receipt => {
      check(receipt.ok === false && oldApi()?.dataDir === data && main(collide) === live && popup.dirty && popup.visible && value(collide) === "resolved",
        "Keep Editing did not cancel owner removal and retain target editing");
      pass(11);
      popup.requestClose();
      popup.confirmDiscard();
      return waitFor(() => !popup.visible && Service.canPresentPlugin(collide), "close dirty fixture Settings");
    });
  }

  function busyTarget() {
    const live = main(collide);
    let held = false;
    const release = Service.registerPluginPresentation(collide, () => { held = true; });
    check(release, "could not hold target retirement");
    const inFlight = new Promise(resolve => Service.clearPluginWorkingCopy(collide, resolve));
    return waitFor(() => held && !Service.canPresentPlugin(collide), "busy target replacement").then(() => uninstall())
      .then(receipt => {
        check(receipt.ok === false && main(owner) && main(collide) === live && value(collide) === "resolved", "busy target did not cancel owner removal");
        Service.cancelPluginRetirement(collide);
        release();
        return inFlight;
      }).then(receipt => {
        check(!receipt.ok && Registry.pluginWorkingCopy(collide), "cancelled target clear changed selection");
        pass(12);
      });
  }

  function removeOwner() {
    check(value(collide) === "resolved" && Registry.pluginWorkingCopy(collide), "no active fork before owner removal");
    return uninstall().then(receipt => {
      check(receipt.ok === true, "owner uninstall failed: " + receipt.error);
      check(!main(owner), "owner uninstall left its main instance loaded");
      check(!Registry.pluginWorkingCopy(collide), "owner uninstall left the target working copy selected");
      check(value(collide) === "shipped conflict" && dir(collide) === Registry.getInstalledPluginDir(collide),
        "owner removed before installed target was serving: " + value(collide) + " at " + dir(collide));
      pass(9);
    });
  }
}

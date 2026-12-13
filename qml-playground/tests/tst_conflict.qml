import QtQuick
import QtTest
import "../Repository.js" as Repository
import "../editor/ConflictDrafts.js" as Drafts
import "../editor/ConflictSessions.js" as Sessions

TestCase {
  name: "ConflictReceipt"

  function test_wholeIncomingDoesNotRequireAnEditableSide() {
    const choice = {takeIncoming: true};
    compare(Drafts.wholeIncoming({wholeIncoming: choice}), choice);
    compare(Drafts.wholeIncoming({incoming: "incoming text"}), "incoming text");
    compare(Drafts.wholeIncoming({incoming: null}), null);
    compare(Drafts.regionSides({mine: "draft", incoming: undefined}), ["mine"]);
    compare(Drafts.regionSides({mine: "draft", incoming: null}), ["mine", "incoming"]);
    compare(Drafts.regionSides({text: "unchanged"}), ["text"]);
  }

  function test_partialChoicesRoundTrip() {
    const file = {parts: [{mine: "original mine\n", incoming: "outside\n"},
      {text: "between\n"}, {mine: "last mine", incoming: "last outside"}]};
    const first = Drafts.draft(file);
    verify(!first.choices.size);
    Drafts.edit(first, 0, "mine", "edited mine\n");
    first.choices.set(0, "mine");
    const choices = JSON.parse(JSON.stringify(Drafts.choices(first)));
    compare(choices, {selected: [[0, "mine"]], edits: [[0, [["mine", "edited mine\n"]]]]});
    const reopened = Drafts.draft(Object.assign({}, file, {choices}));
    compare(Drafts.content(reopened, 0, "mine"), "edited mine\n");
    compare(Drafts.resolution(reopened), undefined);
    reopened.choices.set(2, "incoming");
    compare(Drafts.resolution(reopened), "edited mine\nbetween\nlast outside");
  }

  function test_closeReleasesAllSessionsBeforeDisposal() {
    const sessions = new Map();
    const disposed = [];
    const create = session => ({session, drafts: new Map()});
    const dispose = editor => {
      compare(sessions.size, 0);
      disposed.push(editor);
    };
    Sessions.releaseAll(sessions, dispose);
    compare(disposed.length, 0);
    const first = Sessions.open(sessions, {key: "a:clock", tip: "old"}, create);
    const second = Sessions.open(sessions, {key: "b:clock", tip: "old"}, create);
    const third = Sessions.open(sessions, {key: "a:clock", tip: "new"}, create);
    first.drafts.set("Clock.qml", "unsaved view text");
    Sessions.releaseAll(sessions, dispose);
    compare(disposed.length, 3);
    verify(disposed.includes(first) && disposed.includes(second) && disposed.includes(third));
    const reopened = Sessions.open(sessions, first.session, create);
    verify(reopened !== first);
    compare(reopened.drafts.size, 0);
    verify(!Sessions.release(sessions, first));
    verify(Sessions.open(sessions, first.session, create) === reopened);
  }

  function test_sessionsRetainEditsByPluginAndCapture() {
    const sessions = new Map();
    const create = session => ({session, drafts: new Map()});
    const first = Sessions.open(sessions, {key: "a:clock", tip: "old"}, create);
    first.drafts.set("Clock.qml", "unsaved");
    const second = Sessions.open(sessions, {key: "b:clock", tip: "old"}, create);
    const third = Sessions.open(sessions, {key: "a:clock", tip: "new"}, create);
    verify(first !== second && first !== third);
    compare(second.drafts.size, 0);
    compare(third.drafts.size, 0);
    verify(Sessions.open(sessions, {key: "a:clock", tip: "old"}, create) === first);
    compare(first.drafts.get("Clock.qml"), "unsaved");
    verify(Sessions.release(sessions, first));
    const reopened = Sessions.open(sessions, first.session, create);
    verify(!Sessions.release(sessions, first));
    verify(reopened !== first);
    compare(reopened.drafts.size, 0);
    verify(Sessions.open(sessions, third.session, create) === third);
    compare(Sessions.open(sessions, {key: "unavailable", tip: "new"}, () => null), null);
    verify(Sessions.open(sessions, {key: "unavailable", tip: "new"}, create) !== null);
  }

  function test_editableConflict_data() {
    return [
      {tag: "marker-shaped text and EOF", mode: "100644", incoming: true, exact: true, editable: true},
      {tag: "invalid split still cleans up", mode: "100644", incoming: true, exact: true, invalidSplit: true},
      {tag: "deleted side", mode: "100644", incoming: false, exact: true, editable: true},
      {tag: "non-regular mode", mode: "120000", incoming: true, exact: true, editable: false},
      {tag: "lossy decoding", mode: "100644", incoming: true, exact: false, editable: false}
    ];
  }

  function test_editableConflict(data) {
    const path = "[Literal].qml";
    const mine = "<<<<<<< mine\r\nlocal EOF";
    const incoming = "incoming\n";
    let index = data.mode + " mine 2\t" + path + "\0";
    if (data.incoming)
      index += "100644 incoming 3\t" + path + "\0";
    const dir = "/test/scratch";
    const calls = [];
    const result = (text, code = 0) => Promise.resolve({text, code});
    const run = (args, _env, stdin, _allow) => {
      if (args.includes("ls-files"))
        return result(index);
      if (args.includes("cat-file"))
        return result(args[args.length - 1] === "mine" ? mine : incoming);
      if (args.includes("hash-object"))
        return result((stdin === mine ? (data.exact ? "mine" : "mismatch") : "incoming") + "\n");
      if (args.includes("merge-file"))
        return result(data.invalidSplit ? "unknown\n" : "<<<<<<< mine\n0\n1\n||||||| base\n=======\n2\n>>>>>>> incoming\n", 1);
      return Promise.reject(new Error("Unexpected Git command"));
    };
    const fs = (args, payload) => {
      calls.push(payload ? [args, JSON.parse(payload)] : args);
      return result(args[0] === "stage" ? dir + "\n" : "");
    };
    const repo = Repository.open(run, fs, "/test").forPlugin("abcdef:clock");
    let file, refusal;
    repo.inspectConflict(path).then(value => { file = value; }, error => { refusal = String(error); });
    tryVerify(() => file !== undefined || refusal !== undefined);
    if (data.invalidSplit) {
      compare(refusal, "Error: Invalid conflict output");
    } else if (!data.editable) {
      compare(refusal, data.exact ? "Error: Unsupported conflict mode" : "Error: Unsupported conflict text");
      compare(calls, []);
      return;
    } else {
      verify(file !== undefined, refusal);
      compare(file, {mine, incoming: data.incoming ? incoming : null,
        parts: data.incoming ? [{mine, base: "", incoming}] : null});
    }
    compare(calls, data.incoming ? [["stage", "/test"], [["overlay", dir], {mine: "0\n1\n", base: "", incoming: "2\n"}],
      ["unlink", dir + "/mine"], ["unlink", dir + "/base"], ["unlink", dir + "/incoming"], ["rmdir", dir]] : []);
  }

  function test_diff3DecoderPreservesOriginalLines() {
    const ours = "literal\r\n<<<<<<< mine\nno-newline";
    const theirs = "literal\r\nnew\r\nother\n";
    const {lines, inputs} = Repository.encodeConflictLines([ours, "literal\r\n", theirs]);
    compare(inputs, ["0\n1\n2\n", "0\n", "0\n3\n4\n"]);
    const output = "0\n<<<<<<< mine\n1\n2\n||||||| base\n=======\n3\n4\n>>>>>>> incoming\n";
    compare(Repository.decodeConflictParts(output, lines, 1), [{text: "literal\r\n"},
      {mine: "<<<<<<< mine\nno-newline", base: "", incoming: "new\r\nother\n"}]);
    compare(Repository.decodeConflictParts("", lines, 0), []);
    for (const bad of [output.slice(0, -1), output.replace("=======", "======= suffix"),
        output.replace("4\n", "99\n"), output.replace("2\n", "02\n")]) {
      let refused = false;
      try { Repository.decodeConflictParts(bad, lines, 1); } catch (_) { refused = true; }
      verify(refused);
    }
  }

  function test_selectedPartsNeverNormalizeUntouchedText() {
    const file = {mine: "raw mine", incoming: "raw incoming", parts: [
      {text: "head\r\n"}, {mine: "m\r\n", base: "b\n", incoming: "n\n"},
      {text: "independent\n"}, {mine: "old", base: "before", incoming: "new"}]};
    const state = Drafts.draft(file);
    compare(Drafts.parts(file), file.parts);
    state.choices.set(1, "mine");
    compare(Drafts.content(state, 1, "mine"), "m\r\n");
    compare(Drafts.resolution(state), undefined);
    Drafts.edit(state, 3, "incoming", "new edit");
    state.choices.set(3, "incoming");
    compare(Drafts.resolution(state), "head\r\nm\r\nindependent\nnew edit");
    const absent = Drafts.draft({mine: "", incoming: null, parts: null});
    absent.choices.set(0, "mine");
    compare(Drafts.resolution(absent), "");
    absent.choices.set(0, "incoming");
    compare(Drafts.resolution(absent), null);
  }

  function test_literalPathsAndDeletedSides() {
    const index = "100644 a 1\t[F].qml\0" + "100644 b 2\t[F].qml\0"
      + "100755 c 3\tF.qml\0" + "100644 d 1\tF.qml\0";
    compare(Repository.conflictStages(index, "[F].qml"), {
      base: {mode: "100644", blob: "a"}, mine: {mode: "100644", blob: "b"}, incoming: null
    });
    compare(Repository.conflictStages(index, "F.qml"), {
      base: {mode: "100644", blob: "d"}, mine: null, incoming: {mode: "100755", blob: "c"}
    });
    compare(Repository.conflictStages(index, ":(glob)*"), null);
  }

  function test_replayMatchesEveryInput() {
    const stage = Repository.conflictStages("100644 a 1\tx\0" + "100644 b 2\tx\0", "x");
    verify(Repository.matchingResolution(stage, stage));
    verify(!Repository.matchingResolution(null, stage));
    verify(!Repository.matchingResolution(Object.assign({}, stage, {base: {mode: "100644", blob: "z"}}), stage));
    verify(!Repository.matchingResolution(Object.assign({}, stage, {mine: {mode: "100755", blob: "b"}}), stage));
    verify(!Repository.matchingResolution(Object.assign({}, stage, {incoming: {mode: "100644", blob: "c"}}), stage));
    const original = {baseTip: "base", incomingTip: "incoming", resolutions: []};
    const edited = Repository.rememberResolution(original, "x", "exact\n", stage);
    compare(original.resolutions, []);
    compare(edited.resolutions, [{rel: "x", content: "exact\n", stages: stage}]);
    compare(Repository.rememberResolution(edited, "x", null, stage).resolutions, [{rel: "x", content: null, stages: stage}]);
  }

  function test_recoveryAcrossAbortAndFinish() {
    const waiting = {incomingTip: "incoming", waiting: true};
    const active = {incomingTip: "incoming", waiting: false};
    compare(Repository.conflictRecovery(waiting, "incoming", false), "waiting");
    compare(Repository.conflictRecovery(waiting, "", false), "waiting");
    compare(Repository.conflictRecovery(active, "incoming", false), "active");
    compare(Repository.conflictRecovery(active, "", false), "waiting");
    compare(Repository.conflictRecovery(active, "", true), "finished");
    compare(Repository.conflictRecovery(waiting, "later", false), "mismatch");
    compare(Repository.conflictRecovery(null, "incoming", false), "active");
    compare(Repository.conflictRecovery(null, "", false), "none");
  }
}

import QtQuick
import QtTest
import "../Repository.js" as Repository

TestCase {
  name: "ConflictReceipt"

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

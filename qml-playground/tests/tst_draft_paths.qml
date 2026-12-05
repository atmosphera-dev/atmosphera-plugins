import QtQuick
import QtTest
import "../Repository.js" as Repository

TestCase {
  name: "PlaygroundDraftPaths"

  function test_exactGitEntries() {
    const entries = Repository.treeEntries("040000 tree a\tGroup\0" +
      "100644 blob b\tGroup/Old\tName.qml\0");
    compare(entries.size, 2);
    compare(entries.get("Group"), "040000 tree a");
    compare(entries.get("Group/Old\tName.qml"), "100644 blob b");
  }

  function test_ancestorAndExactLeaf() {
    const rel = "Group/Nested/Sun.qml";
    const before = Repository.treeEntries("040000 tree a\tGroup\0" +
      "100644 blob b\tGroup/Other.qml\0");
    verify(Repository.draftPathUnchanged(before, Repository.treeEntries("040000 tree c\tGroup\0" +
      "040000 tree d\tGroup/Nested\0" + "100644 blob e\tGroup/Nested/Sibling.qml\0"), rel));
    for (const entry of ["100644 blob a", "120000 blob a", "160000 commit a"])
      verify(!Repository.draftPathUnchanged(before, Repository.treeEntries("040000 tree c\tGroup\0" +
        entry + "\tGroup/Nested\0"), rel));
    verify(!Repository.draftPathUnchanged(before, Repository.treeEntries("040000 tree f\t" + rel + "\0"), rel));
    verify(!Repository.draftPathUnchanged(before, Repository.treeEntries("100755 blob b\tGroup/Other.qml\0"), "Group/Other.qml"));
  }

  function test_overlapUsesLiteralPaths() {
    const old = Repository.treeEntries("100644 blob a\t[A].qml\0" + "100644 blob b\tA.qml\0");
    const next = Repository.treeEntries("100644 blob c\t[A].qml\0" + "100644 blob b\tA.qml\0");
    compare(Repository.draftOverlaps(old, next, {"[A].qml": "x", "A.qml": "y"}), ["[A].qml"]);
    verify(Repository.validDraftPath("Folder/[A].qml"));
    verify(!Repository.validDraftPath("Folder/.GiT/A.qml"));
    verify(!Repository.validDraftPath("../A.qml"));
    verify(!Repository.draftPathWritable(next, "A.qml/Sun.qml"));
  }

  function test_rebaseAndRequestIdentity() {
    const draft = {id: "1", generation: 3, base: "old", changes: {"A.qml": "mine"}};
    const receipt = {tip: "capture", activationId: 6, version: "1.2.0"};
    const target = {head: "old", base: "capture", directory: "installed", selected: "", receipt};
    const next = Repository.rebasedDraft(draft, target.base, draft.changes);
    compare(next.id, draft.id);
    compare(next.generation, 4);
    compare(next.base, "capture");
    compare(Repository.rebasedDraft(draft, target.base, {}), null);
    verify(!Repository.sameDraftGeneration(draft, next));
    verify(Repository.sameDraftGeneration(next, Object.assign({}, next)));
    verify(Repository.sameDraftTarget(target, Object.assign({}, target)));
    for (const field of ["base", "head", "directory", "selected"])
      verify(!Repository.sameDraftTarget(target, Object.assign({}, target, {[field]: "other"})));
    for (const field of ["tip", "version", "activationId"])
      verify(!Repository.sameDraftTarget(target, Object.assign({}, target, {receipt: Object.assign({}, receipt, {[field]: "other"})})));
  }

  function test_draftBlobText() {
    compare(Repository.draftBlobText("decoded", true, false), "decoded");
    compare(Repository.draftBlobText("broken", false, true), undefined);
    let thrown = false;
    try { Repository.draftBlobText("broken", false, false); } catch (error) { thrown = error.message === "Unsupported draft text"; }
    verify(thrown);
  }

  function test_resolutionDoesNotDecodeBlob() {
    const rel = "A.qml", comparison = {after: new Map([[rel, "100644 blob incoming"]])};
    const whole = {takeIncoming: true};
    verify(Repository.isDraftResolution(whole));
    verify(Repository.isDraftResolution(null));
    verify(Repository.isDraftResolution("text"));
    verify(!Repository.isDraftResolution(undefined));
    verify(!Repository.isDraftResolution({takeIncoming: false}));
    let answer, hashCalls = 0;
    const hashText = value => {
      ++hashCalls;
      return Promise.resolve(value);
    };
    function resolve(choice, file) {
      answer = undefined;
      Repository.draftChoiceMatchesIncoming(choice, comparison, file, hashText).then(value => answer = value);
      tryVerify(() => answer !== undefined);
      return answer;
    }
    verify(resolve(whole, rel));
    verify(!resolve(null, rel));
    verify(resolve(null, "Missing.qml"));
    compare(hashCalls, 0);
    verify(!resolve("edited", rel));
    verify(resolve("incoming", rel));
    compare(hashCalls, 2);
  }
}

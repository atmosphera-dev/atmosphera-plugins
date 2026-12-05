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
}

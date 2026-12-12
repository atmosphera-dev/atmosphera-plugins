import QtQuick
import QtTest
import "../FileDrafts.js" as FileDrafts
import "../FileItems.js" as FileItems

TestCase {
  id: test
  name: "PlaygroundFileDrafts"

  function test_draftAndIsolatedStage() {
    const item = FileItems.fileItem("/home/tester/Code/Gauge.qml");
    const folder = "/workspace/files/" + item.key;
    const changes = new Map();
    let sequence = 0;
    function fs(argv, data) {
      const [operation, path, file] = argv;
      switch (operation) {
      case "read":
        compare(path + "/" + file, item.path);
        return Promise.resolve({text: JSON.stringify("original")});
      case "write-sidecar":
        compare(path, folder + "/draft");
        changes.set(path, data);
        break;
      case "read-sidecar": return Promise.resolve({text: changes.get(path) ?? "null"});
      case "clear-sidecar": changes.delete(path); break;
      case "sequence": return Promise.resolve({text: String(++sequence)});
      case "mkdir": break;
      case "write": changes.set(path + "/" + file, data); break;
      default: fail(operation);
      }
      return Promise.resolve({text: ""});
    }
    let done = false, failure = null;
    const store = FileDrafts.open(fs, "/workspace", item);
    store.recover().then(journal => {
      compare(journal, null);
      return store.text(journal);
    }).then(value => {
      compare(value, "original");
      return store.write("draft");
    }).then(journal => {
      compare(journal.changes, {"Gauge.qml": "draft"});
      compare(journal.generation, 1);
      return FileDrafts.open(fs, "/workspace", item).recover();
    }).then(journal => store.stage(journal)).then(path => {
      compare(path, folder + "/rev/1");
      compare(changes.get(path + "/Gauge.qml"), JSON.stringify("draft"));
      verify(!changes.has(item.path));
      return store.write("revised");
    }).then(journal => {
      compare(journal.generation, 2);
      return store.stage(journal);
    }).then(path => {
      compare(path, folder + "/rev/2");
      compare(changes.get(folder + "/rev/1/Gauge.qml"), JSON.stringify("draft"));
      return store.write("original");
    }).then(journal => {
      compare(journal, null);
      return store.recover();
    }).then(journal => {
      compare(journal, null);
      done = true;
    }, error => { failure = String(error); done = true; });
    tryVerify(() => done);
    compare(failure, null);
  }
}

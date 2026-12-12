import QtQuick
import QtTest
import "../Preview.js" as Preview

TestCase {
  name: "PlaygroundFilePreview"

  function test_hostDispatchAndRevisionHold() {
    const request = {root: "/stage/1", revisionId: "1", requestId: "1:file"};
    let holds = 0, calls = [];
    function retain() {
      ++holds;
      return () => --holds;
    }
    const old = {requestRevision(request, release) { calls.push(request); release(); }};
    verify(!Preview.supportsFilePreview(old));
    verify(!Preview.mountRequest(old, true, "Gauge.qml", request, retain));
    compare(holds, 0);
    compare(calls, []);
    verify(Preview.mountRequest(old, false, "Panel.qml", request, retain));
    compare(calls, [request]);
    let releaseFile = null;
    const recent = {requestFileRevision(request, release) { calls.push(request); releaseFile = release; }};
    verify(Preview.supportsFilePreview(recent));
    verify(Preview.mountRequest(recent, true, "Gauge.qml", request, retain));
    compare(calls[1], Object.assign({relativeFile: "Gauge.qml"}, request));
    compare(holds, 1);
    releaseFile();
    compare(holds, 0);
  }

  function test_fileRefusalKeys() {
    compare(Preview.fileRefusalKey(null), "");
    compare(Preview.fileRefusalKey({admitted: true, reason: "window"}), "");
    for (const reason of ["window", "process", "shell-write", "unknown"])
      compare(Preview.fileRefusalKey({admitted: false, reason}), "editor.file-refusal-" + reason);
    compare(Preview.fileRefusalKey({admitted: false, reason: "not-a-real-code"}), "editor.file-refusal-unknown");

    const staged = {fileItem: true, generation: 7, draft: null, admissions: {desktopWidget: {admitted: false, reason: "window"}}};
    compare(Preview.feedback(staged, [{generation: 6, status: "loaded", errors: []}]), null);
    compare(Preview.feedback(staged, [{generation: 7, status: "static-refusal", errors: []}]).fileRefusal,
      "editor.file-refusal-window");
  }
}

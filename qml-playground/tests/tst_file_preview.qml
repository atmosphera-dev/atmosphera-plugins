import QtQuick
import QtTest
import "../Preview.js" as Preview

TestCase {
  name: "PlaygroundFilePreview"

  function test_neighbourMustBeReached() {
    const candidate = {fileItem: true, admissions: {desktopWidget: {admitted: true}},
      sources: {"Needle.qml": "Item {}", "lib/Scale.js": ""}};
    verify(Preview.reachedNeighbour(candidate, "Needle.qml"));
    verify(Preview.reachedNeighbour(candidate, "lib/Scale.js"));
    verify(!Preview.reachedNeighbour(candidate, "Unused.qml"));
    verify(!Preview.reachedNeighbour(candidate, "toString"));
    verify(!Preview.reachedNeighbour(null, "Needle.qml"));
  }

  function test_fileDiagnosticPrefersReachedNeighbour() {
    const entry = {relativeFile: "Gauge.qml", line: 12, message: "Type Needle unavailable"};
    const unrelated = {relativeFile: "Unused.qml", line: 3, message: "Unrelated error"};
    const cause = {relativeFile: "Needle.qml", line: 6, message: "Cannot assign to non-existent property"};
    const staged = {fileItem: true, admissions: {desktopWidget: {admitted: true}},
      sources: {"Gauge.qml": "", "Needle.qml": ""}};
    const reached = file => Preview.reachedNeighbour(staged, file);
    const errors = [entry, unrelated, cause];
    compare(Preview.diagnostic(errors, "Gauge.qml", reached), cause);
    compare(Preview.diagnostic(errors, "Needle.qml"), cause);
    compare(Preview.diagnostic(errors, "Gauge.qml"), entry);
    compare(Preview.diagnostic([entry, unrelated], "Gauge.qml", reached), entry);
  }

  function test_pluginApiMarksMatchDisplayedBytes() {
    const staged = {sources: {"Gauge.qml": "entry", "Needle.qml": "neighbour"}, pluginApiLines: {"Needle.qml": [6]}};
    compare(Preview.fileApiMarks(staged, {file: "Needle.qml", text: "neighbour"}), [6]);
    compare(Preview.fileApiMarks(staged, {file: "Needle.qml", text: "new bytes"}), []);
    compare(Preview.fileApiMarks(staged, {file: "Gauge.qml", text: "entry"}), []);
  }

  function test_fileNoticePrecedence() {
    compare(Preview.fileNoticeKind("operation", true, "unknown", true), "message");
    compare(Preview.fileNoticeKind("", true, "unknown", true), "neighbour");
    compare(Preview.fileNoticeKind("", false, "unknown", true), "refusal");
    compare(Preview.fileNoticeKind("", false, "", true), "plugin-api");
    compare(Preview.fileNoticeKind("", false, "", false), "");
  }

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

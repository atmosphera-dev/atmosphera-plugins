import QtTest
import "../editor/LibraryFeedback.js" as LibraryFeedback

TestCase {
  name: "LibraryFeedback"

  function test_onlyAuthoredActionFailureIsExposed() {
    const tr = key => "Translated " + key;
    compare(LibraryFeedback.actionFailure({error: "raw diagnostic"}, tr), "Translated library.failed");
    compare(LibraryFeedback.actionFailure({libraryMessage: "Gauge.qml now points into Weather"}, tr),
      "Gauge.qml now points into Weather");
  }

  function translate(key) {
    return "Translated " + key;
  }

  function test_fileResumeNoticeNamesInvokingFileAndReason() {
    const tr = (key, values) => key + ": " + values.file + ": " + values.reason;
    compare(LibraryFeedback.fileResumeNotice({ok: true}, "Gauge.qml", tr), "");
    compare(LibraryFeedback.fileResumeNotice({error: "changed again"}, "Gauge.qml", tr),
      "editor.file-resume-error: Gauge.qml: changed again");
  }

  function test_failureMessage() {
    compare(LibraryFeedback.failureMessage(translate), "Translated library.failed");
  }

  function test_forDisplay() {
    const raw = {kind: "error", title: "Plugin", description: "fatal: could not lock /checkout/refs/tag.lock"};
    const display = LibraryFeedback.forDisplay(raw, translate);
    compare(display.kind, "error");
    compare(display.title, "Plugin");
    compare(display.description, "Translated library.failed");
    verify(raw.description.includes("/checkout/"));
    compare(LibraryFeedback.forDisplay(raw, translate, "Updating plugin").title, "Updating plugin");
    const warning = {kind: "warning", description: "An update changed the same lines you did"};
    verify(LibraryFeedback.forDisplay(warning, translate, "Updating plugin") === warning);
  }
}

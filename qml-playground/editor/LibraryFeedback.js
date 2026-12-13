.pragma library

// Engine errors are diagnostics, not display strings. Preserve authored notices
// such as the conflict warning, and keep the same failure copy in every surface.
function failureMessage(tr) {
  return tr("library.failed");
}

function actionFailure(result, tr) {
  return result.libraryMessage || failureMessage(tr);
}

function fileResumeNotice(result, file, tr) {
  return result.ok ? "" : tr("editor.file-resume-error", {file,
    reason: result.libraryMessage || result.error || failureMessage(tr)});
}

function forDisplay(notice, tr, errorTitle = notice.title) {
  return notice.kind === "error" ? {kind: notice.kind, title: errorTitle, description: failureMessage(tr)} : notice;
}

// Requests from other programs to open a file in the editor. The host owns the
// window and the engine; this owns what is accepted, its order and its fate.
.import "FileItems.js" as FileItems

// Files are identified by path text, so a second spelling of one path would get
// its own draft and history.
function requestedFile(path) {
  const item = FileItems.fileItem(path);
  return item && path.slice(1).split("/").every(part => part && part !== "." && part !== "..") ? item : null;
}

function openNotice(item, result, tr) {
  if (!result.ok)
    return {kind: "error", title: tr("panel.title"),
      description: result.libraryMessage || tr("editor.file-open-failed", {file: item.name})};
  const offer = FileItems.pluginOfferText(result.value?.offer, item.name, tr);
  return offer ? {kind: "warning", title: tr("panel.title"), description: offer} : null;
}

// A result from before the last close or reset must not show its file.
function fileToShow(result, requestedIn, presentation) {
  return result.ok && requestedIn === presentation ? result.value?.item ?? null : null;
}

// host: available(), ready() and present() return booleans, openItem(item)
// returns a Promise of {ok, value}, settled(item, result) reports the outcome.
// The receipt from open() says whether a request was taken, not that it finished.
function create(host) {
  let waiting = [];
  let running = null;

  function open(path) {
    const item = requestedFile(path);
    if (!item)
      return "invalid";
    if (!host.available() || !host.present())
      return "unavailable";
    waiting.push(item);
    drain();
    return "accepted";
  }

  function drain() {
    if (running || !waiting.length)
      return;
    if (!host.available()) {
      const refused = waiting;
      waiting = [];
      for (const item of refused)
        host.settled(item, {ok: false});
      return;
    }
    if (host.ready())
      start(waiting.shift());
  }

  function start(item) {
    const request = running = {item};
    let opening;
    try {
      opening = Promise.resolve(host.openItem(item));
    } catch (error) {
      opening = Promise.reject(error);
    }
    opening.then(result => finish(request, result), error => finish(request, {ok: false, error: String(error)}));
  }

  function finish(request, result) {
    if (running !== request)
      return;
    running = null;
    try {
      host.settled(request.item, result);
    } finally {
      drain();
    }
  }

  // The user closed the editor or reset the workspace: forget what is queued and ignore what is running.
  function clear() {
    waiting = [];
    running = null;
  }

  return {open, drain, clear};
}

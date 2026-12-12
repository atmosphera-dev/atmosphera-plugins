.pragma library

function open(fs, dataDir, item) {
  const folder = dataDir + "/files/" + item.key;
  const journalPath = folder + "/draft";

  function recover() {
    return fs(["read-sidecar", journalPath]).then(result => JSON.parse(result.text));
  }

  function original() {
    return fs(["read", item.folder, item.name]).then(result => JSON.parse(result.text));
  }

  function text(draft) {
    const saved = draft?.changes[item.name];
    return typeof saved === "string" ? Promise.resolve(saved) : original();
  }

  function write(content) {
    return Promise.all([recover(), original()]).then(([previous, base]) => {
      if (base === content) {
        return previous ? fs(["clear-sidecar", journalPath]).then(() => null) : null;
      }
      const draft = {id: item.key, generation: (previous?.generation || 0) + 1, changes: {[item.name]: content}};
      return fs(["write-sidecar", journalPath], JSON.stringify(draft)).then(() => draft);
    });
  }

  function stage(draft) {
    const revisions = folder + "/rev";
    return text(draft).then(content => fs(["mkdir", revisions]).then(() => fs(["sequence", folder + "/sequence"]))
      .then(result => {
        const path = revisions + "/" + result.text.trim();
        return fs(["mkdir", path]).then(() => fs(["write", path, item.name], JSON.stringify(content)))
          .then(() => path, error => fs(["remove-preview", path]).then(() => { throw error; }));
      }));
  }

  return {recover, text, write, stage};
}

.pragma library

function open(fs, dataDir, item, placement) {
  const folder = dataDir + "/files/" + item.key;
  const journalPath = folder + "/draft";

  function recover() {
    return fs(["read-sidecar", journalPath]).then(result => JSON.parse(result.text));
  }

  function original() {
    return placement().then(realPath => fs(["read-user-file", realPath])).then(result => JSON.parse(result.text));
  }

  function clear() {
    return fs(["clear-sidecar", journalPath]);
  }

  function text(draft) {
    const saved = draft?.changes[item.name];
    return typeof saved === "string" ? Promise.resolve(saved) : original();
  }

  function write(content) {
    return Promise.all([recover(), original()]).then(([previous, base]) => {
      if (base === content) {
        return previous ? clear().then(() => null) : null;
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

  function apply(repo, publish) {
    return recover().then(draft => {
      if (!draft || typeof draft.changes[item.name] !== "string")
        throw new Error("No file draft to apply");
      const content = draft.changes[item.name];
      return repo.create(original).then(() => repo.save(content, () => publish(content))).then(clear);
    });
  }

  return {recover, original, text, write, stage, clear, apply};
}

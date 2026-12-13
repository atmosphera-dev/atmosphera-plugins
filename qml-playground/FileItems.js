function fileKey(absPath) {
  return "file:" + Qt.md5(absPath);
}

function fileItem(absPath) {
  if (typeof absPath !== "string" || !absPath.startsWith("/") || !absPath.endsWith(".qml"))
    return null;
  const slash = absPath.lastIndexOf("/");
  return {key: fileKey(absPath), kind: "file", name: absPath.slice(slash + 1),
    folder: absPath.slice(0, slash) || "/", path: absPath};
}

function neighbourPath(owner, file) {
  if (owner?.kind !== "file" || typeof file !== "string" || file === owner.name
      || !/\.(qml|js|mjs)$/.test(file) || file.split("/").some(part => !part || part === "." || part === ".."))
    return null;
  return (owner.folder === "/" ? "" : owner.folder) + "/" + file;
}

function setHistory(keys, key, present) {
  if (keys.has(key) === present)
    return keys;
  const next = new Set(keys);
  if (present)
    next.add(key);
  else
    next.delete(key);
  return next;
}

function filesWithHistory(items, keys) {
  return items.filter(item => keys.has(item.key));
}

function loadHistoryKeys(items, headFor) {
  return Promise.all(items.map(item => headFor(item.key).then(head => head ? item.key : null)))
    .then(keys => new Set(keys.filter(Boolean)));
}

function pillLabel(item, items) {
  if (item.kind !== "file" || !items.some(other => other.kind === "file"
      && other.key !== item.key && other.name === item.name))
    return item.name;
  const folder = item.folder.slice(item.folder.lastIndexOf("/") + 1) || "/";
  return item.name + " - " + folder;
}

function installedOwner(path, installed) {
  return installed.reduce((match, plugin) => plugin.directory
    && path.startsWith(plugin.directory + "/")
    && (!match || plugin.directory.length > match.directory.length) ? plugin : match, null);
}

function resolvedPlacement(fs, path, installed) {
  return fs(["real-path", path]).then(result => {
    const realPath = JSON.parse(result.text);
    const owner = installedOwner(realPath, installed);
    return owner ? {kind: "plugin", key: owner.pluginId} : {kind: "file", realPath};
  });
}

function installedOffer(path, installed, addable) {
  const owner = installedOwner(path, installed);
  if (!owner)
    return null;
  return pluginOffer(owner, addable);
}

function pluginOffer(owner, addable) {
  const plugin = addable.find(row => row.pluginId === owner.pluginId);
  return {name: owner.name, plugin: plugin ?? null};
}

function pluginOfferText(offer, file, tr) {
  return offer ? tr(offer.plugin ? "editor.file-part-of-plugin" : "editor.file-part-of-unaddable-plugin",
    {file, plugin: offer.name}) : "";
}

function openNeighbourToEdit(owner, tab, add, tr) {
  if (tab?.kind !== "neighbour" || tab.failed || tab.text === undefined)
    return Promise.resolve("");
  const item = fileItem(neighbourPath(owner, tab.file));
  return item ? add(item).then(result => pluginOfferText(result.value?.offer, item.name, tr)) : Promise.resolve("");
}

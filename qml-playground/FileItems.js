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

function pillLabel(item, items) {
  if (item.kind !== "file" || !items.some(other => other.kind === "file"
      && other.key !== item.key && other.name === item.name))
    return item.name;
  const folder = item.folder.slice(item.folder.lastIndexOf("/") + 1) || "/";
  return item.name + " - " + folder;
}

function installedOffer(path, installed, addable) {
  const owner = installed.reduce((match, plugin) => plugin.directory
    && path.startsWith(plugin.directory + "/")
    && (!match || plugin.directory.length > match.directory.length) ? plugin : match, null);
  if (!owner)
    return null;
  const plugin = addable.find(row => row.pluginId === owner.pluginId);
  return {name: owner.name, plugin: plugin ?? null};
}

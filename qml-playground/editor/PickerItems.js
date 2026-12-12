.import "../FileItems.js" as FileItems

function search(choices, query) {
  const term = query.trim().toLocaleLowerCase();
  return choices.filter(row => [row.name, row.path ?? row.previewDirectory ?? ""]
    .some(value => value.toLocaleLowerCase().includes(term)));
}

function dialogFile(url) {
  const text = url.toString();
  if (!text.startsWith("file:///"))
    return null;
  try {
    return FileItems.fileItem(decodeURIComponent(text.slice("file://".length)));
  } catch (error) {
    return null;
  }
}

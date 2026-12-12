.pragma library

const baseUrl = "https://raw.githubusercontent.com/atmosphera-dev/atmosphera-wallpapers/main/";
const imageExtension = /^(avif|bmp|gif|heic|heif|jpe?g|jxl|png|tiff?|webp)$/i;
const sha256 = /^[a-f0-9]{64}$/i;

function isNonEmptyText(value) {
  return typeof value === "string" && value.trim() !== "";
}

function validatedPicture(row) {
  if (!row || typeof row.id !== "string" || !/^[a-z0-9][a-z0-9_-]*$/i.test(row.id)
      || !isNonEmptyText(row.title) || !isNonEmptyText(row.author) || !isNonEmptyText(row.license)
      || typeof row.sourceUrl !== "string" || !/^https?:\/\/[^\s/]+[^\s]*$/i.test(row.sourceUrl)
      || !Number.isSafeInteger(row.width) || row.width <= 0 || !Number.isSafeInteger(row.height) || row.height <= 0
      || typeof row.sha256 !== "string" || !sha256.test(row.sha256))
    return null;

  const pathPrefix = "pictures/" + row.id + ".";
  if (typeof row.file !== "string" || !row.file.startsWith(pathPrefix)
      || row.thumbnail !== "thumbnails/" + row.id + ".jpg")
    return null;
  const ext = row.file.slice(pathPrefix.length);
  if (!imageExtension.test(ext))
    return null;

  return {
    id: row.id, title: row.title.trim(), author: row.author.trim(), license: row.license.trim(),
    sourceUrl: row.sourceUrl, file: row.file, thumbnail: row.thumbnail, width: row.width, height: row.height,
    sha256: row.sha256.toLowerCase(), fileName: "atmosphera-" + row.id + "." + ext
  };
}

function parseIndex(text) {
  let index;
  try {
    index = JSON.parse(text);
  } catch (error) {
    return null;
  }
  if (!index || index.version !== 1 || !Array.isArray(index.pictures))
    return null;

  const ids = new Set();
  const pictures = [];
  for (const row of index.pictures) {
    const picture = validatedPicture(row);
    const key = picture?.id.toLowerCase();
    if (!picture || ids.has(key))
      return null;
    ids.add(key);
    pictures.push(picture);
  }
  return pictures;
}

function indexResponse(status, text) {
  if (status === 404)
    return {state: "empty", pictures: []};
  if (status === 0)
    return {state: "network", pictures: []};
  if (status !== 200)
    return {state: "http", pictures: [], status: status};
  if (!text.trim())
    return {state: "empty", pictures: []};
  const pictures = parseIndex(text);
  return pictures ? {state: pictures.length ? "ready" : "empty", pictures: pictures} : {state: "invalid", pictures: []};
}

function filterPictures(pictures, filterText) {
  const query = filterText.trim().toLowerCase();
  return query ? pictures.filter(row => row.title.toLowerCase().includes(query) || row.author.toLowerCase().includes(query)) : pictures;
}

function downloadResult(receipt, picture) {
  if (receipt?.ok && absoluteSavedPath(receipt.path))
    return {path: receipt.path, notice: null};
  return {path: "", notice: receipt?.code === "checksum-mismatch"
    ? {state: "mismatch", title: picture.title}
    : {state: "downloadFailed", detail: receipt?.error || ""}};
}

function navigationIndex(key, current, count, pageSize) {
  if (!count)
    return -1;
  switch (key) {
  case Qt.Key_Home:
    return 0;
  case Qt.Key_End:
    return count - 1;
  case Qt.Key_PageUp:
    return Math.max(0, current - pageSize);
  case Qt.Key_PageDown:
    return Math.min(count - 1, current + pageSize);
  default:
    return -1;
  }
}

function absoluteSavedPath(path) {
  return typeof path === "string" && path.length > 1 && path.startsWith("/");
}

function savedPath(paths, picture) {
  const path = paths?.[picture.file];
  return absoluteSavedPath(path) ? path : "";
}

function withSavedPath(paths, picture, path) {
  if (!absoluteSavedPath(path))
    return paths;
  const updated = Object.assign({}, paths);
  updated[picture.file] = path;
  return updated;
}

function favoriteIntent(favorite, appearance, linked) {
  return !favorite || (linked && favorite.appearance !== appearance);
}

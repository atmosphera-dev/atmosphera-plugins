import QtQuick
import QtTest
import "../../atmosphera-wallpapers/Catalog.js" as Catalog

TestCase {
  name: "AtmospheraWallpapersCatalog"

  readonly property string digest: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

  function picture(id, edits = {}) {
    return Object.assign({
      id: id, title: "Quiet Coast", author: "Ada Lin", license: "CC BY 4.0",
      sourceUrl: "https://example.org/gallery", file: "pictures/" + id + ".png",
      thumbnail: "thumbnails/" + id + ".jpg", width: 1920, height: 1080,
      sha256: digest
    }, edits);
  }

  function index(pictures) {
    return JSON.stringify({version: 1, pictures: pictures});
  }

  function test_index() {
    compare(Catalog.indexResponse(404, "not found").state, "empty");
    compare(Catalog.indexResponse(200, " \n").state, "empty");
    compare(Catalog.indexResponse(200, index([])).state, "empty");
    compare(Catalog.indexResponse(0, "").state, "network");
    compare(Catalog.indexResponse(503, index([])).state, "http");
    compare(Catalog.indexResponse(200, "broken json").state, "invalid");
    compare(Catalog.indexResponse(200, '{"version":2,"pictures":[]}').state, "invalid");
    const result = Catalog.indexResponse(200, index([picture("coast-1", {sha256: digest.toUpperCase()})]));
    compare(result.state, "ready");
    compare(result.pictures[0].sha256, digest);
    compare(result.pictures[0].fileName, "atmosphera-coast-1.png");
    compare(result.pictures[0].license, "CC BY 4.0");
  }

  function test_invalidRows() {
    const rows = [null, picture("../x"), picture("a", {file: "pictures/b.png"}),
      picture("a", {file: "pictures/a.svg"}), picture("a", {thumbnail: "https://example.org/a.jpg"}),
      picture("a", {thumbnail: "thumbnails/a.jpg?remote"}), picture("a", {width: -1}),
      picture("a", {height: 1.5}), picture("a", {sha256: "abcd"}),
      picture("a", {title: "  "}), picture("a", {sourceUrl: "file:///home/image"})];
    for (const row of rows)
      compare(Catalog.indexResponse(200, index([row])).state, "invalid");
    compare(Catalog.indexResponse(200, index([picture("a"), picture("a")])).state, "invalid");
    compare(Catalog.indexResponse(200, index([picture("a"), picture("A")])).state, "invalid");
  }

  function test_filter() {
    const pictures = [picture("coast"), picture("hill", {title: "After Rain", author: "Sam Kim"})];
    compare(Catalog.filterPictures(pictures, " QUIET ").map(row => row.id), ["coast"]);
    compare(Catalog.filterPictures(pictures, "kim").map(row => row.id), ["hill"]);
    compare(Catalog.filterPictures(pictures, "  ").length, 2);
    compare(Catalog.filterPictures(pictures, "cc by").length, 0);
  }

  function test_downloadResult() {
    const demo = picture("a");
    compare(Catalog.downloadResult({ok: true, path: "/shell saved/a.png"}, demo), {path: "/shell saved/a.png", notice: null});
    compare(Catalog.downloadResult({ok: false, path: "/unexpected.png", code: "checksum-mismatch"}, demo),
            {path: "", notice: {state: "mismatch", title: demo.title}});
    compare(Catalog.downloadResult({ok: false, error: "unavailable"}, demo),
            {path: "", notice: {state: "downloadFailed", detail: "unavailable"}});
    compare(Catalog.downloadResult({ok: true, path: "relative.png"}, demo).path, "");
  }

  function test_navigation() {
    compare(Catalog.navigationIndex(Qt.Key_Home, 3, 8, 6), 0);
    compare(Catalog.navigationIndex(Qt.Key_End, 0, 8, 6), 7);
    compare(Catalog.navigationIndex(Qt.Key_PageDown, 3, 8, 6), 7);
    compare(Catalog.navigationIndex(Qt.Key_PageUp, 7, 8, 6), 1);
    compare(Catalog.navigationIndex(Qt.Key_Escape, 3, 8, 6), -1);
    compare(Catalog.navigationIndex(Qt.Key_Home, -1, 0, 6), -1);
  }

  function test_favorite() {
    const a = picture("a");
    const b = picture("b");
    const original = Catalog.withSavedPath({}, a, "/shell actual/a.png");
    const saved = Catalog.withSavedPath(original, b, "/different/b.png");
    compare(Catalog.savedPath(saved, a), "/shell actual/a.png");
    compare(Catalog.savedPath(saved, b), "/different/b.png");
    compare(Catalog.savedPath(original, b), "");
    compare(Catalog.withSavedPath(saved, a, "relative.png"), saved);
    compare(Catalog.savedPath({[a.file]: "relative.png"}, a), "");
    compare(Catalog.favoriteIntent(null, "dark", true), true);
    compare(Catalog.favoriteIntent({appearance: "light"}, "dark", true), true);
    compare(Catalog.favoriteIntent({appearance: "dark"}, "dark", true), false);
    compare(Catalog.favoriteIntent({appearance: "light"}, "dark", false), false);
  }
}

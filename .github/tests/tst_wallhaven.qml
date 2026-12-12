import QtQuick
import QtTest
import "../../wallhaven/Query.js" as Query

TestCase {
  name: "Wallhaven"

  function test_blankQueryUsesWallhavenDefaultSort() {
    compare(Query.searchUrl("  ", {sorting: "relevance"}, 1, ""),
            "https://wallhaven.cc/api/v1/search?categories=111&purity=100&order=desc&page=1");
    verify(Query.searchUrl("", {sorting: "date_added"}, 1, "").includes("sorting=date_added"));
    verify(Query.searchUrl(" mountains & snow ", {sorting: "relevance"}, 1, "").includes("q=mountains%20%26%20snow&categories=111&purity=100&sorting=relevance"));
  }

  function test_filterParametersAndSeed() {
    const filters = {categories: "101", purity: "000", sorting: "random", order: "asc",
                     ratios: "16x9,16x10", resolutionWidth: "1920", resolutionHeight: "1080",
                     resolutionMode: "exact", apiKey: "fixture+x"};
    const url = Query.searchUrl("", filters, 2, "random-seed");
    compare(url, "https://wallhaven.cc/api/v1/search?categories=101&purity=100&sorting=random&order=asc&seed=random-seed&resolutions=1920x1080&ratios=16x9%2C16x10&apikey=fixture%2Bx&page=2");
    filters.sorting = "toplist";
    filters.resolutionMode = "atleast";
    const changed = Query.searchUrl("", filters, 1, "old-seed");
    verify(changed.includes("topRange=1M&atleast=1920x1080"));
    verify(!changed.includes("seed="));
  }

  function test_pagedResponseAndFilename() {
    const row = {id: "abcdef", thumbs: {large: "https://th.wallhaven.cc/lg/ab/abcdef.jpg"},
                 path: "https://w.wallhaven.cc/full/ab/wallhaven-abcdef.png"};
    const parsed = Query.parseResponse(200, JSON.stringify({data: [row], meta: {current_page: 2, last_page: 4, seed: "stable"}}), 2);
    compare(parsed.page, 2);
    compare(parsed.lastPage, 4);
    compare(parsed.seed, "stable");
    compare(parsed.images[0].filename, "wallhaven-abcdef.png");
    compare(parsed.images[0].thumbnail, row.thumbs.large);
    compare(Query.downloadName("abcdef", "https://w.wallhaven.cc/full/ab/wallhaven-abcdef.JPG"), "wallhaven-abcdef.jpg");
    compare(Query.downloadName("../../", row.path), "");
    compare(Query.downloadName("abcdef", "https://example.invalid/foo.exe"), "");
    row.path = "https://example.invalid/wallhaven-abcdef.png";
    compare(Query.parseResponse(200, JSON.stringify({data: [row]}), 1).error, "invalid-response");
  }

  function test_errorResponseAndPageBounds() {
    compare(Query.parseResponse(200, "{\"data\":[]}", 1).images.length, 0);
    compare(Query.parseResponse(200, "{", 1).error, "invalid-response");
    compare(Query.parseResponse(200, "{}", 1).error, "invalid-response");
    compare(Query.parseResponse(0, "", 1).error, "network-error");
    compare(Query.parseResponse(401, "", 1).error, "invalid-key");
    compare(Query.parseResponse(429, "", 1).error, "rate-limit");
    compare(Query.parseResponse(503, "", 1).status, 503);
    compare(Query.pageNumber("2", 5), 2);
    compare(Query.pageNumber("0", 5), 0);
    compare(Query.pageNumber("6", 5), 0);
    compare(Query.pageNumber("1x", 5), 0);
  }

  function test_gridNavigationBounds() {
    compare(Query.navigationIndex("down", -1, 24, 4, 12), 0);
    compare(Query.navigationIndex("down", 3, 24, 4, 12), 7);
    compare(Query.navigationIndex("page-down", 16, 24, 4, 12), 23);
    compare(Query.navigationIndex("left", 0, 24, 4, 12), 0);
    compare(Query.navigationIndex("end", 0, 24, 4, 12), 23);
    compare(Query.navigationIndex("home", 23, 24, 4, 12), 0);
    compare(Query.navigationIndex("down", -1, 0, 4, 12), -1);
  }

  function test_editBitPreservesOtherFilters() {
    compare(Query.changeBit("100", 1, true), "110");
    compare(Query.changeBit("111", 1, false), "101");
  }

  function test_purityWithUnavailableKey() {
    const query = purity => Query.searchUrl("nature", {purity}, 1, "");
    verify(query("001").includes("purity=100"));
    verify(query("011").includes("purity=010"));
    verify(query("111").includes("purity=110"));
    verify(Query.searchUrl("nature", {purity: "001", apiKey: "fixture-key"}, 1, "").includes("purity=001"));
  }

  function test_loadingAndFailedSearchExposeNoImages() {
    const images = [{id: "abcdef"}];
    compare(Query.visibleImages({images}, false), images);
    compare(Query.visibleImages({images}, true), []);
    compare(Query.visibleImages({images, error: "api-error"}, false), []);
  }
}

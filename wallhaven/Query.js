.pragma library

const endpoint = "https://wallhaven.cc/api/v1/search";

function effectivePurity(value, hasKey) {
    const purity = /^[01]{3}$/.test(value) ? value : "100";
    const allowed = hasKey ? purity : purity.slice(0, 2) + "0";
    return allowed === "000" ? "100" : allowed;
}

function searchUrl(filterText, filters, page, seed) {
    const query = filterText.trim();
    const sorting = filters.sorting || "relevance";
    const params = [];
    function append(key, value) {
        params.push(key + "=" + encodeURIComponent(value));
    }
    if (query)
        append("q", query);
    append("categories", filters.categories || "111");
    append("purity", effectivePurity(filters.purity, !!filters.apiKey));
    // Wallhaven returns an empty result set for relevance with no search term.
    if (query || sorting !== "relevance")
        append("sorting", sorting);
    append("order", filters.order || "desc");
    if (sorting === "toplist")
        append("topRange", "1M");
    if (sorting === "random" && seed)
        append("seed", seed);
    if (/^[1-9][0-9]*$/.test(filters.resolutionWidth) && /^[1-9][0-9]*$/.test(filters.resolutionHeight))
        append(filters.resolutionMode === "exact" ? "resolutions" : "atleast",
            filters.resolutionWidth + "x" + filters.resolutionHeight);
    if (filters.ratios)
        append("ratios", filters.ratios);
    if (filters.apiKey)
        append("apikey", filters.apiKey);
    append("page", page);
    return endpoint + "?" + params.join("&");
}

function pageNumber(input, lastPage) {
    const text = String(input).trim();
    if (!/^\d+$/.test(text))
        return 0;
    const number = Number(text);
    return Number.isSafeInteger(number) && number >= 1 && number <= lastPage ? number : 0;
}

function visibleImages(result, loading) {
    return loading || result.error ? [] : result.images ?? [];
}

function changeBit(value, index, checked) {
    return value.slice(0, index) + (checked ? "1" : "0") + value.slice(index + 1);
}

function navigationIndex(command, current, count, columns, pageSize) {
    if (!count)
        return -1;
    if (command === "home")
        return 0;
    if (command === "end")
        return count - 1;
    if (current < 0)
        return 0;
    const offset = {up: -columns, down: columns, left: -1, right: 1,
        "page-up": -pageSize, "page-down": pageSize};
    return Math.max(0, Math.min(count - 1, current + (offset[command] || 0)));
}

function imageRecord(row) {
    const id = row?.id;
    if (typeof id !== "string" || !/^[a-z0-9]{6}$/.test(id))
        return null;
    const prefix = id.slice(0, 2);
    const directory = "https://w.wallhaven.cc/full/" + prefix + "/";
    const basename = "wallhaven-" + id;
    const path = row.path || directory + basename + ".jpg";
    const thumbnail = row.thumbs?.large || "https://th.wallhaven.cc/lg/" + prefix + "/" + id + ".jpg";
    const filename = downloadName(id, path);
    if (!filename || path !== directory + filename || typeof thumbnail !== "string"
            || !/^https:\/\/th\.wallhaven\.cc\//.test(thumbnail))
        return null;
    return {id, path, thumbnail, filename};
}

function downloadName(id, url) {
    if (typeof id !== "string" || !/^[a-z0-9]{6}$/.test(id) || typeof url !== "string")
        return "";
    const extension = /\.(jpg|jpeg|png|webp)$/i.exec(url);
    return extension ? "wallhaven-" + id + "." + extension[1].toLowerCase() : "";
}

function parseResponse(status, body, requestedPage) {
    if (status !== 200) {
        const error = status === 0 ? "network-error" : status === 429 ? "rate-limit"
            : status === 401 ? "invalid-key" : "api-error";
        return {error, status};
    }
    try {
        const parsed = JSON.parse(body);
        const lastPage = parsed.meta?.last_page ?? 1;
        const page = parsed.meta?.current_page ?? requestedPage;
        if (Array.isArray(parsed.data) && Number.isSafeInteger(lastPage) && lastPage > 0 && pageNumber(page, lastPage)) {
            const images = parsed.data.map(imageRecord);
            if (images.every(image => image !== null))
                return {images, page, lastPage, seed: typeof parsed.meta?.seed === "string" ? parsed.meta.seed : ""};
        }
    } catch (error) {
        // Never echo the response or the request URL, which may carry a key.
    }
    return {error: "invalid-response"};
}

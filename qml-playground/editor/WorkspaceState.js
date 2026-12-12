// The manifest part order is shared with preview requests, not inferred from
// which plugin's asynchronous draft read happened to finish first.
.import "../Preview.js" as Preview

function dotPoints(width, height, spacing) {
  const points = [];
  if (!(spacing > 0))
    return points;
  for (let y = spacing / 2; y < height; y += spacing)
    for (let x = spacing / 2; x < width; x += spacing)
      points.push(Qt.point(x, y));
  return points;
}

function seatOrder(selection, islands) {
  const ordered = [];
  for (const key of selection) {
    const parts = islands.get(key);
    if (parts)
      ordered.push(...Array.from(parts.values()).sort((a, b) =>
        Preview.roles.indexOf(a.role) - Preview.roles.indexOf(b.role)
        || Preview.edges.indexOf(a.edge) - Preview.edges.indexOf(b.edge)));
  }
  return ordered;
}

// Position fractions use the whole canvas, so a preview's own size changes
// don't move its anchor. IslandFrame clamps the result to its actual bounds.
function validPosition(entry) {
  return !!entry && Number.isFinite(entry.x) && Number.isFinite(entry.y)
    && entry.x >= 0 && entry.x <= 1 && entry.y >= 0 && entry.y <= 1;
}

function positionsToState(map, workArea) {
  const saved = {};
  if (workArea.width <= 0 || workArea.height <= 0)
    return saved;
  for (const [id, point] of Object.entries(map)) {
    const entry = {x: point.x / workArea.width, y: point.y / workArea.height};
    if (validPosition(entry))
      saved[id] = entry;
  }
  return saved;
}

function positionFromState(entry, workArea) {
  return validPosition(entry) ? Qt.point(entry.x * workArea.width, entry.y * workArea.height) : null;
}

function prunePositions(map, keys) {
  const wanted = new Set(keys);
  const kept = {};
  for (const [id, entry] of Object.entries(map || {})) {
    const [key, role, edge] = id.split("/");
    if (wanted.has(key) && !edge && id === key + "/" + role
        && ["panel", "desktopWidget", "controlCenterWidget"].includes(role) && validPosition(entry))
      kept[id] = {x: entry.x, y: entry.y};
  }
  return kept;
}

function validEditorShare(share) {
  return Number.isFinite(share) && share > 0 && share < 1;
}

function editorWidth(rowWidth, share, scale) {
  const maximum = Math.max(0, rowWidth - 320 * scale);
  const preferred = Number.isFinite(share)
    ? share * rowWidth : Math.min(820 * scale, rowWidth * 820 / 1920);
  return Math.min(maximum, Math.max(360 * scale, preferred));
}

function reconcile(state, installedKeys) {
  const installed = new Set(installedKeys);
  const keys = Array.from(new Set(Array.isArray(state?.keys) ? state.keys : [])).filter(key => installed.has(key));
  const next = {keys, positions: prunePositions(state?.positions, keys)};
  if (validEditorShare(state?.editorShare))
    next.editorShare = state.editorShare;
  return next;
}

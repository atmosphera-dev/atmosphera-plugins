// Visible row geometry owns both painting and drop acceptance. Points and
// rectangles at this boundary are in the canvas root's coordinates.
function contains(rect, point) {
  return point.x >= rect.x && point.y >= rect.y
      && point.x < rect.x + rect.width && point.y < rect.y + rect.height;
}

function targetAt(point, viewport, phantom, origin, rows, mapWidth, rowDrag) {
  if (contains(phantom, point))
    return {kind: "insert"};
  if (!contains(viewport, point))
    return null;
  var local = {x: point.x - origin.x, y: point.y - origin.y};
  if (local.x < 0)
    return null;
  for (var i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (local.y < row.y || local.y >= row.y + row.height)
      continue;
    const columns = placementColumns(row, rowDrag);
    if (columns)
      return rowPlacement(local, row, rowDrag, columns, mapWidth);
    if (local.x < mapWidth)
      return row.trailing ? {kind: "trailing"} : {kind: "row", id: row.id};
    break;
  }
  return null;
}

function midpoint(a, b) {
  return (a + b) / 2;
}

function placementColumns(row, drag) {
  if (row.trailing || !drag)
    return null;
  return drag.workspaceId === row.id ? drag.columns : drag.columnsByWorkspace?.get(row.id) ?? null;
}

function rowPlacement(point, row, drag, columns, mapWidth) {
  const isOrigin = drag.workspaceId === row.id;
  const sourceColumn = columns.findIndex(column => column.some(tile => tile.id === drag.windowId));
  const source = columns[sourceColumn]?.find(tile => tile.id === drag.windowId);
  if (point.x < drag.leftEdge || (isOrigin && !source) || (source && contains(source.rect, point)))
    return null;

  let left = drag.leftEdge;
  for (let i = 0; i <= columns.length; i++) {
    const column = columns[i];
    const right = column ? column[0].rect.x : left + drag.gutter;
    // Extend the destination's last hit region, not the seam drawn in its gap.
    const gapEnd = !column && !isOrigin ? Math.max(right, mapWidth) : right;
    if (point.x < gapEnd) {
      // Either gap beside a singleton would put it back in the same place.
      if (columns[sourceColumn]?.length === 1 && (i === sourceColumn || i === sourceColumn + 1))
        return null;
      const anchorId = i > 0 ? columns[i - 1].find(tile => tile.id !== drag.windowId).id : null;
      return {kind: "gap", workspaceId: row.id, anchorId, seam: Qt.rect(midpoint(left, right), row.y, 0, row.height)};
    }

    if (!column)
      break;
    const box = column[0].rect;
    left = box.x + box.width;
    if (point.x >= left)
      continue;
    const tiles = column.filter(tile => tile.id !== drag.windowId);
    if (tiles.length === 0)
      return null;
    // Select by midpoints, then draw at the actual boundary of the slot.
    let slot = 0;
    while (slot < tiles.length && point.y >= tiles[slot].rect.y + tiles[slot].rect.height / 2)
      slot++;
    if (i === sourceColumn && slot === column.findIndex(tile => tile.id === drag.windowId))
      return null;
    const before = tiles[slot - 1]?.rect;
    const after = tiles[slot]?.rect;
    const seam = before && after ? midpoint(before.y + before.height, after.y) : (after ? after.y : before.y + before.height);
    return {kind: "stack", workspaceId: row.id, anchorId: tiles[0].id, index: slot + 1, seam: Qt.rect(box.x, seam, box.width, 0)};
  }
  return null;
}

// Compute raw extents and paint/drop rectangles together. Scalable spacing
// never consumes the entire budget on a dense desk; text stays screen-sized.
function fitLayout(workspaces, windows, rowUnit, budget, maxRowHeight, chrome, dragging, dragWorkspaceId, dragAllRows) {
  const byWorkspace = new Map(workspaces.map(ws => [ws.id, new Map()]));
  for (const window of windows) {
    const columns = byWorkspace.get(window.workspaceId);
    const position = window.layout?.posInScrollingLayout;
    if (!columns || !position?.length)
      continue;
    const [column, row = 0] = position;
    if (!columns.has(column))
      columns.set(column, []);
    columns.get(column).push({id: window.id, row, width: window.layout.tileSize?.[0] || rowUnit,
      height: window.layout.tileSize?.[1] || rowUnit});
  }
  const rawRows = workspaces.map(ws => Array.from(byWorkspace.get(ws.id).entries())
      .sort((a, b) => a[0] - b[0]).map(([, tiles]) => ({width: Math.max(...tiles.map(tile => tile.width)),
        tiles: tiles.sort((a, b) => a.row - b.row)})));

  const columnGap = rowUnit / 24;
  const rowGap = rowUnit / 24;
  const last = workspaces.length - 1;
  const hasTrailingRow = last >= 0 && !workspaces[last].isOccupied && rawRows[last].length === 0;
  const rowCount = workspaces.length - Number(hasTrailingRow);
  const rawW = rawRows.reduce((widest, columns, index) => {
    const tiles = columns.reduce((sum, column) => sum + column.width, 0);
    const gaps = Math.max(0, columns.length - 1) + dragGapCount(columns, workspaces[index].id, dragging, dragWorkspaceId, dragAllRows);
    return Math.max(widest, tiles + gaps * columnGap);
  }, 0);
  const rawH = rowCount * (rowUnit + rowGap) + (dragging ? rowUnit : 0);
  const inset = Math.min(budget.width / 2, chrome.leftInset);
  const infoHeight = Math.min(budget.height, chrome.infoHeight);
  const fittedScale = Math.max(0, Math.min(maxRowHeight / rowUnit,
    rawW ? (budget.width - inset) / rawW : Infinity,
    rawH ? (budget.height - infoHeight) / rawH : Infinity));
  const pitch = (rowUnit + rowGap) * fittedScale;
  const rowHeight = rowUnit * fittedScale;
  const phantomHeight = dragging ? rowHeight : 0;
  const tiles = new Map();
  const rows = workspaces.map((ws, index) => {
    const y = index * pitch;
    const trailing = hasTrailingRow && index === last;
    let x = inset;
    for (const column of rawRows[index]) {
      const width = column.width * fittedScale;
      const totalHeight = column.tiles.reduce((sum, tile) => sum + tile.height, 0);
      const gap = Math.min(rowUnit / 36, rowUnit / (2 * column.tiles.length)) * fittedScale;
      const available = rowHeight - (column.tiles.length - 1) * gap;
      let tileY = y;
      for (const tile of column.tiles) {
        const height = available * tile.height / totalHeight;
        tiles.set(tile.id, Qt.rect(x, tileY, width, height));
        tileY += height + gap;
      }
      x += width + columnGap * fittedScale;
    }
    return {id: ws.id, y, height: trailing ? infoHeight : rowHeight, trailing};
  });
  return {scale: fittedScale, rows, tiles, phantomHeight, infoHeight, infoY: rowCount * pitch,
    dragGutter: 2 * columnGap * fittedScale,
    width: Math.max(Math.min(budget.width, chrome.infoWidth ?? 0), rawW ? inset + rawW * fittedScale : Math.min(budget.width, chrome.emptyWidth)),
    height: rowCount * pitch + infoHeight};
}

function dragGapCount(columns, workspaceId, dragging, sourceWorkspaceId, allRows) {
  return dragging && (workspaceId === sourceWorkspaceId || (allRows && columns.length > 0)) ? 2 : 0;
}

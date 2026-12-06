pragma ComponentBehavior: Bound

import QtQuick
import "MapGeometry.js" as MapGeometry
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Widgets

// Spatial niri overview. MapGeometry owns the fitted rows and tiles used
// for both painting and drop hit testing.
Item {
  id: root

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  property var screen: null
  // When true, app icons are not drawn on tiles (user setting)
  property bool hideIcons: false
  // Terminal identity from Panel's bridge process: winId -> {cwd, fg, ...}.
  // When terminalIcons is on and the fg app resolves to a themed icon, the
  // tile shows the fg app's icon instead of the terminal's.
  property var terminalInfo: ({})
  property bool terminalIcons: true
  // Browser identity: winId -> {url, host, icon}. When browserIcons is on
  // and the bridge resolved a favicon, the tile shows the site favicon
  // instead of the browser's app icon.
  property var browserInfo: ({})
  property bool browserIcons: true
  // Audio attribution: winId -> {node, muted} for sounding windows.
  // Top-left speaker badge + top-right mute/unmute button when present.
  property var audioInfo: ({})
  required property MapFacade mapFacade
  property bool audioIndicators: true
  // Show the hovered or focused window's identity in the reserved strip.
  property bool hoverInfo: true
  required property size budget
  property string sizeKey: "regular"
  property real _faviconCap: sizeKey === "large" ? 32 : 16
  property real _hoverPointSize: sizeKey === "compact" ? 8 : (sizeKey === "large" ? 11 : 9)
  readonly property int _hoverMaxLines: 2
  readonly property real _maxRowHeight: (sizeKey === "compact" ? 64 : sizeKey === "large" ? 120 : 80) * root.theme.uiScaleRatio
  // Measure the actual NText font, including font/UI scale and line spacing.
  // This reservation never depends on the hovered text or its visibility.
  readonly property real _infoStripH: Math.ceil(infoMeasure.implicitHeight)

  NText {
    id: infoMeasure
    visible: false
    pointSize: root._hoverPointSize
    text: Array(root._hoverMaxLines).fill("Ag").join("\n")
  }

  Behavior on _faviconCap {
    NumberAnimation {
      duration: root.theme.animationNormal
    }
  }
  Behavior on _hoverPointSize {
    NumberAnimation {
      duration: root.theme.animationNormal
    }
  }

  // Raster budgets follow the source, never the animated tile geometry.
  function _textureSize(pixels) {
    var px = Math.ceil(pixels * Screen.devicePixelRatio);
    return Qt.size(px, px);
  }

  // Emitted when a tile's mute button is clicked (NOT navigation — the
  // panel stays open regardless of hide-on-click)
  signal muteToggleRequested(string winId)
  // Emitted when a tile's play/pause button is clicked
  signal playToggleRequested(string winId)

  // ── Drag-to-move (DragHandler architecture) ──
  // The DragHandler owns the gesture after the 300ms hold, at position
  // 0 (ghost at the press point) — and the handler continues it on move.
  property var _pressWinId: null  // pressed candidate (also gates the model freeze)
  property real _pressTime: 0  // press timestamp for the pan-vs-drag decision
  property point _pressStart: Qt.point(0, 0)  // press point in scene coordinates
  property var _dragWinId: null
  property bool _dragging: false

  // The hold timer STARTS the drag (position 0): ghost appears, source
  // becomes an empty slot, others dim — before any movement
  Timer {
    id: pressHoldTimer
    interval: 300
    repeat: false
    onTriggered: {
      if (root._pressWinId !== null) {
        root._dragWinId = root._pressWinId;
        root._dragging = true;
      }
    }
  }
  // Phantom strip height — a FULL workspace-row-height box above the first
  // row (the insert-above drop target), per the design
  readonly property real _phantomH: _layout.phantomHeight
  property var _activeDragHandler: null
  property var _dragAtPress: null

  Connections {
    target: root.mapFacade
    function onMapStateChanged() {
      // An unready map retires the whole gesture, not just its positioned hit test.
      if (!root.mapFacade.mapState.ready)
        root._cancelDrag();
    }
  }

  function _cancelDrag() {
    _pressWinId = null;
    _activeDragHandler = null;
    _dragWinId = null;
    _dragging = false;
    _dragAtPress = null;
    pressHoldTimer.stop();
  }

  // The ghost and drop preview read one pointer, independent of content motion.
  readonly property point _dragScenePosition: _activeDragHandler ? _activeDragHandler.centroid.scenePosition : _pressStart
  property point _dragPointer: Qt.point(0, 0)
  function _refreshDragPointer() {
    _dragPointer = _dragging ? root.mapFromItem(null, _dragScenePosition) : Qt.point(0, 0);
  }
  on_DraggingChanged: _refreshDragPointer()
  on_DragScenePositionChanged: {
    if (_dragging)
      _refreshDragPointer();
  }
  readonly property rect _viewport: Qt.rect(mapContent.x, mapContent.y, mapContent.width, mapContent.height)
  readonly property rect _insertStrip: Qt.rect(phantomRow.x, phantomRow.y, phantomRow.width, phantomRow.height)

  readonly property point _mapOriginInRoot: Qt.point(mapContent.x, mapContent.y)
  function _capturePress(id, point) {
    _pressTime = Date.now();
    _windowsCache = _windowsLive;
    _dragAtPress = mapFacade.dragSnapshot(id);
    _pressWinId = id;
    _pressStart = point;
  }

  function _dragGeometry(frozen) {
    if (!frozen)
      return null;
    const columnsByWorkspace = new Map();
    for (const [id, row] of frozen.rows) {
      columnsByWorkspace.set(id, row.columns.map(column => column.map(w => ({id: w.id, rect: root.windowGeometry(w)}))));
    }
    return {windowId: _dragWinId, workspaceId: frozen.workspaceId, leftEdge: _barWidth, gutter: _layout.dragGutter,
      columns: columnsByWorkspace.get(frozen.workspaceId), columnsByWorkspace};
  }
  readonly property var _positionedDrag: _dragging ? _dragGeometry(_dragAtPress) : null

  function _targetAt(point) {
    const target = MapGeometry.targetAt(point, _viewport, _insertStrip, _mapOriginInRoot, _layout.rows, renderedW, _positionedDrag);
    return mapFacade.validateTarget(target, _dragAtPress);
  }

  readonly property var _dragTarget: _dragging ? _targetAt(_dragPointer) : null
  readonly property var _dropMove: mapFacade.resolveDrop(_dragWinId, _dragTarget)

  Timer {
    interval: 16
    repeat: true
    running: root._dragging
    // The panel can translate as it grows for the phantom strip, without
    // changing the scene pointer. Refresh its mapping while the drag is active.
    onTriggered: root._refreshDragPointer()
  }

  // Emitted only when the user NAVIGATES via the map (tile focus click,
  // workspace-row click, context-menu Focus). Other interactions (context
  // menu open/close, drag, close-window) deliberately do NOT emit —
  // the hide-on-click setting keys off this signal.
  signal navigationRequested
  // Workspace under the mouse (null = none) drives the hover row band.
  // _hoverCount tracks how many hover areas currently hold the cursor
  // (tile areas and row areas overlap) so exits can't clear the band while
  // another area still holds it — enter/exit ordering between stacked
  // MouseAreas is not guaranteed.
  property var hoveredWs: null
  // Hovered tile's window id (null = none) drives the bottom-row info line.
  property var hoveredWinId: null
  property int _hoverCount: 0

  function hoverEnter(wsId) {
    _hoverCount++;
    hoveredWs = wsId;
  }

  function hoverExit() {
    _hoverCount--;
    if (_hoverCount <= 0) {
      _hoverCount = 0;
      hoveredWs = null;
    }
  }

  // Delegates may be destroyed while hovered (panel close) — reset
  onVisibleChanged: {
    if (!visible) {
      _hoverCount = 0;
      hoveredWs = null;
      hoveredWinId = null;
      _cancelDrag();
    }
  }

  // Memoized app-name lookup — findAppEntry fuzzy-searches all desktop
  // entries; never run it more than once per appId per session
  property var _appNameCache: ({})

  function _appName(appId) {
    if (!appId)
      return "";
    var cached = root._appNameCache[appId];
    if (cached !== undefined)
      return cached;
    var entry = ThemeIcons.findAppEntry(appId);
    var name = entry ? (entry.name || appId) : appId;
    root._appNameCache[appId] = name;
    return name;
  }

  // Proactively assembled identity lines for EVERY window — recomputed
  // when the window list or bridge data changes (not on hover)
  readonly property var windowInfo: {
    var info = {};
    const windows = mapFacade.mapState.windows;
    for (const w of windows) {
      var appName = root._appName(w.appId || "");
      const identity = [...new Set([w.title, appName].filter(Boolean))].map(text => ({text, elide: Text.ElideRight}));
      var term = terminalInfo ? terminalInfo[w.id] : null;
      var brw = browserInfo ? browserInfo[w.id] : null;
      var parts = [];
      if (term && (term.cwdDisp || term.cwd)) {
        parts.push({text: term.cwdDisp || term.cwd, elide: Text.ElideMiddle});
        if (term.fg)
          parts.push({text: term.fg, elide: Text.ElideRight});
      } else if (brw && brw.host) {
        parts.push({text: brw.host, elide: Text.ElideMiddle});
        if (w.title)
          parts.push({text: w.title, elide: Text.ElideRight});
      }
      info[w.id] = {identity, hover: parts.length ? parts : identity};
    }
    return info;
  }

  readonly property var _infoLines: windowInfo[hoveredWinId]?.hover ?? windowInfo[currentWindowId]?.identity ?? []

  // Authoritative "cursor is over the widget" signal — independent of the
  // stacked tile/row MouseAreas (which don't reliably emit every exit, so
  // the counter can stick). blocking: false, so child areas keep working.
  HoverHandler {
    id: mapHover
    onHoveredChanged: {
      if (!hovered) {
        root._hoverCount = 0;
        root.hoveredWs = null;
        root.hoveredWinId = null;
      }
    }
  }

  readonly property real _barWidth: Math.min(4, budget.width / 2)

  // The current window: niri's focused window id (null: none). Window
  // records carry no focus flag; every focus-derived style reads this id.
  readonly property var currentWindowId: mapFacade.mapState.focusedWindowId
  // Pure live view of laid-out windows (never frozen)
  readonly property var _windowsLive: {
    const rows = new Set(mapFacade.mapState.workspaces.map(ws => ws.id));
    return mapFacade.mapState.windows.filter(w => rows.has(w.workspaceId) && w.layout?.posInScrollingLayout?.length > 0);
  }
  // Frozen snapshot while a gesture holds the mouse grab (delegate survival)
  property var _windowsCache: []
  // The map's view: frozen during press/drag, live otherwise. No read+write
  // of the cache inside this binding — that was a binding loop.
  readonly property var _windows: (root._pressWinId !== null || root._dragging) ? _windowsCache : _windowsLive

  // ── Workspaces ──

  // All workspaces sorted by niri idx, including empty ones
  readonly property var _workspaceOrder: mapFacade.mapState.workspaces
  function workspaceOrder() {
    return _workspaceOrder;
  }

  // Row index of a workspace within workspaceOrder
  function workspaceSlotIndex(wsId) {
    var order = workspaceOrder();
    for (var i = 0; i < order.length; i++) {
      if (order[i].id === wsId)
        return i;
    }
    return -1;
  }

  // Active window of a workspace (niri's Workspace.active_window_id)
  function activeWindowId(wsId) {
    return _workspaceOrder.find(ws => ws.id === wsId)?.activeWindowId ?? null;
  }

  readonly property var _layout: MapGeometry.fitLayout(_workspaceOrder, _windows, screen?.height || 960, budget, _maxRowHeight,
    {leftInset: _barWidth + root.theme.marginM, infoHeight: _infoStripH, infoWidth: hoverInfo ? infoMeasure.implicitWidth * 5 : 0,
      emptyWidth: emptyLabel.implicitWidth + 2 * root.theme.marginL},
    _dragging, _dragAtPress?.workspaceId, _dragAtPress?.allRows)
  readonly property real renderedW: _layout.width
  readonly property real renderedH: _layout.height + _phantomH

  function windowGeometry(w) {
    return _layout.tiles.get(w.id) ?? Qt.rect(0, 0, 0, 0);
  }

  // Position (workspace + column) of the current window — defines the
  // "active column" whose windows get the secondary highlight.
  function focusedWindowPos() {
    var fid = root.currentWindowId;
    if (fid === null || fid === undefined)
      return null;
    for (var i = 0; i < _windows.length; i++) {
      if (_windows[i].id === fid) {
        return {
          ws: _windows[i].workspaceId,
          col: _windows[i].layout.posInScrollingLayout[0]
        };
      }
    }
    return null;
  }

  function workspaceRowY(slot) {
    return _layout.rows[slot]?.y ?? 0;
  }

  function workspaceRowHeight(slot) {
    return _layout.rows[slot]?.height ?? 0;
  }

  function openWindowMenu(tile, windowId) {
    if (!windowId)
      return;
    root.pluginApi?.showContextMenu(tile, () => [
      { id: "focus", label: "Focus", icon: Icon.apps },
      { id: "close", label: "Close", icon: Icon.close }
    ], action => {
      if (action === "focus") {
        if (root.mapFacade.focusWindow(windowId))
          root.navigationRequested();
      } else if (action === "close") {
        root.mapFacade.closeWindow(windowId);
      }
    }, { kind: "content" });
  }

  Item {
      id: mapContent
      width: root.renderedW
      height: root._layout.height
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.alignWhenCentered: false

      // Workspace row indicator bars: 4px strip at each row's left edge,
      // full slot height. Rows stride monH + _rowGap, so bars keep exactly
      // _rowGap px between them — uniform across all rows.
      // Focused = primary, rest = outline.
      Repeater {
        model: root.workspaceOrder()

        Item {
                                                                        required property int index
                                                                        required property var modelData
          // Row band — hover feedback only (no always-on highlight; the
          // current workspace is marked by the indicator bar alone)
          Rectangle {
            visible: modelData.id === root.hoveredWs
            x: 0
            y: root.workspaceRowY(index)
            width: root.renderedW
            height: root.workspaceRowHeight(index)
            color: root.theme.mPrimary
            opacity: 0.07
            z: -1
          }

          // Drop-target outline while a drag hovers this row
          Rectangle {
            visible: root._dropMove?.insertAtIndex === null && modelData.id === root._dropMove?.workspace.id
            x: 0
            y: root.workspaceRowY(index)
            width: root.renderedW
            height: root.workspaceRowHeight(index)
            color: root.theme.mPrimary
            opacity: 0.12
            border.color: root.theme.mPrimary
            border.width: 2
            z: 5
          }

          // Row indicator bar
          Rectangle {
            x: 0
            y: root.workspaceRowY(index)
            width: root._barWidth
            height: root.workspaceRowHeight(index)
            color: modelData.id === root.mapFacade.mapState.focusedWorkspaceId ? root.theme.mPrimary : root.theme.mOutline
            z: 10
          }

          // Row area not covered by tiles: hover drives the band, left
          // click switches to that workspace (including empty ones).
          MouseArea {
            x: 0
            y: root.workspaceRowY(index)
            width: root.renderedW
            height: root.workspaceRowHeight(index)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onEntered: root.hoverEnter(modelData.id)
            onExited: root.hoverExit()
            onClicked: {
              if (root.mapFacade.switchWorkspace(modelData.id))
                root.navigationRequested();
            }
          }
        }
      }

      Repeater {
        model: root._windows

        Item {
          required property var modelData
          id: winRect

          readonly property var _lay: modelData.layout
          readonly property bool _current: modelData.id === root.currentWindowId
          readonly property int _col: _lay.posInScrollingLayout[0]
          readonly property int _wsSlot: root.workspaceSlotIndex(modelData.workspaceId)
          visible: _wsSlot >= 0 || _dragged
          readonly property rect _geometry: root.windowGeometry(modelData)
          // Active window of this workspace (niri's per-workspace
          // active_window_id) — always shown; it's the "current window of
          // that row" marker, independent of which workspace is focused.
          readonly property bool _activeInWs: modelData.id === root.activeWindowId(modelData.workspaceId)
          readonly property bool _inActiveCol: {
            var fp = root.focusedWindowPos();
            return fp !== null && modelData.workspaceId === fp.ws && _col === fp.col;
          }
          // Secondary tier: active window of a non-focused workspace, or any
          // window in the focused window's column. The focused window itself
          // always keeps the primary tier.
          readonly property bool _secondary: !winRect._current && (_activeInWs || _inActiveCol)

          // Position: row slot top (stride monH + _rowGap) + proportional
          // tile offset within the column
          x: _geometry.x
          y: _geometry.y
          width: _geometry.width
          height: _geometry.height

          // Visual hierarchy: urgent (mError) > focused global (primary,
          // strongest fill) > secondary (active in workspace or in active
          // column) > normal
          readonly property color winColor: modelData.isUrgent ? root.theme.mError : (_secondary ? root.theme.mSecondary : root.theme.mPrimary)
          // Hover is STATE-DRIVEN: hoveredWinId is the single source of
          // truth — tile color, corner-button colors, icon wash and the
          // info line all derive from it, so setting hoveredWinId
          // programmatically renders exactly like a real mouseover
          readonly property bool _hovered: modelData.id === root.hoveredWinId

          // If this tile dies mid-gesture (model churn), abort the drag
          // rather than leaving a stuck ghost/highlight behind
          Component.onDestruction: {
            if (root._pressWinId === modelData.id || root._dragWinId === modelData.id)
              root._cancelDrag();
          }

          // This tile is the one being dragged — render as an empty slot
          // (outline only) so it reads as "will move", not "will copy"
          readonly property bool _dragged: modelData.id === root._dragWinId && root._dragging

          // DRAG AFFORDANCE: while a drag runs (from the 300ms hold), every
          // tile except the source dims to ~55% so the dragged window
          // (empty slot + ghost) is unmistakable
          readonly property real _dragDim: (root._dragging && modelData.id !== root._dragWinId) ? 0.55 : 1.0

          // One proportional box drives the app icon and its overlays.
          readonly property real _iconSize: Math.min(width, height) * 0.6

          // Contrast glyph color derived from the tile's EFFECTIVE
          // background (tile color at its opacity, blended over the panel
          // surface): bright tile (green hover) -> dark glyph; dark tile
          // (blue focus, dim normal) -> light glyph
          function _lum(c) {
            return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
          }
          readonly property color _tileBg: _hovered ? root.theme.mTertiary : winColor
          readonly property real _tileBgOpacity: _hovered ? 1.0 : (winRect._current ? 1.0 : (_secondary ? 0.3 : 0.15))
          readonly property real _bgLum: _tileBgOpacity * _lum(_tileBg) + (1 - _tileBgOpacity) * _lum(root.theme.mSurface)
          readonly property color _contrastColor: _bgLum > 0.5 ? root.theme.mSurface : root.theme.mOnSurface
          // Shared by the tile's corner buttons: 50% mOnTertiary preview
          readonly property color _onTertiaryHalf: Qt.rgba(root.theme.mOnTertiary.r, root.theme.mOnTertiary.g, root.theme.mOnTertiary.b, 0.5)

          // Icon selection: foreground-app icon for terminal tiles when the
          // bridge resolved one (and the setting allows), else the window's
          // own app icon. An unresolvable fg icon falls through to the app
          // icon via AtmoAppIcon's fallbackName — "if available" is automatic.
          readonly property var _term: root.terminalInfo ? root.terminalInfo[modelData.id] : null
          readonly property string _appIcon: ThemeIcons.iconNameForAppId(modelData.appId || "")
          readonly property string _fgIcon: (root.terminalIcons && _term && _term.fg) ? ThemeIcons.iconNameForAppId(_term.fg) : ""
          // Browser favicon (file path from the bridge's cache) wins over
          // app/fg icons when resolved; empty string means "no favicon"
          readonly property var _browser: root.browserInfo ? root.browserInfo[modelData.id] : null
          readonly property string _favicon: (root.browserIcons && _browser && _browser.icon) ? ("file://" + _browser.icon) : ""
          // Native favicon px (0 = unknown); the overlay never renders
          // larger than this — small cached icons stay crisp
          readonly property real _faviconW: (_browser && _browser.iconW) || 32
          // Audio attribution for this tile's window (null = not sounding
          // or not confidently attributed — no badges then)
          readonly property var _audio: root.audioInfo ? root.audioInfo[modelData.id] : null

          // Tile body. Hover replaces the color with tertiary at full
          // opacity, regardless of tier. While dragged it becomes an
          // empty outline slot (the ghost carries the window's identity).
          Rectangle {
            anchors.fill: parent
            color: winRect._dragged ? "transparent" : (winRect._hovered ? root.theme.mTertiary : winRect.winColor)
            opacity: winRect._dragDim * (winRect._dragged ? 1.0 : (winRect._hovered ? 1.0 : (winRect._current ? 1.0 : (winRect._secondary ? 0.3 : 0.15))))
            Behavior on opacity {
              NumberAnimation {
                duration: 150
              }
            }
            border.color: winRect._dragged ? root.theme.mOutline : (winRect._hovered ? root.theme.mTertiary : winRect.winColor)
            border.width: winRect._dragged ? 1 : ((winRect._current || winRect._secondary || winRect._hovered) ? 2 : 1)
          }

          // Base app icon (terminal fg-app or window app), with a rounded
          // chunk CUT OUT of its bottom-right corner while a site favicon
          // badge sits there. The wash shader stays on the inner icon; the
          // cutout mask lives on this wrapper (inverted MultiEffect mask).
          Item {
            id: iconWrap
            anchors.centerIn: parent
            // Centered, uniform space on every side of the smaller tile axis.
            width: winRect._iconSize
            height: width
            // Hide icons on tiles too small to read them — evaluated at the
            // rendered size; user setting hides them entirely
            readonly property bool _inputReady: width >= 14
            property real _reveal: _inputReady ? 1 : 0
            Behavior on _reveal {
              NumberAnimation {
                duration: root.theme.animationFast
              }
            }
            visible: !root.hideIcons && !winRect._dragged && _reveal > 0
            opacity: _reveal * ((winRect._current || winRect._hovered) ? 1.0 : 0.75)

            // Badge rect (tile bottom-right, 2px margin) mapped into this
            // item's coordinate space for the cutout
            readonly property real _badgeX: (winRect.width - favBadge.width - 2) - x
            readonly property real _badgeY: (winRect.height - favBadge.height - 2) - y

            AtmoAppIcon {
              id: baseIcon
              anchors.fill: parent
              name: winRect._fgIcon || winRect._appIcon
              fallbackName: winRect._appIcon
              smooth: true

              layer.enabled: !(winRect._current || winRect._hovered)
              layer.textureSize: root._textureSize(baseIcon.pixelSize)
              layer.smooth: true
              layer.effect: ShaderEffect {
                property color targetColor: root.theme.mOnSurface
                // Mask mode (4.0): flat washed-out color, alpha from luminance —
                // dark icon backgrounds vanish, every icon reads as a uniform
                // soft watermark regardless of its original colors
                property real colorizeMode: 4.0
                property real blendStrength: 0.0
                property real hueAdjustment: 0.0
                fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
              }
            }

            // Cutout shape for the mask. Lives in place (MultiEffect needs
            // the item in-scene to capture it); hideSource keeps it off the
            // screen while the layer is active, and the rect's own visible
            // binding keeps it from painting when the layer is disabled
            // (non-browser tiles — an in-tree white rect would show).
            Item {
              id: cutoutMask
              anchors.fill: parent
              Rectangle {
                visible: favBadge.visible
                x: iconWrap._badgeX - 3
                y: iconWrap._badgeY - 3
                width: favBadge.width + 6
                height: favBadge.height + 6
                radius: 4
                color: "white"
              }
            }

            layer.enabled: favBadge.visible
            layer.textureSize: root._textureSize(baseIcon.pixelSize)
            layer.smooth: true
            layer.effect: MultiEffect {
              maskEnabled: true
              maskInverted: true
              maskThresholdMin: 0.5
              maskSpreadAtMin: 1.0
              maskSource: ShaderEffectSource {
                sourceItem: cutoutMask
                hideSource: true
                textureSize: iconWrap.layer.textureSize
              }
            }
          }

          // Site favicon for browser tiles — small badge anchored to the
          // tile's bottom-right corner, in the area cut out of the base
          // icon. Size is the smaller of 60% of the icon box and the
          // favicon's native resolution,
          // so cached 32px icons stay crisp on huge tiles.
          MapFavicon {
            id: favBadge
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            readonly property real _box: winRect._iconSize
            // Per-mode rendered px cap: 32 on Large, 16 on Compact/Regular
            readonly property real _favCap: root._faviconCap
            // Native-res clamp with the mode cap on top
            width: Math.max(4, Math.min(_box * 0.6, _favCap, winRect._faviconW))
            height: width
            visible: !root.hideIcons && !winRect._dragged && winRect._favicon !== "" && iconWrap.visible
            opacity: iconWrap.opacity
            useSharedDecoder: root.mapFacade.currentShell
            iconSource: winRect._favicon
            sourceSize: Qt.size(winRect._faviconW, winRect._faviconW)

            layer.enabled: !(winRect._current || winRect._hovered)
            layer.textureSize: root._textureSize(winRect._faviconW)
            layer.smooth: true
            layer.effect: ShaderEffect {
              property color targetColor: root.theme.mOnSurface
              property real colorizeMode: 4.0
              property real blendStrength: 0.0
              property real hueAdjustment: 0.0
              fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
            }
          }

          MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: {
              root.hoverEnter(modelData.workspaceId);
              root.hoveredWinId = modelData.id;
            }
            onExited: {
              if (root.hoveredWinId === modelData.id)
                root.hoveredWinId = null;
              root.hoverExit();
            }
            onPressed: mouse => {
              // Record press position/time; start the hold timer that will
              // BEGIN the drag (position 0) at 300ms
              root._cancelDrag();
              if (mouse.button === Qt.LeftButton) {
                root._capturePress(modelData.id, hoverArea.mapToItem(null, mouse.x, mouse.y));
                dragH.enabled = true;
                pressHoldTimer.restart();
              }
            }
            onReleased: {
              root._pressWinId = null;
              pressHoldTimer.stop();
              // Held long enough to start the drag but never moved → the
              // handler never activated: cancel, no drop, no navigation
              if (root._dragging && !root._activeDragHandler)
                root._cancelDrag();
            }
            onCanceled: {
              // A DragHandler takeover also cancels MouseArea. Give the grab
              // transition a chance to adopt this press before clearing it.
              const pressTime = root._pressTime;
              const windowId = modelData.id;
              Qt.callLater(() => {
                if (root._pressTime === pressTime && root._pressWinId === windowId && !root._activeDragHandler)
                  root._cancelDrag();
              });
            }
            onClicked: function (mouse) {
              // A drag that the DragHandler consumed never reaches here —
              // the handler's takeover cancels the MouseArea's press
              if (mouse.button === Qt.LeftButton && Date.now() - root._pressTime < pressHoldTimer.interval) {
                if (root.mapFacade.focusWindow(modelData.id))
                  root.navigationRequested();
              } else if (mouse.button === Qt.RightButton) {
                root.openWindowMenu(winRect, modelData.id);
              }
            }
          }

          // The drag itself: ALWAYS enabled so it activates on any
          // press+move (enabling mid-press doesn't work — the handler only
          // arms for presses that START while enabled). Long-press is a
          // decision made at activation: ignore movement before the hold.
          DragHandler {
            id: dragH
            acceptedButtons: Qt.LeftButton
            target: null
            onActiveChanged: {
              if (dragH.active) {
                if (root._pressWinId !== modelData.id || Date.now() - root._pressTime < pressHoldTimer.interval) {
                  // Too early; the next press re-arms the handler.
                  dragH.enabled = false;
                  root._pressWinId = null;
                  pressHoldTimer.stop();
                  return;
                }
                // Adopt the press even if the movement arrived in the same
                // frame as the hold timeout, before the timer fired.
                pressHoldTimer.stop();
                root._dragWinId = modelData.id;
                root._activeDragHandler = dragH;
                root._dragging = true;
                root._pressWinId = null;
              }
            }
            onGrabChanged: (transition, point) => {
              if (root._activeDragHandler !== dragH)
                return;
              if (transition === PointerDevice.UngrabExclusive) {
                // The release event owns the final position; the centroid
                // can already have been reset by the time this signal fires.
                if (point.state === EventPoint.Released)
                  root.mapFacade.drop(root._dragWinId, root._targetAt(root.mapFromItem(null, point.scenePosition)), root._dragAtPress);
                root._cancelDrag();
              } else if (transition === PointerDevice.CancelGrabExclusive) {
                root._cancelDrag();
              }
            }
          }

          // Play/pause button — top-left corner, mirrors the mute button.
          // Only shown when the window has a controllable MPRIS player
          Item {
            id: playButton
            anchors.left: parent.left
            anchors.leftMargin: 2
            anchors.top: parent.top
            anchors.topMargin: 2
            readonly property real _box: winRect._iconSize
            width: Math.max(5, _box * 0.33)
            height: width
            visible: root.audioIndicators && !winRect._dragged && !!winRect._audio && !!winRect._audio.player && iconWrap.visible
            opacity: iconWrap._reveal

            AtmoIcon {
              anchors.fill: parent
              icon: (winRect._audio && winRect._audio.playing) ? Icon.mediaPause : Icon.mediaPlay
              pointSize: Math.max(5, playButton._box * 0.33)
              applyUiScale: false
              color: playArea.containsMouse ? root.theme.mOnTertiary : ((winRect._hovered || winRect._current) ? winRect._onTertiaryHalf : winRect._contrastColor)
              opacity: (winRect._current || winRect._hovered) ? 1.0 : 0.75

              layer.enabled: !(winRect._current || winRect._hovered)
              layer.textureSize: root._textureSize(baseIcon.pixelSize)
              layer.smooth: true
              layer.effect: ShaderEffect {
                property color targetColor: root.theme.mOnSurface
                property real colorizeMode: 4.0
                property real blendStrength: 0.0
                property real hueAdjustment: 0.0
                fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
              }
            }

            MouseArea {
              id: playArea
              enabled: iconWrap._inputReady
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton
              onEntered: {
                root.hoverEnter(modelData.workspaceId);
                root.hoveredWinId = modelData.id;
              }
              onExited: {
                if (root.hoveredWinId === modelData.id)
                  root.hoveredWinId = null;
                root.hoverExit();
              }
              onClicked: root.playToggleRequested(modelData.id)
            }
          }

          // Audio indicator — combined state-icon + mute button at the
          // tile's top-right. Declared AFTER hoverArea so its MouseArea
          // wins clicks in its corner (clicking it must never focus the
          // window or close the panel). Icon shows stream state and flips
          // on mute, so the action is always reversible.
          Item {
            id: audioButton
            anchors.right: parent.right
            anchors.rightMargin: 2
            anchors.top: parent.top
            anchors.topMargin: 2
            readonly property real _box: winRect._iconSize
            width: Math.max(5, _box * 0.33)
            height: width
            visible: root.audioIndicators && !winRect._dragged && !!winRect._audio && iconWrap.visible
            opacity: iconWrap._reveal

            AtmoIcon {
              anchors.fill: parent
              icon: (winRect._audio && winRect._audio.muted) ? Icon.volumeMute : Icon.volumeHigh
              pointSize: Math.max(5, audioButton._box * 0.33)
              applyUiScale: false
              // Icon hover -> mOnTertiary full; active/hovered tile ->
              // same color at 50% opacity (softer preview of the armed
              // state); otherwise luminance-derived contrast
              color: audioArea.containsMouse ? root.theme.mOnTertiary : ((winRect._hovered || winRect._current) ? winRect._onTertiaryHalf : winRect._contrastColor)
              opacity: (winRect._current || winRect._hovered) ? 1.0 : 0.75

              layer.enabled: !(winRect._current || winRect._hovered)
              layer.textureSize: root._textureSize(baseIcon.pixelSize)
              layer.smooth: true
              layer.effect: ShaderEffect {
                property color targetColor: root.theme.mOnSurface
                property real colorizeMode: 4.0
                property real blendStrength: 0.0
                property real hueAdjustment: 0.0
                fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/appicon_colorize.frag.qsb")
              }
            }

            MouseArea {
              id: audioArea
              enabled: iconWrap._inputReady
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton
              // Feed the workspace hover-band counter just like the tile's
              // own area, so crossing tile<->button doesn't flicker the band
              onEntered: {
                root.hoverEnter(modelData.workspaceId);
                root.hoveredWinId = modelData.id;
              }
              onExited: {
                if (root.hoveredWinId === modelData.id)
                  root.hoveredWinId = null;
                root.hoverExit();
              }
              onClicked: root.muteToggleRequested(modelData.id)
            }
          }
        }
      }

      Item {
        y: root._layout.infoY
        width: mapContent.width
        height: root._layout.infoHeight
        z: 90
        clip: true

        Column {
          id: infoLines
          visible: root.hoverInfo && root._infoLines.length > 0
          width: parent.width - 2 * Math.min(parent.width / 4, root._barWidth + root.theme.marginM)
          anchors.centerIn: parent
          Repeater {
            model: root._infoLines
            NText {
              required property var modelData
              text: modelData.text
              color: root.theme.mOnSurfaceVariant
              pointSize: root._hoverPointSize
              width: infoLines.width
              maximumLineCount: 1
              wrapMode: Text.NoWrap
              elide: modelData.elide
              horizontalAlignment: Text.AlignHCenter
            }
          }
        }
      }
  }

  // The ghost can enter the phantom. The placement marker draws above it
  // but remains clipped to the map viewport.
  Item {
    id: dragOverlay
    anchors.fill: parent
    visible: root._dragging
    z: 101

    Item {
      id: dragGhost

      readonly property var _win: {
        for (var i = 0; i < root._windows.length; i++) {
          if (root._windows[i].id === root._dragWinId)
            return root._windows[i];
        }
        return null;
      }
      width: Math.max(32, 240 * root._layout.scale)
      height: width * 0.7
      readonly property point _position: root._dragPointer
      x: _position.x - width / 2
      y: _position.y - height / 2

      Rectangle {
        anchors.fill: parent
        radius: 6
        color: root.theme.mSurface
        border.color: root.theme.mPrimary
        border.width: 2
        opacity: 0.92
      }
      AtmoAppIcon {
        anchors.centerIn: parent
        width: Math.max(12, parent.height - 12)
        height: width
        name: dragGhost._win ? ThemeIcons.iconNameForAppId(dragGhost._win.appId || "") : "application-x-executable"
      }
    }
  }

  Item {
    id: placementViewport

    // The seam is already in map-local coordinates. Share the map's bounds.
    anchors.fill: mapContent
    z: dragOverlay.z + 1
    clip: true
    visible: !!root._dragTarget?.seam
    readonly property rect seam: root._dragTarget?.seam ?? Qt.rect(0, 0, 0, 0)

    Item {
      id: seamBox

      x: placementViewport.seam.x
      y: placementViewport.seam.y
      width: placementViewport.seam.width
      height: placementViewport.seam.height

      Rectangle {
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        width: seamBox.width || root.theme.borderM
        height: seamBox.height || root.theme.borderM
        color: root.theme.mPrimary
      }
    }
  }

  // The insert target and all real rows fit together during a drag.
  Item {
    id: phantomRow
    visible: root._dragging
    anchors.bottom: mapContent.top
    anchors.left: mapContent.left
    width: mapContent.width
    height: root._phantomH
    z: 100

    // Soft band — clearly visible, brighter when it's the drop target
    Rectangle {
      anchors.fill: parent
      color: root.theme.mPrimary
      opacity: root._dropMove?.insertAtIndex === 1 ? 0.32 : 0.16
      Behavior on opacity {
        NumberAnimation {
          duration: 120
        }
      }
    }
    // Bright line at the very top edge
    Rectangle {
      x: 0
      y: 0
      width: parent.width
      height: 2
      color: root.theme.mPrimary
      opacity: root._dropMove?.insertAtIndex === 1 ? 1.0 : 0.6
    }
    // Left indicator bar (same as real rows)
    Rectangle {
      x: 0
      y: 0
      width: root._barWidth
      height: parent.height
      color: root.theme.mPrimary
      opacity: root._dropMove?.insertAtIndex === 1 ? 1.0 : 0.6
    }
  }

  NText {
    id: emptyLabel
    visible: root.mapFacade.mapState.ready && root._windows.length === 0
    anchors.centerIn: parent
    text: "No windows"
    color: root.theme.mOnSurfaceVariant
  }
}

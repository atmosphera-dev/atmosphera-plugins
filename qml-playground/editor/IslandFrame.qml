pragma ComponentBehavior: Bound
import QtQuick
import qs.Services.Plugins
import "../Preview.js" as Preview
import "../PreviewInputs.js" as PreviewInputs
import "PreviewFocus.js" as PreviewFocus
import "WorkspaceState.js" as WorkspaceState

FocusScope {
  id: root

  required property var theme
  required property var tr
  required property QtObject surfaceOwner
  required property string pluginKey
  required property string pluginName
  required property string role
  required property string file
  required property string edge
  property bool fileItem: false
  readonly property bool previewSupported: !fileItem || Preview.supportsFilePreview(surface)
  required property rect workArea
  required property Item movementPlane
  required property IslandPlacement placement
  required property real ringOutset
  property var savedPosition: null
  required property var barMetrics
  required property var barPlacement
  readonly property real thickness: barMetrics?.barHeight ?? 0
  readonly property int localIndex: placement?.frames.indexOf(root) ?? -1
  readonly property int localCount: placement?.frames.length ?? 0
  property bool selected: false
  property string highlightLocation: ""
  readonly property bool bar: role === "barWidget"
  readonly property bool vertical: edge === "left" || edge === "right"
  readonly property string hostId: pluginKey + "/" + role + (edge ? "/" + edge : "")
  readonly property string stateLabel: statusText()
  readonly property string previewNotice: attempt.serving ? stateLabel : ""
  property var attempt: ({status: "waiting", serving: null, errors: []})
  property var dragPoint: null
  readonly property var manualPosition: dragPoint ?? WorkspaceState.positionFromState(savedPosition, workArea)
  readonly property real maxX: Math.max(0, workArea.width - width)
  readonly property real maxY: Math.max(0, workArea.height - height)

  signal activated(string pluginKey, string file)
  signal positionCommitted(point position)
  objectName: "playgroundIsland"
  implicitWidth: vertical ? thickness : Math.max(surface.preferredWidth, fallbackWidth())
  implicitHeight: bar && !vertical ? thickness : Math.max(surface.preferredHeight, fallbackHeight())
  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.name: pluginName + ": " + file
  Accessible.description: stateLabel
  Accessible.onPressAction: root.openFile()
  Keys.onReturnPressed: root.openFile()
  Keys.onSpacePressed: root.openFile()
  Keys.onTabPressed: event => PreviewFocus.forwardTab(event, root, backSeat)

  Connections {
    target: root.Window.window
    function onActiveFocusItemChanged() {
      PreviewFocus.redirectFocus(target.activeFocusItem, surface, root);
    }
  }

  function openFile() {
    forceActiveFocus(Qt.OtherFocusReason);
    activated(pluginKey, file);
  }

  function boundedPosition(point) {
    return Qt.point(Math.min(maxX, Math.max(0, point.x)), Math.min(maxY, Math.max(0, point.y)));
  }

  // The layout owns default seats. Only a manually placed point is clamped;
  // clamping the seats independently would stack entire rows on overflow.
  x: displayPosition.x
  y: displayPosition.y
  readonly property rect defaultSeat: placement?.rectFor(localIndex) ?? Qt.rect(0, 0, 0, 0)
  readonly property point displayPosition: manualPosition ? boundedPosition(manualPosition) : Qt.point(defaultSeat.x, defaultSeat.y)

  function fallbackWidth() {
    return surface.preferredWidth > 0 ? 0 : (bar ? 2 * thickness : 180 * theme.uiScaleRatio);
  }

  function fallbackHeight() {
    return surface.preferredHeight > 0 ? 0 : (bar ? 2 * thickness : 52 * theme.uiScaleRatio);
  }

  function statusText() {
    if (!previewSupported)
      return tr("editor.preview-needs-newer-shell");
    switch (attempt.status) {
    case "loaded": return "";
    case "static-refusal": return tr(attempt.serving ? "editor.preview-old-unavailable" : "editor.preview-unavailable");
    case "failed":
    case "refused":
    case "cancelled": return tr(attempt.serving ? "editor.preview-old-error" : "editor.preview-error");
    default: return tr(attempt.serving ? "editor.preview-old-loading" : "editor.preview-loading");
    }
  }

  function refuse(generation = 0) {
    // No request with refused bytes. Cancel a not-yet-loaded older attempt
    // before it can promote; release() may then also retire its old content.
    if (fileItem || surface.status === "loading")
      surface.release();
    attempt = {generation, status: "static-refusal", serving: surface.receipt?.servingRevisionId, errors: []};
  }

  function mount(staged, hold, settings, translations) {
    const request = Preview.requestFor(staged, hostId);
    attempt = {requestId: request.requestId, viewId: surface.viewId, generation: staged.generation, status: "loading",
      serving: attempt.serving, errors: []};
    if (!fileItem) {
      surface.settingsSnapshot = settings;
      surface.translationsSnapshot = translations;
    }
    Preview.mountRequest(surface, fileItem, file, request, hold.retain);
  }

  function release() {
    surface.release();
  }

  function itemsFor(loc: string, includeEmpty: bool): var {
    const matches = [];
    function visit(item) {
      // A not-yet-promoted host candidate is hidden. Follow the public
      // visual tree so list/repeater instances are included, not templates.
      if (!item.visible)
        return;
      if (item["__pgLoc"] === loc && (includeEmpty || (item.width > 0 && item.height > 0)))
        matches.push(item);
      for (const child of item.children)
        visit(child);
    }
    if (loc && attempt.serving)
      for (const child of surface.children)
        visit(child);
    return matches;
  }

  function syncOutlines() {
    const boxes = itemsFor(highlightLocation, false).map(item => item.mapToItem(outlines, 0, 0, item.width, item.height));
    const previous = outlines.boxes;
    if (boxes.length !== previous.length || boxes.some((box, i) => box.x !== previous[i].x
        || box.y !== previous[i].y || box.width !== previous[i].width || box.height !== previous[i].height))
      outlines.boxes = boxes;
  }

  PluginSurfaceHost {
    id: surface
    objectName: "playgroundSurfaceHost"
    anchors.fill: parent
    pluginKey: root.pluginKey
    entryPoint: root.role
    hostId: root.hostId
    surfaceOwner: root.surfaceOwner
    themePalette: root.theme
    themeStyleValues: root.theme
    // The editor alone owns input. No requestHooks: facade requests are
    // locally refused, never forwarded to a native presentation service.
    enabled: true
    placement: ({id: root.hostId, edge: root.edge, index: root.localIndex})
    hostLayout: root.bar ? PreviewInputs.laneHostLayout(root.edge, root.barMetrics, root.barPlacement,
      root.placement, root.workArea, root.theme) : ({})
    context: {
      if (root.fileItem)
        return {};
      switch (root.role) {
      case "barWidget": return {widgetId: "plugin:" + root.pluginKey, section: "center",
        sectionWidgetIndex: root.localIndex, sectionWidgetsCount: root.localCount};
      case "panel": return {panelWorkArea: root.workArea};
      case "desktopWidget": return {widgetData: {id: "plugin:" + root.pluginKey, scale: 1}, widgetIndex: root.localIndex};
      default: return {section: "quickSettings", widgetSettings: {}};
      }
    }
    onReceiptChanged: root.attempt = Preview.attempt(root.attempt, receipt)
  }

  Rectangle {
    anchors.fill: parent
    visible: !root.attempt.serving
    radius: root.bar ? root.theme.radiusXS : root.theme.radiusL
    color: root.bar ? "transparent" : root.theme.mSurface
    border.color: root.theme.mOutline
    border.width: root.bar ? 0 : root.theme.borderS
  }

  Text {
    visible: !root.attempt.serving && !!root.stateLabel
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    anchors.margins: root.theme.marginXS
    text: root.vertical ? root.pluginName : root.stateLabel
    elide: Text.ElideRight
    wrapMode: root.previewSupported ? Text.NoWrap : Text.WordWrap
    horizontalAlignment: Text.AlignHCenter
    color: root.theme.mOnSurface
    font.pixelSize: root.theme.fontSizeS
  }

  MouseArea {
    id: input
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    cursorShape: root.bar ? Qt.PointingHandCursor : drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    drag.target: root.movementPlane && (pressedButtons & Qt.LeftButton) ? dragPosition : null
    drag.maximumX: root.maxX
    drag.maximumY: root.maxY
    drag.minimumX: 0
    drag.minimumY: 0
    drag.smoothed: false
    onPressed: event => {
      if (!root.bar && event.button === Qt.LeftButton)
        dragPosition.setPosition(root.displayPosition);
    }
    onPositionChanged: {
      if (drag.active)
        root.dragPoint = Qt.point(dragPosition.x, dragPosition.y);
    }
    onReleased: root.finishDrag()
    onCanceled: root.dragPoint = null
    onClicked: event => { if (event.button === Qt.LeftButton) root.openFile(); }
    onWheel: event => { event.accepted = true; }
  }

  function finishDrag() {
    if (dragPoint !== null)
      positionCommitted(boundedPosition(dragPoint));
    dragPoint = null;
  }

  // Let MouseArea own drag threshold/grab/click arbitration without writing to
  // the frame's x/y bindings. Its target lives in the stable canvas coordinates.
  Item {
    id: dragPosition
    visible: false
    parent: root.movementPlane ?? root

    function setPosition(point) {
      x = point.x;
      y = point.y;
    }
  }

  Rectangle {
    objectName: "playgroundIslandRing"
    anchors.fill: parent
    anchors.margins: root.bar ? 0 : -root.ringOutset
    visible: !!root.previewNotice || root.selected || root.activeFocus || input.containsMouse
    color: "transparent"
    radius: root.bar ? root.theme.radiusXS : root.theme.radiusL
    border.width: 2 * root.theme.borderS
    border.color: root.previewNotice ? root.theme.mStandout : root.theme.mPrimary
  }

  Item {
    id: outlines
    anchors.fill: parent
    z: 1
    clip: true
    enabled: false
    visible: !!root.highlightLocation && !!root.attempt.serving
    property var boxes: []

    // Geometry can change anywhere in an item's ancestry, even without a
    // resize of the host. Sample only while a source location is active.
    FrameAnimation {
      running: outlines.visible
      onTriggered: root.syncOutlines()
    }

    Repeater {
      model: outlines.boxes.length

      Rectangle {
        required property int index
        readonly property rect box: outlines.boxes[index] ?? Qt.rect(0, 0, 0, 0)
        objectName: "playgroundSourceOutline"
        x: box.x
        y: box.y
        width: box.width
        height: box.height
        color: "transparent"
        radius: root.theme.radiusXS
        border.width: 2 * root.theme.borderS
        border.color: root.theme.mPrimary
      }
    }
  }

  // Keep last: Shift+Tab from after the island reaches it before any preview
  // content, and it hands focus to the frame.
  Item {
    id: backSeat
    objectName: "playgroundIslandBackSeat"
    activeFocusOnTab: true
    Accessible.ignored: true
    onActiveFocusChanged: if (activeFocus) PreviewFocus.leaveBackSeat(backSeat, root)
  }
}

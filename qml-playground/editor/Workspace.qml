pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Services.Plugins as Plugins
import qs.Services.Theming as Theming
import "../Preview.js" as Preview
import "../PreviewInputs.js" as PreviewInputs
import "InspectionSource.js" as Inspection
import "ValueLiterals.js" as Values
import "WorkspaceState.js" as WorkspaceState

Rectangle {
  id: root

  required property var theme
  required property real inset
  required property var tr
  required property var previewEntries
  required property var stagePreview
  required property var previewCurrent
  required property var previewInputs
  required property string outputName
  required property var barPlacement
  required property var inspectionData
  required property var openedFile
  property string highlightLocation: ""
  required property var selection
  required property var savedPositions
  property var frames: new Map()
  readonly property var orderedFrames: WorkspaceState.seatOrder(selection, frames)
  property var noticeAttempts: new Map()
  readonly property string previewNotice: Preview.noticeFor(noticeAttempts)
  readonly property var tickets: new Map()
  readonly property var pending: new Map()
  property var inspector: ({hints: {}, shellTypes: new Map(), shellTexts: {}, nativeTypes: {}})
  property int inspectionRevision: 0
  signal fileRequested(string key, string file)
  signal feedbackReady(string key, var feedback)
  signal positionCommitted(string hostId, point position, rect workArea)
  readonly property real uiScale: theme.uiScaleRatio
  readonly property var barMetrics: ({top: laneMetrics("top"), bottom: laneMetrics("bottom"),
    left: laneMetrics("left"), right: laneMetrics("right")})

  objectName: "playgroundWorkspace"
  color: theme.mSurfaceVariant

  function laneMetrics(edge) {
    return PreviewInputs.laneMetrics(theme, outputName, edge, barPlacement?.edge ?? "");
  }

  function lanes() {
    return {top: topLane, bottom: bottomLane, left: leftLane, right: rightLane, "": centerPlacement};
  }

  function reviseFrames(plugin) {
    const key = plugin.pluginId;
    const remaining = frames.get(key) ?? new Map();
    const next = new Map();
    const byEdge = lanes();
    for (const part of Preview.parts(previewEntries(key))) {
      const id = part.role + ":" + part.edge;
      const existing = remaining.get(id);
      remaining.delete(id);
      if (existing && existing.file === part.file) {
        next.set(id, existing);
        continue;
      }
      if (existing)
        retireFrame(existing);
      const lane = byEdge[part.edge];
      const item = island.createObject(lane.parent, {placement: lane, pluginKey: key, pluginName: plugin.name,
        role: part.role, edge: part.edge, file: part.file, fileItem: plugin.kind === "file"});
      if (item)
        next.set(id, item);
    }
    for (const item of remaining.values())
      retireFrame(item);
    frames = new Map(frames).set(key, next);
    return next;
  }

  function retireFrame(item) {
    item.visible = false;
    noticeAttempts = Preview.updateNotices(noticeAttempts, item.hostId, null);
    item.release();
    item.destroy();
  }

  function invalidate(key) {
    tickets.delete(key);
    pending.delete(key);
    ++inspectionRevision;
  }

  function schedule(plugin) {
    invalidate(plugin.pluginId);
    pending.set(plugin.pluginId, plugin);
    reloadTimer.restart();
  }

  function flush() {
    const plugins = Array.from(pending.values());
    pending.clear();
    for (const plugin of plugins)
      load(plugin);
  }

  function load(plugin) {
    const key = plugin.pluginId;
    const current = reviseFrames(plugin);
    if (plugin.kind === "file" && !current.values().next().value?.previewSupported)
      return;
    const ticket = {staged: null, failed: false};
    const liveTickets = tickets;
    liveTickets.set(key, ticket);
    stagePreview(key).then(result => {
      if (!result.ok) {
        if (liveTickets.get(key) === ticket) {
          ticket.failed = true;
          for (const item of current.values())
            item.refuse();
          ++root.inspectionRevision;
        }
        return;
      }
      const staged = result.value;
      const hold = Preview.retainRevision(() => staged.release().catch(error => console.warn("Playground preview cleanup: " + error)));
      root.deliverPreview(plugin, liveTickets, ticket, current, staged, hold);
    });
  }

  function stageCurrent(plugin, liveTickets, ticket, staged) {
    if (liveTickets.get(plugin.pluginId) !== ticket)
      return false;
    if (previewCurrent(plugin.pluginId, staged))
      return true;
    schedule(plugin);
    return false;
  }

  function deliverPreview(plugin, liveTickets, ticket, frames, staged, hold) {
    if (!stageCurrent(plugin, liveTickets, ticket, staged)) {
      hold.finish();
      return;
    }
    const key = plugin.pluginId;
    const roles = Object.keys(staged.admissions).filter(role => staged.admissions[role].admitted);
    const needsInputs = plugin.kind !== "file" && roles.length > 0;
    const inputs = needsInputs ? previewInputs(key, outputName, roles) : Promise.resolve(null);
    const delivery = inputs.then(values => {
      if (!root.stageCurrent(plugin, liveTickets, ticket, staged))
        return;
      if (needsInputs && values === null)
        return;
      ticket.staged = staged;
      staged.inspection = Inspection.sourcesFor(staged.sources);
      for (const item of frames.values()) {
        if (staged.admissions[item.role]?.admitted && root.previewEntries(key)[item.role] === item.file)
          item.mount(staged, hold, item.bar ? values?.bar : values?.base, values?.translations);
        else
          item.refuse(staged.generation);
      }
      root.refreshFeedback(key);
    });
    Preview.always(delivery, hold.finish);
  }

  function refreshFeedback(key) {
    ++inspectionRevision;
    const staged = tickets.get(key)?.staged;
    if (!staged)
      return;
    const status = Preview.feedback(staged, Array.from(frames.get(key).values(), item => item.attempt));
    if (status)
      feedbackReady(key, status);
  }

  function shellType(value) {
    if (!Values.nativeBrand(value))
      return "";
    if (value instanceof Plugins.PluginSurfaceApi)
      return "PluginSurfaceApi";
    if (Values.matchesInlineType(value, themeTypeSlot))
      return "Values";
    return "";
  }

  QtObject {
    id: themeTypeSlot
    property Theming.PluginThemeSource.Values candidate: null
  }

  // A target carries the currently displayed bytes and its exact part span.
  // The resolver never substitutes a previous serving generation.
  function partValues(pluginKey, location, target) {
    if (!target?.file?.endsWith(".qml"))
      return null;
    const ticket = tickets.get(pluginKey);
    if (ticket?.failed)
      return {state: "error"};
    const staged = ticket?.staged;
    const result = Inspection.resolvePart(staged, target.file, target.text, target.part,
      orderedFrames.filter(frame => frame.pluginKey === pluginKey), inspector, root.shellType);
    return result && Object.assign({hints: inspector.hints, location}, result);
  }

  function shellSource(file: string): var {
    return Inspection.indexedShellText(inspector.shellTypes, inspector.shellTexts, file);
  }

  function reachedNeighbour(key, file) {
    return Preview.reachedNeighbour(tickets.get(key)?.staged, file);
  }

  function fileApiMarks(tab) {
    return Preview.fileApiMarks(tickets.get(tab?.key)?.staged, tab);
  }

  function remove(key) {
    pending.delete(key);
    tickets.delete(key);
    ++inspectionRevision;
    const old = frames.get(key);
    const remaining = new Map(frames);
    remaining.delete(key);
    frames = remaining;
    if (old)
      for (const item of old.values())
        retireFrame(item);
  }

  function clear() {
    reloadTimer.stop();
    pending.clear();
    for (const key of Array.from(frames.keys()))
      remove(key);
  }

  Component.onCompleted: inspectionData().then(data => {
    root.inspector = {hints: data.hints, effects: data.effects, shellTypes: Inspection.shellTypes(data.sources),
      shellPaths: data.shellPaths, shellTexts: data.sources, nativeTypes: Inspection.nativeTypes(data.lazy)};
    ++root.inspectionRevision;
  })
  Component.onDestruction: tickets.clear()

  Timer {
    id: reloadTimer
    interval: 200
    onTriggered: root.flush()
  }

  Component {
    id: island

    IslandFrame {
      theme: root.theme
      tr: root.tr
      surfaceOwner: root
      ringOutset: centerPlacement.ringOutset
      barMetrics: root.barMetrics[edge] ?? null
      barPlacement: root.barPlacement
      workArea: Qt.rect(0, 0, centerLane.width, centerLane.height)
      movementPlane: bar ? null : centerLane
      savedPosition: root.savedPositions?.[hostId] ?? null
      width: Math.min(implicitWidth, centerLane.width)
      height: Math.min(implicitHeight, centerLane.height)
      selected: root.openedFile?.key === pluginKey && root.openedFile?.file === file
      highlightLocation: root.openedFile?.key === pluginKey ? root.highlightLocation : ""
      onActivated: (plugin, path) => root.fileRequested(plugin, path)
      onPositionCommitted: position => root.positionCommitted(hostId, position, workArea)
      onAttemptChanged: root.refreshFeedback(pluginKey)
      onPreviewNoticeChanged: {
        if (visible)
          root.noticeAttempts = Preview.updateNotices(root.noticeAttempts, hostId,
            previewNotice ? {pluginName, file, text: previewNotice} : null);
      }
    }
  }

  Rectangle {
    id: previewFrame
    anchors.fill: parent
    anchors.margins: root.inset
    radius: root.theme.radiusL
    color: root.theme.mSurface
    border.color: root.theme.mOutline
    border.width: root.theme.borderS

    GridLayout {
      anchors.fill: parent
      columns: 3
      rowSpacing: 0
      columnSpacing: 0

      Item {
        objectName: "playgroundTopBar"
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.barMetrics.top.barHeight
        clip: true

        IslandPlacement {
          id: topLane
          edge: "top"
          orderedFrames: root.orderedFrames
          spacing: root.theme.marginS
        }
      }

      Item {
        objectName: "playgroundLeftBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.barMetrics.left.barHeight
        clip: true

        IslandPlacement {
          id: leftLane
          edge: "left"
          orderedFrames: root.orderedFrames
          spacing: root.theme.marginS
        }
      }

      Item {
        id: canvas
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true

        Shape {
          objectName: "playgroundCanvasLight"
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer

          ShapePath {
            strokeWidth: -1
            // Scale the fill ellipse, not the rounded path.
            fillTransform: Qt.matrix4x4(canvas.width * 1.2, 0, 0, canvas.width * 0.2,
              0, canvas.height * 1.4, 0, canvas.height * 0.1,
              0, 0, 1, 0,
              0, 0, 0, 1)
            fillGradient: RadialGradient {
              centerX: 0
              centerY: 0
              focalX: centerX
              focalY: centerY
              centerRadius: 1
              GradientStop { position: 0; color: Qt.tint(Qt.lighter(root.theme.mSurface, 1.4), Qt.alpha(root.theme.mPrimary, 0.15)) }
              GradientStop { position: 0.45; color: Qt.tint(Qt.darker(root.theme.mSurface, 1.45), Qt.alpha(root.theme.mPrimary, 0.12)) }
              GradientStop { position: 1; color: Qt.tint(Qt.darker(root.theme.mSurface, 2), Qt.alpha(root.theme.mPrimary, 0.05)) }
            }
            PathRectangle { width: canvas.width; height: canvas.height; radius: root.theme.radiusM }
          }
        }

        Canvas {
          id: dots
          objectName: "playgroundCanvasDots"
          anchors.fill: parent
          readonly property real uiScale: root.uiScale
          readonly property color dotColor: Qt.alpha(root.theme.mOnSurface, 0.14)

          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()
          onUiScaleChanged: requestPaint()
          onDotColorChanged: requestPaint()
          onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = dotColor;
            ctx.beginPath();
            for (const point of WorkspaceState.dotPoints(width, height, 24 * uiScale)) {
              ctx.moveTo(point.x + uiScale, point.y);
              ctx.arc(point.x, point.y, uiScale, 0, 2 * Math.PI);
            }
            ctx.fill();
          }
        }

        // Reserve the line even when empty. Neither the message length nor
        // its presence participates in the preview lanes' geometry.
        Item {
          id: noticeStrip
          objectName: "playgroundNoticeStrip"
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: noticeFont.height + 2 * root.theme.marginXS

          FontMetrics {
            id: noticeFont
            font: noticeLabel.font
          }

          Text {
            id: noticeLabel
            objectName: "playgroundNoticeLabel"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.theme.marginS
            anchors.verticalCenter: parent.verticalCenter
            text: root.previewNotice
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: root.theme.fontSizeS
          }

          HoverHandler { id: noticeHover }

          Controls.ToolTip {
            id: noticeTooltip
            objectName: "playgroundNoticeTooltip"
            // Open above the entire frame, including its top bar lane.
            parent: previewFrame
            topMargin: -1
            text: noticeLabel.text
            visible: noticeHover.hovered && !!text
            width: Math.min(implicitWidth, previewFrame.width)
            padding: root.theme.marginS
            contentItem: Text {
              text: noticeTooltip.text
              textFormat: Text.PlainText
              wrapMode: Text.Wrap
              color: root.theme.mOnSurface
              font: noticeLabel.font
            }
            background: Rectangle {
              color: root.theme.mSurface
              radius: root.theme.radiusS
              border.color: root.theme.mOutline
              border.width: root.theme.borderS
            }
          }
        }

        Item {
          id: centerLane
          objectName: "playgroundCanvas"
          anchors.top: noticeStrip.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          clip: true

          IslandPlacement {
            id: centerPlacement
            edge: ""
            orderedFrames: root.orderedFrames
            spacing: root.theme.marginS
            canvasMargin: root.theme.marginS
            ringOutset: root.theme.marginXXS + root.theme.borderS
          }
        }
      }

      Item {
        objectName: "playgroundRightBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.barMetrics.right.barHeight
        clip: true

        IslandPlacement {
          id: rightLane
          edge: "right"
          orderedFrames: root.orderedFrames
          spacing: root.theme.marginS
        }
      }

      Item {
        objectName: "playgroundBottomBar"
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.barMetrics.bottom.barHeight
        clip: true

        IslandPlacement {
          id: bottomLane
          edge: "bottom"
          orderedFrames: root.orderedFrames
          spacing: root.theme.marginS
        }
      }

    }
  }
}

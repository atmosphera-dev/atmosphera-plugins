pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../Preview.js" as Preview

Rectangle {
  id: root

  required property var theme
  required property real inset
  required property var tr
  required property var previewEntries
  required property var stagePreview
  required property var previewCurrent
  required property var openedFile
  property var frames: new Map()
  readonly property var previewNotices: Preview.noticeRows(frames)
  readonly property var tickets: new Map()
  readonly property var pending: new Map()
  signal fileRequested(string key, string file)
  signal feedbackReady(string key, var feedback)
  readonly property real uiScale: theme.uiScaleRatio
  readonly property real horizontalBarSize: 31 * uiScale
  readonly property real verticalBarSize: 33 * uiScale

  objectName: "playgroundWorkspace"
  color: theme.mSurfaceVariant

  function lanes() {
    return {top: topLane, bottom: bottomLane, left: leftLane, right: rightLane, "": centerLane};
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
      const item = island.createObject(byEdge[part.edge], {pluginKey: key, pluginName: plugin.name,
        role: part.role, edge: part.edge, file: part.file});
      if (item)
        next.set(id, item);
    }
    for (const item of remaining.values())
      retireFrame(item);
    frames = new Map(frames).set(key, next);
    reindex();
    return next;
  }

  function reindex() {
    const counts = {};
    for (const neighbors of frames.values()) {
      for (const item of neighbors.values()) {
        item.localIndex = counts[item.edge] ?? 0;
        counts[item.edge] = item.localIndex + 1;
      }
    }
    for (const neighbors of frames.values())
      for (const item of neighbors.values())
        item.localCount = counts[item.edge];
  }

  function retireFrame(item) {
    item.release();
    item.visible = false;
    item.destroy();
  }

  function invalidate(key) {
    tickets.delete(key);
    pending.delete(key);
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
    const ticket = {staged: null};
    const liveTickets = tickets;
    liveTickets.set(key, ticket);
    stagePreview(key).then(result => {
      if (!result.ok) {
        if (liveTickets.get(key) === ticket)
          for (const item of current.values())
            item.refuse();
        return;
      }
      const staged = result.value;
      const hold = Preview.retainRevision(() => staged.release().catch(error => console.warn("Playground preview cleanup: " + error)));
      try {
        if (liveTickets.get(key) !== ticket)
          return;
        if (!root.previewCurrent(key, staged)) {
          root.schedule(plugin);
          return;
        }
        ticket.staged = staged;
        for (const item of current.values()) {
          if (staged.admissions[item.role]?.admitted && root.previewEntries(key)[item.role] === item.file)
            item.mount(staged, hold);
          else
            item.refuse(staged.generation);
        }
        root.refreshFeedback(key);
      } finally {
        hold.finish();
      }
    });
  }

  function refreshFeedback(key) {
    const staged = tickets.get(key)?.staged;
    if (!staged)
      return;
    const status = Preview.feedback(staged, Array.from(frames.get(key).values(), item => item.attempt));
    if (status)
      feedbackReady(key, status);
  }

  function remove(key) {
    pending.delete(key);
    tickets.delete(key);
    const old = frames.get(key);
    const remaining = new Map(frames);
    remaining.delete(key);
    frames = remaining;
    if (old)
      for (const item of old.values())
        retireFrame(item);
    reindex();
  }

  function clear() {
    reloadTimer.stop();
    pending.clear();
    for (const key of Array.from(frames.keys()))
      remove(key);
  }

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
      thickness: vertical ? root.verticalBarSize : root.horizontalBarSize
      workArea: Qt.rect(0, 0, canvas.width, canvas.height)
      movementPlane: bar ? null : centerLane
      placement: bar ? null : centerPlacement
      width: Math.min(implicitWidth, canvas.width)
      height: Math.min(implicitHeight, canvas.height)
      selected: root.openedFile?.key === pluginKey && root.openedFile?.file === file
      onActivated: (plugin, path) => root.fileRequested(plugin, path)
      onAttemptChanged: root.refreshFeedback(pluginKey)
    }
  }

  Rectangle {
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
        Layout.preferredHeight: root.horizontalBarSize
        clip: true

        Row {
          id: topLane
          anchors.centerIn: parent
          spacing: root.theme.marginS
        }
      }

      Item {
        objectName: "playgroundLeftBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.verticalBarSize
        clip: true

        Column {
          id: leftLane
          anchors.centerIn: parent
          spacing: root.theme.marginS
        }
      }

      Item {
        id: canvas
        objectName: "playgroundCanvas"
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

        Item {
          id: centerLane
          anchors.fill: parent

          IslandPlacement {
            id: centerPlacement
            spacing: root.theme.marginS
          }
        }
      }

      Item {
        objectName: "playgroundRightBar"
        Layout.fillHeight: true
        Layout.preferredWidth: root.verticalBarSize
        clip: true

        Column {
          id: rightLane
          anchors.centerIn: parent
          spacing: root.theme.marginS
        }
      }

      Item {
        objectName: "playgroundBottomBar"
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.preferredHeight: root.horizontalBarSize
        clip: true

        Row {
          id: bottomLane
          anchors.centerIn: parent
          spacing: root.theme.marginS
        }
      }

      // Notices share a dedicated row, not a view's content box or bar lane.
      ColumnLayout {
        visible: root.previewNotices.length > 0
        Layout.columnSpan: 3
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.leftMargin: root.theme.marginM
        Layout.rightMargin: root.theme.marginM
        Layout.topMargin: root.theme.marginXS
        Layout.bottomMargin: root.theme.marginS
        spacing: root.theme.marginXS

        Repeater {
          model: root.previewNotices
          delegate: Text {
            required property string modelData
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: modelData
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.theme.mOnSurfaceVariant
            font.pixelSize: root.theme.fontSizeS
          }
        }
      }
    }
  }
}

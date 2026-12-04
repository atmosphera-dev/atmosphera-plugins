pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Services.Plugins
import "../Preview.js" as Preview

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
  required property rect workArea
  property real thickness: 0
  property int localIndex: 0
  property int localCount: 1
  property bool selected: false
  readonly property bool bar: role === "barWidget"
  readonly property bool vertical: edge === "left" || edge === "right"
  readonly property string hostId: pluginKey + "/" + role + (edge ? "/" + edge : "")
  readonly property string stateLabel: statusText()
  readonly property real captionHeight: stateLabel && !bar ? caption.implicitHeight + 2 * theme.marginXS : 0
  property var attempt: ({status: "waiting", serving: null, errors: []})

  signal activated(string pluginKey, string file)
  objectName: "playgroundIsland"
  implicitWidth: vertical ? thickness : Math.max(surface.preferredWidth, fallbackWidth())
  implicitHeight: bar && !vertical ? thickness : Math.max(surface.preferredHeight, fallbackHeight()) + captionHeight
  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.name: pluginName + ": " + file
  Accessible.description: stateLabel
  Accessible.onPressAction: root.openFile()
  Keys.onReturnPressed: root.openFile()
  Keys.onSpacePressed: root.openFile()

  function openFile() {
    forceActiveFocus(Qt.OtherFocusReason);
    activated(pluginKey, file);
  }

  function fallbackWidth() {
    return surface.preferredWidth > 0 ? 0 : (bar ? 2 * thickness : 180 * theme.uiScaleRatio);
  }

  function fallbackHeight() {
    return surface.preferredHeight > 0 ? 0 : (bar ? 2 * thickness : 52 * theme.uiScaleRatio);
  }

  function statusText() {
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
    if (surface.status === "loading")
      surface.release();
    attempt = {generation, status: "static-refusal", serving: surface.receipt?.servingRevisionId, errors: []};
  }

  function mount(staged, hold) {
    const request = Preview.requestFor(staged, hostId);
    attempt = {requestId: request.requestId, viewId: surface.viewId, generation: staged.generation, status: "loading",
      serving: attempt.serving, errors: []};
    surface.requestRevision(request, hold.retain());
  }

  function release() {
    surface.release();
  }

  PluginSurfaceHost {
    id: surface
    objectName: "playgroundSurfaceHost"
    anchors.fill: parent
    anchors.bottomMargin: root.captionHeight
    pluginKey: root.pluginKey
    entryPoint: root.role
    hostId: root.hostId
    surfaceOwner: root.surfaceOwner
    // The editor alone owns input. No requestHooks: facade requests are
    // locally refused, never forwarded to a native presentation service.
    enabled: false
    placement: ({id: root.hostId, edge: root.edge, index: root.localIndex})
    hostLayout: root.bar ? ({barPosition: root.edge, barHeight: root.thickness,
      capsuleHeight: root.thickness, barFontSize: root.theme.fontSizeS, availableWidth: root.vertical ? root.workArea.height : root.workArea.width}) : ({})
    context: {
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
    id: caption
    readonly property bool footer: root.bar || !!root.attempt.serving
    visible: !!root.stateLabel
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer ? parent.bottom : undefined
    anchors.verticalCenter: footer ? undefined : parent.verticalCenter
    anchors.margins: root.theme.marginXS
    text: root.vertical ? (root.attempt.serving ? "!" : root.pluginName) : root.stateLabel
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignHCenter
    color: root.theme.mOnSurface
    font.pixelSize: root.theme.fontSizeS
  }

  MouseArea {
    id: input
    anchors.fill: parent
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: event => { if (event.button === Qt.LeftButton) root.openFile(); }
    onWheel: event => { event.accepted = true; }
  }

  Rectangle {
    anchors.fill: parent
    visible: root.selected || root.activeFocus || input.containsMouse
    color: "transparent"
    radius: root.bar ? root.theme.radiusXS : root.theme.radiusL
    border.width: 2 * root.theme.borderS
    border.color: root.theme.mPrimary
  }
}

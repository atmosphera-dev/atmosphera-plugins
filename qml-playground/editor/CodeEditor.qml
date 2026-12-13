pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "SourceMarkers.js" as SourceMarkers
import "Highlight.js" as Highlight
import "CardState.js" as Card
import "ValuePresentation.js" as Values

Flickable {
  id: root

  objectName: "playgroundCodeViewport"

  required property var theme
  property string colourScheme: "rich"
  required property var documentState
  required property var diagnostic
  property var markedLines: []
  property var readPart
  property int inspectionRevision: 0
  property bool inspectionBlocked: false
  // A covering drawer leaves the source viewport intact, but also owns its input.
  property real inspectionCover: 0
  property Component inspectionGlyph
  property var pinnedTarget: null
  property var cardTarget: null
  property var pendingCard: null
  property var cardModel: null
  property var folds: []
  property var visibleMethods: []
  property string copiedKey: ""
  property bool keyboardCard: false
  property var cardAbove: null
  property double lastClosed: -Infinity
  property string lastCloseReason: ""
  property bool enteredCard: false
  property Item diagnosticFocusTarget: null
  property SourceEdit source: null
  readonly property var sources: new Map()
  readonly property bool canUndo: source?.canUndo ?? false
  readonly property bool canRedo: source?.canRedo ?? false
  readonly property font codeFont: lane.codeFont
  property var revisionState: SourceMarkers.noteTextRevision(null, "")
  readonly property int textRevision: revisionState.number
  readonly property var analysisCache: ({})
  readonly property string highlightLocation: valueCard.hovered && !keyboardCard ? cardTarget?.location ?? "" :
    hoverLocation(codeHover.hovered && codeHover.hoveredSource === source, codeHover.point.position)
  property bool ready: false
  signal textEdited(string request, string text)
  signal inspectFileRequested(var link)
  signal valueCopied(string text)
  signal detailsRequested(var target, var folds, bool keyboard, string markedKey)
  signal escapeRequested()
  signal codePressed()
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  flickableDirection: Flickable.VerticalFlick
  // The card has its own scroll body. A press in it must not start or settle
  // a drag on the source viewport (even settling a fractional offset scrolls).
  acceptedButtons: valueCard.hovered ? Qt.NoButton : Qt.LeftButton
  contentWidth: width
  contentHeight: lane.height
  ScrollBar.vertical: ScrollBar {}

  onDocumentStateChanged: if (ready) root.syncSources()
  onSourceChanged: {
    noteTextRevision(source?.text ?? "");
    codeHover.hoveredSource = null;
    closeCard(false, Card.closeReasons.source);
  }
  onContentYChanged: closeCard(true, Card.closeReasons.scroll)
  onInspectionBlockedChanged: if (inspectionBlocked) closeCard(false, Card.closeReasons.blocked)
  onInspectionRevisionChanged: if (cardTarget) Qt.callLater(root.refreshCard)
  onVisibleChanged: if (!visible) closeCard(false, Card.closeReasons.hidden)
  Component.onCompleted: {
    root.ready = true;
    root.syncSources();
  }
  // Shell shutdown can destroy the editor without first hiding the window.
  // Retire the live row delegates while their binding contexts still exist.
  Component.onDestruction: root.closeCard(false, Card.closeReasons.destroyed)

  function syncSources() {
    const previous = root.source;
    const refocus = previous?.activeFocus ?? false;
    const tabs = new Map(root.documentState.tabs.map(tab => [tab.request, tab]));
    for (const [request, edit] of root.sources) {
      const tab = tabs.get(request);
      if (tab?.text !== undefined && (edit.modelText === tab.text || edit.text === tab.text)) {
        edit.modelText = tab.text;
        continue; // A model echo must not reset native Undo.
      }
      root.sources.delete(request);
      edit.parent = null;
      edit.destroy();
    }
    for (const tab of tabs.values()) {
      if (tab.text === undefined || root.sources.has(tab.request))
        continue;
      root.sources.set(tab.request, sourceEdit.createObject(sourceHost, {request: tab.request, fileName: tab.file,
        modelText: tab.text, text: tab.text, readOnly: !!tab.readOnly}) as SourceEdit);
    }
    root.source = root.sources.get(root.documentState.active) ?? null;
    if (refocus && root.source !== previous)
      root.source?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function undo() {
    if (!root.canUndo)
      return;
    root.source.undo();
    root.source?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function redo() {
    if (!root.canRedo)
      return;
    root.source.redo();
    root.source?.forceActiveFocus(Qt.OtherFocusReason);
  }

  function noteTextRevision(text: string): bool {
    const next = SourceMarkers.noteTextRevision(revisionState, text);
    if (next === revisionState)
      return false;
    revisionState = next;
    return true;
  }

  function currentAnalysis(): var {
    return SourceMarkers.analysisFor(analysisCache, revisionState);
  }

  function publishEdit(edit: SourceEdit) {
    if (edit === root.source && root.noteTextRevision(edit.text) && !edit.readOnly) {
      root.closeCard(true, Card.closeReasons.edit);
      root.textEdited(edit.request, revisionState.text);
    }
  }

  function closeCard(restoreFocus, reason) {
    dwellTimer.stop();
    leaveTimer.stop();
    copiedTimer.stop();
    pendingCard = null;
    if (!cardTarget)
      return;
    if (keyboardCard && restoreFocus)
      source?.forceActiveFocus(Qt.OtherFocusReason);
    recordClose(reason);
    cardTarget = null;
    cardModel = null;
    keyboardCard = false;
    folds = [];
    visibleMethods = [];
    copiedKey = "";
    cardAbove = null;
    enteredCard = false;
  }

  function recordClose(reason) {
    const receipt = Card.closed(reason, !!cardModel, Date.now(), lastClosed, lastCloseReason);
    lastClosed = receipt.time;
    lastCloseReason = receipt.reason;
  }

  function refreshCard() {
    const target = cardTarget;
    if (!target || !readPart)
      return;
    const read = readPart(target.key, target.location, target);
    const ownerTarget = target.part.ownerOffset == null ? null : targetAt(target.part.ownerOffset);
    const ownerRead = ownerTarget ? readPart(ownerTarget.key, ownerTarget.location, ownerTarget) : null;
    const model = Values.present(read, target, {folds: root.folds, visibleMethods: root.visibleMethods, ownerTarget, ownerRead});
    if (!model && keyboardCard) {
      closeCard(true, Card.closeReasons.unavailable);
      return;
    }
    if (!model)
      recordClose(Card.closeReasons.unavailable);
    cardModel = model;
  }

  function openCard(target, keyboard) {
    if (!target || inspectionBlocked || overlay.width <= 2 * theme.marginS || !readPart)
      return;
    closeCard(false, Card.closeReasons.otherPart);
    cardTarget = target;
    keyboardCard = keyboard;
    valueCard.resetScroll();
    refreshCard();
    if (cardModel)
      Qt.callLater(root.settleCard);
  }

  function settleCard() {
    if (!cardModel)
      return;
    cardAbove = overlay.placement.above;
    if (keyboardCard)
      valueCard.focusFirst();
  }

  function targetAt(offset: int): var {
    const tab = documentState.tabs.find(tab => tab.request === documentState.active);
    const target = tab && source?.fileName.endsWith(".qml")
      ? Card.targetAt(source.fileName, revisionState.text, offset, currentAnalysis()) : null;
    return target ? Object.assign({key: tab.key, request: tab.request}, target) : null;
  }

  function pointerTarget(position: point): var {
    if (!source || position.x < width - lane.viewportWidth)
      return null;
    const local = source.mapFromItem(overlay, position);
    if (local.y < 0 || local.y >= source.height)
      return null;
    let offset = source.positionAt(local.x, local.y);
    let cell = source.positionToRectangle(offset);
    if (offset > 0 && cell.x > local.x) {
      const previous = source.positionToRectangle(offset - 1);
      if (previous.y === cell.y) {
        --offset;
        cell = previous;
      }
    }
    const next = source.positionToRectangle(offset + 1);
    return cell.y === next.y && local.x >= cell.x && local.x < next.x ? targetAt(offset) : null;
  }

  function followPointer(position: point) {
    if (inspectionBlocked || keyboardCard)
      return;
    const zone = pointerZone(position);
    if (zone) {
      if (zone === "card")
        enteredCard = true;
      leaveTimer.stop();
      return;
    }
    const target = codeHover.hovered ? pointerTarget(position) : null;
    if (Card.samePart(cardTarget, target)) {
      leaveTimer.stop();
      return;
    }
    if (!target) {
      dwellTimer.stop();
      pendingCard = null;
      if (cardTarget && !leaveTimer.running)
        leaveTimer.start();
      return;
    }
    if (cardTarget)
      closeCard(false, Card.closeReasons.otherPart);
    if (!Card.samePart(pendingCard, target) || Card.moved(codeHover.restPosition, position)) {
      pendingCard = target;
      codeHover.restPosition = position;
      dwellTimer.restart();
    }
  }

  function pointerZone(position: point): string {
    if (!cardModel)
      return "";
    if (valueCard.hovered)
      return "card";
    return codeHover.hovered ? Card.pointerZone(overlay.box, overlay.placement, position) : "";
  }

  function expireHover() {
    if (!pointerZone(codeHover.point.position))
      closeCard(true, enteredCard ? Card.closeReasons.leftCard : Card.closeReasons.leftPart);
  }

  function partBox(target, layer: Item): rect {
    if (!target || !source)
      return Qt.rect(0, 0, 0, 0);
    const first = source.positionToRectangle(target.part.start);
    const last = source.positionToRectangle(target.part.end);
    const at = source.mapToItem(layer, first.x, first.y);
    return Qt.rect(at.x, at.y, Math.max(first.width, (last.y === first.y ? last.x : source.width) - first.x), first.height);
  }

  function pinsSource(target): bool {
    const tab = documentState.tabs.find(tab => tab.request === documentState.active);
    return !!target && !target.removed && !!source && !source.readOnly && tab?.key === target.key &&
      tab.file === target.file && revisionState.text === target.text;
  }

  function revealPart(target) {
    if (!pinsSource(target))
      return;
    const box = partBox(target, overlay);
    lane.revealHorizontal(box.x - (width - lane.viewportWidth), box.x + box.width - (width - lane.viewportWidth));
  }

  function focusSource() { source?.forceActiveFocus(Qt.OtherFocusReason); }

  function activateEntry(row) {
    if (row.detailsTarget) {
      detailsRequested(row.detailsTarget, [], keyboardCard, row.memberKey);
      return;
    }
    if (row.kind === "more") {
      detailsRequested(cardTarget, folds, keyboardCard, "");
      return;
    }
    if (row.link) {
      const link = row.link;
      root.closeCard(true, Card.closeReasons.link);
      root.inspectFileRequested(link);
      return;
    }
    if (row.fold && row.kind !== "method") {
      setFold(row.key, !row.open);
      return;
    }
    if (row.copy != null) {
      valueCopied(row.copy);
      copiedKey = row.key;
      valueCard.Accessible.announce("Copied");
      copiedTimer.restart();
    }
  }

  function setFold(key, open) {
    folds = Card.toggleFold(folds, key, open);
    refreshCard();
  }

  function refreshVisibleMethods(keys) {
    if (keys.length === visibleMethods.length && keys.every((key, i) => key === visibleMethods[i]))
      return;
    visibleMethods = keys;
    if (cardTarget)
      Qt.callLater(root.refreshCard);
  }

  function jumpToLine(line: int): bool {
    const source = root.source;
    if (!root.visible || !source)
      return false;
    const offset = currentAnalysis().lineOffset(line);
    if (offset < 0)
      return false;

    source.cursorPosition = offset;
    source.forceActiveFocus(Qt.OtherFocusReason);
    const lineBox = source.positionToRectangle(offset);
    const lineTop = source.mapToItem(root.contentItem, 0, lineBox.y).y;
    const lineBottom = lineTop + lineBox.height;
    const targetY = Math.min(lineTop, Math.max(root.contentY, lineBottom - root.height));
    root.contentY = Math.max(root.originY, Math.min(targetY, root.originY + root.contentHeight - root.height));
    lane.resetHorizontalPosition();
    return true;
  }

  function hoverLocation(hovering: bool, position: point): string {
    const source = root.source;
    if (!hovering || !root.visible || !source?.fileName.endsWith(".qml") || !root.contains(position) || position.x < root.width - lane.viewportWidth)
      return "";

    const y = source.mapFromItem(root.contentItem, 0, position.y + root.contentY).y;
    if (y < 0 || y >= source.height)
      return "";

    const offset = source.positionAt(0, y);
    const analysis = currentAnalysis();
    const declaration = SourceMarkers.declarationAt(revisionState.text, analysis.positionAt(offset).line, analysis.declarations);
    return declaration ? `${source.fileName}:${declaration.line}` : "";
  }

  // Flickable's implicit children are in its scrolling contentItem. Track
  // hover in the fixed viewport so hoverLocation applies the scroll offset once.
  Item {
    id: overlay
    parent: root
    anchors.fill: parent
    anchors.rightMargin: root.inspectionCover
    z: 2
    readonly property rect box: root.partBox(root.cardTarget, overlay)
    readonly property var placement: Card.placement(box, width, height, valueCard.implicitWidth,
      valueCard.naturalHeight, root.theme.marginS, root.theme.marginXS, 2 * root.theme.marginM, root.cardAbove)
    HoverHandler {
      id: codeHover

      property SourceEdit hoveredSource: null
      property point lastPosition
      property point restPosition
      enabled: root.Window.active

      function trackPointer(entered: bool) {
        const position = codeHover.point.position;
        // A stationary pointer must not pick up the new tab's source even
        // when Qt refreshes hover as a result of the layout change.
        if (entered || position.x !== lastPosition.x || position.y !== lastPosition.y) {
          hoveredSource = hovered ? root.source : null;
          root.followPointer(position);
        }
        lastPosition = position;
      }

      onHoveredChanged: codeHover.trackPointer(true)
      onPointChanged: codeHover.trackPointer(false)
      onEnabledChanged: if (!enabled) root.closeCard(false, Card.closeReasons.focus)
    }

    ValueCard {
      id: valueCard
      x: overlay.placement.x
      y: overlay.placement.y
      width: overlay.placement.width
      height: overlay.placement.height
      theme: root.theme
      codeFont: lane.codeFont
      model: root.cardModel
      keyboard: root.keyboardCard
      glyph: root.inspectionGlyph
      copiedKey: root.copiedKey
      onActivated: row => root.activateEntry(row)
      onFoldRequested: (key, open) => root.setFold(key, open)
      onEscapeRequested: root.closeCard(true, Card.closeReasons.key)
      onMethodsInView: keys => root.refreshVisibleMethods(keys)
      onHoveredChanged: root.followPointer(codeHover.point.position)
    }
  }

  Timer { id: dwellTimer; interval: Card.dwell; onTriggered: root.openCard(root.pendingCard, false) }
  Timer { id: leaveTimer; interval: Card.leave; onTriggered: root.expireHover() }
  Timer { id: copiedTimer; interval: Card.copied; onTriggered: root.copiedKey = "" }
  Timer { interval: Card.refresh; repeat: true; running: !!root.cardTarget; onTriggered: root.refreshCard() }

  SourceLane {
    id: lane
    width: root.width
    height: Math.max(implicitHeight, root.height)
    theme: root.theme
    sourceItem: root.source
    lineCount: root.source?.lineCount ?? 0
    markedLines: root.markedLines
    verticalPadding: root.theme.marginL
    scrollBarHost: root
    onHorizontalPositionChanged: root.closeCard(true, Card.closeReasons.scroll)

    Rectangle {
      readonly property rect box: visible ? root.partBox(root.pinnedTarget, parent) : Qt.rect(0, 0, 0, 0)
      objectName: "playgroundPinnedValue"
      visible: root.pinsSource(root.pinnedTarget)
      x: box.x
      y: box.y
      width: box.width
      height: box.height
      radius: root.theme.radiusXXS
      color: Qt.alpha(root.theme.mPrimary, 0.14)
      border.color: root.theme.mPrimary
      border.width: root.theme.borderS
    }

    Rectangle {
      id: cardMark
      readonly property rect box: root.partBox(root.cardTarget, parent)
      visible: !!root.cardModel
      x: box.x
      y: box.y
      width: box.width
      height: box.height
      radius: root.theme.radiusXXS
      color: Qt.alpha(root.theme.mPrimary, 0.22)
    }

    Rectangle {
      readonly property int offset: root.source && root.diagnostic ? root.currentAnalysis().lineOffset(root.diagnostic.line) : -1
      readonly property rect lineBox: offset < 0 ? Qt.rect(0, 0, 0, 0) : root.source.positionToRectangle(offset)
      objectName: "playgroundErrorLine"
      visible: offset >= 0
      y: lineBox.y
      width: Math.max(root.source?.width ?? 0, lane.viewportWidth)
      height: lineBox.height
      color: Qt.alpha(root.theme.mError, 0.12)
    }

    Item {
      id: sourceHost
      width: root.source?.width ?? 0
      height: root.source?.height ?? 0

      CodeColours {
        anchors.fill: parent
        source: root.source
        mode: root.source?.paintMode ?? ""
        theme: root.theme
        colourScheme: root.colourScheme
        viewportTop: root.contentY - lane.y - lane.verticalPadding
        viewportHeight: root.height
      }
    }
  }

  component SourceEdit: TextEdit {
    required property string request
    required property string fileName
    required property string modelText
    readonly property string paintMode: Highlight.modeFor(fileName)
  }

  Component {
    id: sourceEdit

    SourceEdit {
      id: edit
      objectName: root.source === edit ? "playgroundCodeText" : ""
      visible: root.source === edit
      selectByMouse: true
      persistentSelection: root.keyboardCard
      activeFocusOnTab: true
      // TextEdit handles Tab itself unless the visible diagnostic owns this step.
      KeyNavigation.priority: KeyNavigation.BeforeItem
      KeyNavigation.tab: root.diagnosticFocusTarget
      textFormat: TextEdit.PlainText
      wrapMode: TextEdit.NoWrap
      font: lane.codeFont
      color: paintMode ? "transparent" : root.theme.mOnSurface
      selectionColor: root.theme.mPrimary
      selectedTextColor: root.theme.mOnPrimary
      cursorDelegate: Rectangle {
        width: 1
        color: root.theme.mOnSurface
      }
      TapHandler {
        onPressedChanged: if (pressed) {
          root.closeCard(true, Card.closeReasons.press);
          root.codePressed();
        }
      }
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: event => {
        if (event.key === Qt.Key_I && event.modifiers === Qt.ControlModifier) {
          root.openCard(root.targetAt(edit.cursorPosition), true);
          event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
          if (root.cardTarget) root.closeCard(true, Card.closeReasons.key);
          else root.escapeRequested();
          event.accepted = true;
        } else {
          root.closeCard(true, Card.closeReasons.key);
        }
      }
      onTextChanged: root.publishEdit(edit)
    }
  }
}

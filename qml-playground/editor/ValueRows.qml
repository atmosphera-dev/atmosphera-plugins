pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "CardState.js" as State

Column {
  id: root
  required property var theme
  required property font codeFont
  required property var rows
  property Component glyph
  property bool stackedLinks: false
  property real viewTop: 0
  property real viewHeight: 0
  property bool keyboard: false
  property bool nativeTabOrder: false
  property Component filterControl
  readonly property int filterIndex: filterControl ? rows.findIndex(row => row.kind === "filter") : -1
  property string copiedKey: ""
  property string markedKey: ""
  signal activated(var row)
  signal foldRequested(string key, bool open)
  signal revealRequested(real y, real height)
  signal escapeRequested()
  signal methodsInView(var keys)

  spacing: theme.marginXXS
  onViewTopChanged: Qt.callLater(root.reportVisibility)
  onViewHeightChanged: Qt.callLater(root.reportVisibility)
  onHeightChanged: Qt.callLater(root.reportVisibility)
  onRowsChanged: Qt.callLater(root.reportVisibility)

  function reportVisibility() {
    const keys = [];
    for (let i = 0; i < rows.length; ++i) {
      const item = rowAt(i);
      if (item?.row.runnable && item.inViewport)
        keys.push(item.row.key);
    }
    root.methodsInView(keys);
  }

  function rowAt(index): RowLoader {
    if (filterIndex < 0 || index < filterIndex)
      return beforeFilter.itemAt(index) as RowLoader;
    if (index === filterIndex)
      return null;
    return afterFilter.itemAt(index - filterIndex - 1) as RowLoader;
  }

  function focusRow(index) {
    const item = rowAt(index);
    if (!item)
      return;
    revealItem(item);
    item.control?.forceActiveFocus(Qt.TabFocusReason);
  }

  function revealItem(item: RowLoader) {
    root.revealRequested(item.y, item.height);
  }

  function revealRow(key: string) {
    forceLayout();
    const index = rows.findIndex(row => row.key === key);
    const item = index < 0 ? null : rowAt(index);
    if (item)
      revealItem(item);
  }

  function restoreFoldFocus(key, expectedFocus) {
    if (!visible || root.Window.window?.activeFocusItem !== expectedFocus)
      return;
    const index = rows.findIndex(row => row.key === key);
    if (index >= 0 && !rowAt(index)?.control?.activeFocus)
      focusRow(index);
  }

  function whileFolding(index, notify) {
    const row = rows[index];
    const key = row?.fold && rowAt(index)?.control?.activeFocus ? row.key : "";
    notify();
    // Count changes can recreate every delegate. A new interaction before
    // deferred restoration takes precedence over the old row's focus.
    if (key)
      Qt.callLater(root.restoreFoldFocus, key, root.Window.window?.activeFocusItem);
  }

  function copyName(row) {
    root.activated({key: row.key, copy: row.copyName});
  }

  function activateRow(row, index) {
    if (row.copy == null && !row.fold && !row.link && !row.detailsTarget && row.copyName != null)
      root.copyName(row);
    else
      root.whileFolding(index, () => root.activated(row));
  }

  function handleKey(event, index) {
    const row = root.rows[index];
    const key = event.key;
    if (nativeTabOrder && (key === Qt.Key_Tab || key === Qt.Key_Backtab))
      return;
    if (State.isModifierKey(key))
      return;
    switch (key) {
    case Qt.Key_Tab:
    case Qt.Key_Backtab:
    case Qt.Key_Up:
    case Qt.Key_Down:
      root.focusRow(State.stepRow(root.rows, index, key === Qt.Key_Up || key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1));
      break;
    case Qt.Key_Left:
      if (row.open)
        root.whileFolding(index, () => root.foldRequested(row.key, false));
      else
        root.focusRow(State.parentRow(root.rows, index));
      break;
    case Qt.Key_Right:
      if (row.fold && !row.open)
        root.whileFolding(index, () => root.foldRequested(row.key, true));
      break;
    case Qt.Key_C:
      if ((event.modifiers & Qt.ControlModifier) && row.copy != null)
        root.activated(row);
      else if (nativeTabOrder)
        return;
      else
        root.escapeRequested();
      break;
    case Qt.Key_Return:
    case Qt.Key_Enter:
      if (row.copyName != null && (event.modifiers & Qt.ShiftModifier)) {
        root.copyName(row);
        break;
      }
      // Fall through to primary activation.
    case Qt.Key_Space:
      root.activateRow(row, index);
      break;
    default:
      if (nativeTabOrder && key !== Qt.Key_Escape)
        return;
      root.escapeRequested();
    }
    event.accepted = true;
  }

  FontMetrics { id: uiFont }

  Repeater {
    id: beforeFilter
    model: root.filterIndex < 0 ? root.rows.length : root.filterIndex
    delegate: RowLoader {
      required property int index
      rowIndex: index
    }
  }

  // Editing this control changes the result count, not the control's lifetime.
  Loader {
    width: root.width
    active: root.filterIndex >= 0
    visible: active
    sourceComponent: root.filterControl
  }

  Repeater {
    id: afterFilter
    model: root.filterIndex < 0 ? 0 : root.rows.length - root.filterIndex - 1
    delegate: RowLoader {
      required property int index
      rowIndex: root.filterIndex + 1 + index
    }
  }

  component RowLoader: Loader {
      id: entry
      required property int rowIndex
      readonly property var row: root.rows[rowIndex] ?? {}
      readonly property bool inViewport: !!visible && y < root.viewTop + root.viewHeight && y + height > root.viewTop
      readonly property bool isControl: ["where", "value", "stored", "member", "method", "more"].includes(row.kind)
      readonly property ValueEntry control: isControl ? (item as ValueEntry) : null
      width: root.width
      sourceComponent: isControl ? controlComponent : row.kind === "heading" ? headingComponent : textComponent
      onInViewportChanged: Qt.callLater(root.reportVisibility)

      Component {
        id: controlComponent
        ValueEntry {
          theme: root.theme
          codeFont: root.codeFont
          row: entry.row
          glyph: root.glyph
          inViewport: entry.inViewport
          stackedLinks: root.stackedLinks
          copied: root.copiedKey !== "" && root.copiedKey === row.key
          marked: root.markedKey !== "" && root.markedKey === row.key
          onClicked: if (actionable) root.activateRow(row, entry.rowIndex)
          onNameCopyRequested: root.copyName(row)
          onFoldRequested: open => root.whileFolding(entry.rowIndex, () => root.foldRequested(row.key, open))
          Keys.priority: Keys.BeforeItem
          Keys.onPressed: event => { if (root.keyboard) root.handleKey(event, entry.rowIndex); }
        }
      }

      Component {
        id: headingComponent
        ColumnLayout {
          spacing: root.theme.marginS
          Item { Layout.preferredHeight: root.theme.marginXS }
          Rectangle { Layout.fillWidth: true; Layout.preferredHeight: root.theme.borderS; color: root.theme.mOutline }
          RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: root.theme.marginM
            Layout.rightMargin: root.theme.marginM
            Text {
              Layout.fillWidth: true
              text: entry.row.name ?? ""
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.theme.mOnSurfaceVariant
              font.pointSize: root.theme.fontSizeXS
              font.weight: Font.DemiBold
              Accessible.role: Accessible.Heading
              Accessible.name: entry.row.count ? text + ", " + entry.row.count : text
              Accessible.description: root.rows[entry.rowIndex + 1]?.kind === "empty" ? root.rows[entry.rowIndex + 1].text : ""
            }
            Text {
              visible: text !== ""
              text: entry.row.count ?? ""
              color: root.theme.mOnSurfaceVariant
              font.pointSize: root.theme.fontSizeXS
            }
          }
          Text {
            visible: text !== ""
            Layout.fillWidth: true
            Layout.maximumWidth: 440 * root.theme.uiScaleRatio
            Layout.leftMargin: root.theme.marginM
            Layout.rightMargin: root.theme.marginM
            text: entry.row.note ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.theme.mOnSurfaceVariant
            font.pointSize: root.theme.fontSizeXS
          }
        }
      }

      Component {
        id: textComponent
        RowLayout {
          spacing: root.theme.marginS
          ValueGlyph {
            visible: !!entry.row.icon
            Layout.alignment: Qt.AlignTop
            Layout.leftMargin: root.theme.marginM + (entry.row.depth ?? 0) * root.theme.marginXL
            Layout.topMargin: root.theme.marginXS
            icon: entry.row.icon ?? ""
            Component.onCompleted: mount(root.glyph)
            pointSize: 16 * root.theme.uiScaleRatio
            color: entry.row.icon === "alert-triangle" ? root.theme.mError : root.theme.mOnSurfaceVariant
          }
          Text {
            readonly property bool sample: entry.row.kind === "sample"
            readonly property bool indent: entry.row.kind === "empty"
            Layout.fillWidth: true
            Layout.maximumWidth: (root.stackedLinks ? Infinity : entry.row.kind === "note" ? 360 : 440) * root.theme.uiScaleRatio
            Layout.leftMargin: entry.row.icon ? 0 : root.theme.marginM + (indent ? 18 * root.theme.uiScaleRatio : 0)
            Layout.rightMargin: root.theme.marginM
            Layout.topMargin: root.theme.marginXS
            Layout.bottomMargin: root.theme.marginXS
            text: entry.row.text ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: sample || entry.row.kind === "summary" ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
            font.family: sample && entry.row.family ? entry.row.family : uiFont.font.family
            font.italic: sample && entry.row.italic === true
            font.weight: sample ? entry.row.weight ?? Font.Normal : Font.Normal
            font.pointSize: sample ? Math.min(entry.row.pointSize > 0 ? entry.row.pointSize : entry.row.pixelSize * 0.75, 2 * root.theme.fontSizeXL) : root.theme.fontSizeS
            Accessible.role: Accessible.StaticText
            Accessible.name: text
          }
        }
      }
  }
}

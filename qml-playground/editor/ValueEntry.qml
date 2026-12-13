pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "CardState.js" as State
import "SyntaxHighlighting.js" as SyntaxHighlighting

Button {
  id: root
  required property var theme
  required property font codeFont
  required property var row
  property Component glyph
  property bool copied: false
  property bool inViewport: true
  property bool stackedLinks: false
  property bool marked: false
  readonly property bool actionable: State.actionable(row)
  readonly property bool valueActionable: State.actionable(row, false)
  readonly property bool where: row.kind === "where"
  readonly property bool partOf: !!row.detailsTarget
  readonly property bool value: row.kind === "value"
  readonly property bool method: row.kind === "method"
  readonly property bool more: row.kind === "more"
  readonly property bool stored: row.kind === "stored"
  readonly property bool member: row.kind === "member"
  readonly property bool highlight: marked || valueActionable && (hovered || down) && !nameArea.containsMouse && !nameArea.pressed
  readonly property bool fullCall: method && (highlight || visualFocus)
  readonly property color fg: highlight ? theme.mOnHover : theme.mOnSurface
  readonly property color alt: highlight ? theme.mOnHover : theme.mOnSurfaceVariant
  readonly property color accent: highlight ? theme.mOnHover : theme.mPrimary
  readonly property real unit: theme.uiScaleRatio
  readonly property real pitch: 18 * unit + 2 * theme.marginXS
  readonly property real iconSlot: stored ? pitch : Math.max(value || where ? theme.baseWidgetSize : pitch,
    height - (stackedLinks && where ? 2 * theme.marginXS : 0))
  readonly property string iconName: more ? "layout-sidebar-right" : row.link ? "external-link" : copied ? "check" : row.copy != null ? "copy" : ""

  objectName: row.kind === "more" ? "playgroundValueShowAll" : row.name ? "playgroundValue-" + row.name : "playgroundValueCopy"
  hoverEnabled: actionable
  focusPolicy: actionable ? Qt.TabFocus : Qt.NoFocus
  leftPadding: theme.marginM + (row.depth ?? 0) * theme.marginXL
  rightPadding: 0
  topPadding: theme.marginXS
  bottomPadding: theme.marginXS
  implicitHeight: Math.max(value || where ? theme.baseWidgetSize : pitch, body.implicitHeight + topPadding + bottomPadding)
  Accessible.role: row.fold && !method ? Accessible.TreeItem : row.link || partOf ? Accessible.Link : actionable ? Accessible.Button : Accessible.StaticText
  Accessible.expandable: !!row.fold
  Accessible.expanded: !!row.open
  Accessible.name: accessibleLabel(row)
  Accessible.description: method ? (row.arrow ? "method, gives " + row.text : "method") : stored ? (row.note ?? "") : (row.aside ?? "")
  Accessible.onPressAction: if (actionable) clicked()

  function accessibleLabel(entry) {
    if (entry.detailsTarget)
      return [entry.name, entry.text, entry.type, entry.aside].join(", ");
    if (entry.link)
      return "Open " + entry.link.file + (entry.link.line ? " at line " + entry.link.line : "") + (entry.link.readOnly ? ", read-only" : "");
    if (entry.kind === "more")
      return "Show all " + entry.count + " " + entry.group + " in the side panel";
    if (entry.kind === "stored")
      return "Copy " + entry.copy + ", stored inside";
    const fields = entry.kind === "method" ? [entry.copy] : [entry.name, entry.text, entry.type, entry.kind === "value" && entry.aside !== "current" ? entry.aside : ""];
    if (entry.copyName != null)
      fields.push("name " + entry.copyName);
    return (entry.copy != null ? "Copy " : "") + fields.filter(Boolean).join(", ");
  }

  function syntaxColor(syntax) {
    if (root.highlight)
      return root.fg;
    const dark = SyntaxHighlighting.isDarkBackground(root.theme.mSurface);
    switch (syntax) {
    case "number": case "int": return dark ? "#f67400" : "#855900";
    case "color": case "url": case "string": return dark ? "#f44f4f" : "#bf0303";
    case "enum": return dark ? "#27ae60" : "#006e28";
    case "boolean": return root.fg;
    default: return root.alt;
    }
  }

  background: Rectangle {
    radius: root.theme.radiusXS
    color: root.highlight ? root.theme.mHover : "transparent"
    border.width: root.visualFocus && root.inViewport ? root.theme.borderS : 0
    border.color: root.theme.mPrimary
  }

  contentItem: RowLayout {
    id: body
    spacing: 0

    Item {
      visible: root.method || root.member || root.stored || root.more
      implicitWidth: 16 * root.unit + (root.more ? root.theme.marginS : root.theme.marginXXS)
      implicitHeight: 16 * root.unit
      ValueGlyph {
        visible: root.more || !!root.row.fold
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        icon: root.more ? root.iconName : root.row.open ? "chevron-down" : "chevron-right"
        Component.onCompleted: mount(root.glyph)
        pointSize: 16 * root.unit
        color: root.more ? root.accent : root.alt
      }
      TapHandler {
        enabled: root.method && !!root.row.fold
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.foldRequested(!root.row.open)
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: 0

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXXS

        Text {
          id: rowName
          objectName: root.member ? "playgroundMemberName" : ""
          visible: root.where || root.stored || root.method || root.member
          readonly property bool fullName: nameArea.containsMouse || nameArea.pressed
          readonly property bool expandedName: fullName || root.fullCall
          Layout.fillWidth: expandedName
          Layout.preferredWidth: root.where && !root.stackedLinks ? 84 * root.unit : root.stored ? 92 * root.unit : Math.ceil(implicitWidth)
          Layout.maximumWidth: expandedName ? Math.ceil(implicitWidth) : root.method || root.member ? Math.ceil(185 * root.unit) : Infinity
          readonly property int nameStart: root.fullCall ? text.lastIndexOf("(") - (root.row.name ?? "").length : fullName ? text.lastIndexOf(root.row.name) : 0
          readonly property int matchStart: nameStart + (root.row.match?.start ?? 0)
          text: root.fullCall ? root.row.copy : fullName ? root.row.copyName
            : (root.row.name ?? "") + (root.member ? ":" : root.where && root.stackedLinks && root.row.link?.readOnly ? "  read-only" : "")
          textFormat: Text.PlainText
          elide: Text.ElideMiddle
          font.family: root.where || root.stored ? root.font.family : root.codeFont.family
          font.pointSize: root.where && root.stackedLinks ? root.theme.fontSizeXS : root.theme.fontSizeS
          color: fullName ? root.theme.mOnHover : root.where || root.stored ? root.alt : root.fg

          Rectangle {
            anchors.fill: parent
            z: -2
            visible: rowName.fullName
            radius: root.theme.radiusXS
            color: root.theme.mHover
          }

          FontMetrics { id: nameMetrics; font: rowName.font }
          Rectangle {
            z: -1
            visible: !!root.row.match && rowName.nameStart >= 0 && !rowName.truncated
            x: nameMetrics.advanceWidth(rowName.text.slice(0, rowName.matchStart))
            width: nameMetrics.advanceWidth(rowName.text.slice(rowName.matchStart, rowName.matchStart + (root.row.match?.length ?? 0)))
            height: rowName.height
            radius: root.theme.radiusXXS
            color: Qt.alpha(root.theme.mPrimary, 0.30)
          }

          MouseArea {
            id: nameArea
            anchors.fill: parent
            enabled: root.row.copyName != null
            hoverEnabled: enabled
            onClicked: root.nameCopyRequested()
          }
        }

        Text {
          visible: root.method && !root.fullCall
          Layout.maximumWidth: 120 * root.unit
          text: root.row.params ?? ""
          textFormat: Text.PlainText
          elide: Text.ElideRight
          font.family: root.codeFont.family
          font.pointSize: root.theme.fontSizeS
          color: root.alt
        }

        ValueSwatch {
          visible: !!root.row.swatch
          sample: root.row.swatch || "transparent"
          theme: root.theme
          small: !root.value
          Layout.leftMargin: root.value ? 0 : root.theme.marginXS
          Layout.rightMargin: root.theme.marginS
        }

        Text {
          visible: root.row.arrow === true
          text: "\u2192"
          font.family: root.codeFont.family
          font.pointSize: root.theme.fontSizeS
          color: root.alt
        }

        Text {
          objectName: root.member ? "playgroundMemberValue" : ""
          visible: (!root.where || !root.stackedLinks) && text !== ""
          Layout.fillWidth: true
          Layout.preferredWidth: rowName.expandedName ? 0 : -1
          Layout.maximumWidth: root.partOf ? implicitWidth : Infinity
          text: root.row.text ?? ""
          textFormat: Text.PlainText
          font: root.value ? root.codeFont : Qt.font({
            family: root.more || root.where && !root.row.link && !root.partOf || root.method && !root.row.arrow || !root.valueActionable && !root.where
              ? root.font.family : root.codeFont.family,
            pointSize: root.method && !root.row.arrow ? root.theme.fontSizeXS : root.theme.fontSizeS,
            bold: root.row.syntax === "boolean"
          })
          color: root.more || root.row.link ? root.accent : root.row.syntax ? root.syntaxColor(root.row.syntax) :
            root.value && !root.row.alternate || root.where || root.stored ? root.fg : root.alt
          wrapMode: !rowName.expandedName && (root.value || root.member || root.method && root.row.arrow) ? Text.Wrap : Text.NoWrap
          elide: root.where ? Text.ElideMiddle : Text.ElideRight
        }

        ValueTypePill {
          theme: root.theme
          codeFont: root.codeFont
          typeName: root.partOf ? root.row.type : ""
          note: ""
        }

        Item { visible: root.partOf; Layout.fillWidth: true }

        Text {
          visible: !root.stackedLinks && !!root.row.link?.readOnly
          text: "read-only"
          font.pointSize: root.theme.fontSizeXS
          color: root.alt
        }
      }

      Text {
        objectName: root.stored ? "playgroundStoredNote" : ""
        visible: root.where && root.stackedLinks || root.stored && text !== ""
        Layout.fillWidth: true
        Layout.leftMargin: root.stored ? 92 * root.unit : 0
        text: (root.where ? root.row.text : root.row.note) ?? ""
        textFormat: Text.PlainText
        wrapMode: root.stored ? Text.Wrap : Text.NoWrap
        elide: root.stored ? Text.ElideNone : Text.ElideMiddle
        font.family: root.where && root.row.link ? root.codeFont.family : root.font.family
        font.pointSize: root.stored ? root.theme.fontSizeXS : root.theme.fontSizeS
        color: root.where && root.row.link ? root.accent : root.alt
      }
    }

    Text {
      visible: text !== ""
      Layout.leftMargin: root.theme.marginS
      Layout.rightMargin: root.partOf ? root.theme.marginM : 0
      text: root.copied ? "Copied" : root.partOf || root.value ? root.row.aside ?? "" : root.row.resultType || root.row.type || ""
      textFormat: Text.PlainText
      font.family: root.copied || root.partOf || root.value ? root.font.family : root.codeFont.family
      font.pointSize: root.partOf ? root.theme.fontSizeS : root.theme.fontSizeXS
      font.weight: root.copied ? Font.DemiBold : Font.Normal
      color: root.partOf ? root.accent : root.copied ? root.fg : root.alt
    }

    Item {
      visible: !root.more && !root.partOf
      Layout.preferredWidth: root.iconSlot
      Layout.preferredHeight: root.value || root.where ? root.theme.baseWidgetSize : root.pitch
      ValueGlyph {
        visible: root.iconName !== ""
        anchors.centerIn: parent
        icon: root.iconName
        Component.onCompleted: mount(root.glyph)
        pointSize: (root.value || root.where ? 16 : 14) * root.unit
        color: root.alt
      }
    }
  }

  signal foldRequested(bool open)
  signal nameCopyRequested()
}

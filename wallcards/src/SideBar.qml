import QtQuick
import qs.Widgets

Rectangle {
  property var theme
  id: sideBar

  property bool expanded: false
  property bool hideHelp: true

  color: Qt.alpha(sideBar.theme.mSurface, 0.9)
  radius: sideBar.theme.radiusS
  width: expanded ? shortcutColumn.width + sideBar.theme.margin2L : !hideHelp ? collapsedColumn.width + sideBar.theme.margin2L : 0
  height: expanded ? shortcutColumn.height + sideBar.theme.margin2L : !hideHelp ? collapsedColumn.height + sideBar.theme.margin2L : 0

  Behavior on width {
    NumberAnimation {
      duration: 150
      easing.type: Easing.OutCubic
    }
  }
  Behavior on height {
    NumberAnimation {
      duration: 150
      easing.type: Easing.OutCubic
    }
  }

  clip: true

  Column {
    id: collapsedColumn

    anchors.centerIn: parent
    spacing: sideBar.theme.marginS
    visible: !sideBar.expanded && !sideBar.hideHelp

    ShortcutHint {
      theme: sideBar.theme
      keys: "?"
      label: root.pluginApi?.tr("shortcuts.label.help-title")
    }
  }

  Column {
    id: shortcutColumn

    anchors.centerIn: parent
    spacing: sideBar.theme.marginXS
    visible: sideBar.expanded

    // Navigation
    NText {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.35)
      font.bold: true
      font.pointSize: sideBar.theme.fontSizeXXS
      text: root.pluginApi?.tr("shortcuts.header.navigation")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "J / K"
      label: root.pluginApi?.tr("shortcuts.label.navigate")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "H / L"
      label: root.pluginApi?.tr("shortcuts.label.jump")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "R"
      label: root.pluginApi?.tr("shortcuts.label.shuffle")
    }

    // Separator
    Rectangle {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.1)
      height: 1
      width: shortcutColumn.width
    }

    // Actions
    NText {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.35)
      font.bold: true
      font.pointSize: sideBar.theme.fontSizeXXS
      text: root.pluginApi?.tr("shortcuts.header.actions")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "ENTER"
      label: root.pluginApi?.tr("shortcuts.label.apply-quit")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "SPACE"
      label: root.pluginApi?.tr("shortcuts.label.apply")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "ESC / Q"
      label: root.pluginApi?.tr("shortcuts.label.quit")
    }

    // Separator
    Rectangle {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.1)
      height: 1
      width: shortcutColumn.width
    }

    // Filters
    NText {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.35)
      font.bold: true
      font.pointSize: sideBar.theme.fontSizeXXS
      text: root.pluginApi?.tr("shortcuts.header.filters")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "A"
      label: root.pluginApi?.tr("shortcuts.label.filter-all")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "I"
      label: root.pluginApi?.tr("shortcuts.label.filter-images")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "V"
      label: root.pluginApi?.tr("shortcuts.label.filter-videos")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "F"
      label: root.pluginApi?.tr("shortcuts.label.filter-colors")
    }

    // Separator
    Rectangle {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.1)
      height: 1
      width: shortcutColumn.width
    }

    // View
    NText {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.35)
      font.bold: true
      font.pointSize: sideBar.theme.fontSizeXXS
      text: root.pluginApi?.tr("shortcuts.header.view")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "T"
      label: root.pluginApi?.tr("shortcuts.label.top-bar")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "P"
      label: root.pluginApi?.tr("shortcuts.label.live-preview")
    }

    // Separator
    Rectangle {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.1)
      height: 1
      width: shortcutColumn.width
    }

    // Layout
    NText {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.35)
      font.bold: true
      font.pointSize: sideBar.theme.fontSizeXXS
      text: root.pluginApi?.tr("shortcuts.header.layout")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "SHIFT + H / L"
      label: root.pluginApi?.tr("shortcuts.label.center-height")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "SHIFT + J / K"
      label: root.pluginApi?.tr("shortcuts.label.center-width")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "SHIFT + N / P"
      label: root.pluginApi?.tr("shortcuts.label.cards-shown")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "CTRL + J / K"
      label: root.pluginApi?.tr("shortcuts.label.cards-spacing")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "CTRL + H / L"
      label: root.pluginApi?.tr("shortcuts.label.cards-width")
    }

    // Separator
    Rectangle {
      color: Qt.alpha(sideBar.theme.mOnSurface, 0.1)
      height: 1
      width: shortcutColumn.width
    }

    ShortcutHint {
      theme: sideBar.theme
      keys: "CTRL + S"
      label: root.pluginApi?.tr("shortcuts.label.save")
    }
    ShortcutHint {
      theme: sideBar.theme
      keys: "?"
      label: root.pluginApi?.tr("shortcuts.label.hide")
    }
  }
}

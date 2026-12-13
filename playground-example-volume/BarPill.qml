// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Widgets

Item {
  property var theme
  id: root

  required property ShellScreen screen

  // Optional for plugins that still use the screen-based defaults.
  property var barLayout: null
  property var tooltipApi: null

  property string icon: ""
  property string iconPosition: ""
  property string text: ""
  property string suffix: ""
  property var tooltipText
  property bool autoHide: false
  property bool forceOpen: false
  property bool forceClose: false
  property bool oppositeDirection: false
  property bool hovered: false
  property bool rotateText: false
  property color customBackgroundColor: "transparent"
  property color customTextIconColor: "transparent"
  property color customIconColor: "transparent"
  property color customTextColor: "transparent"

  readonly property string barPosition: barLayout?.barPosition ?? "top"
  readonly property bool isVerticalBar: barLayout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property Item pillItem: pillLoader.item as Item
  readonly property BarPillVertical verticalItem: isVerticalBar ? pillLoader.item as BarPillVertical : null
  readonly property BarPillHorizontal horizontalItem: isVerticalBar ? null : pillLoader.item as BarPillHorizontal

  signal shown
  signal hidden
  signal entered
  signal exited
  signal clicked
  signal rightClicked
  signal middleClicked
  signal wheel(int delta)
  signal tooltipDismissRequested

  // Size based on content for the content dimension, fill parent for the extended dimension
  // Horizontal bars: width = content, height = fill parent (for extended click area)
  // Vertical bars: width = fill parent, height = content
  width: isVerticalBar ? parent.width : implicitWidth
  height: isVerticalBar ? implicitHeight : parent.height
  implicitWidth: pillItem?.implicitWidth ?? 0
  implicitHeight: pillItem?.implicitHeight ?? 0

  // Loader fills BarPill so child components can extend to full bar dimension
  Loader {
    id: pillLoader
    anchors.fill: parent
    sourceComponent: isVerticalBar ? verticalPillComponent : horizontalPillComponent

    Component {
      id: verticalPillComponent
      BarPillVertical {
        theme: root.theme
        id: verticalPill
        screen: root.screen
        barLayout: root.barLayout
        tooltipApi: root.tooltipApi
        icon: root.icon
        iconPosition: root.iconPosition
        text: root.text
        suffix: root.suffix
        tooltipText: root.tooltipText
        autoHide: root.autoHide
        forceOpen: root.forceOpen
        forceClose: root.forceClose
        oppositeDirection: root.oppositeDirection
        hovered: root.hovered
        rotateText: root.rotateText
        customBackgroundColor: root.customBackgroundColor
        customTextIconColor: root.customTextIconColor
        customIconColor: root.customIconColor
        customTextColor: root.customTextColor
        onShown: root.shown()
        onHidden: root.hidden()
        onEntered: root.entered()
        onExited: root.exited()
        onClicked: root.clicked()
        onRightClicked: root.rightClicked()
        onMiddleClicked: root.middleClicked()
        onWheel: delta => root.wheel(delta)

        Connections {
          target: root
          function onTooltipDismissRequested() {
            verticalPill.hideTooltip();
          }
        }
      }
    }

    Component {
      id: horizontalPillComponent
      BarPillHorizontal {
        theme: root.theme
        id: horizontalPill
        screen: root.screen
        barLayout: root.barLayout
        tooltipApi: root.tooltipApi
        icon: root.icon
        iconPosition: root.iconPosition
        text: root.text
        suffix: root.suffix
        tooltipText: root.tooltipText
        autoHide: root.autoHide
        forceOpen: root.forceOpen
        forceClose: root.forceClose
        oppositeDirection: root.oppositeDirection
        hovered: root.hovered
        customBackgroundColor: root.customBackgroundColor
        customTextIconColor: root.customTextIconColor
        customIconColor: root.customIconColor
        customTextColor: root.customTextColor
        onShown: root.shown()
        onHidden: root.hidden()
        onEntered: root.entered()
        onExited: root.exited()
        onClicked: root.clicked()
        onRightClicked: root.rightClicked()
        onMiddleClicked: root.middleClicked()
        onWheel: delta => root.wheel(delta)

        Connections {
          target: root
          function onTooltipDismissRequested() {
            horizontalPill.hideTooltip();
          }
        }
      }
    }
  }

  function hideTooltip(): void {
    root.tooltipDismissRequested();
  }

  function show() {
    verticalItem?.show();
    horizontalItem?.show();
  }

  function hide() {
    verticalItem?.hide();
    horizontalItem?.hide();
  }

  function showDelayed() {
    verticalItem?.showDelayed();
    horizontalItem?.showDelayed();
  }
}

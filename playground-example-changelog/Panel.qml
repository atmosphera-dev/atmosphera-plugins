// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Changelog/ChangelogPanel.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  readonly property var theme: pluginApi.theme
  readonly property int contentPreferredWidth: Math.round(820 * theme.uiScaleRatio)
  readonly property int contentPreferredHeight: Math.round(620 * theme.uiScaleRatio)
  readonly property bool panelAnchorHorizontalCenter: true
  readonly property bool panelAnchorVerticalCenter: true

  // Like the built-in manual Changelog action, use the bundled notes up to
  // this release and prepare the version that dismissal acknowledges.
  Component.onCompleted: Version.loadChangelog()

  // The native panel marks the release as seen on close, not on creation.
  // The host clears this screen both on own close and outside dismissal.
  Connections {
    target: root.pluginApi
    function onPanelOpenScreenChanged() {
      if (root.pluginApi.panelOpenScreen === null)
        Version.dismissChangelog();
    }
  }

  Rectangle {
    anchors.fill: parent
    color: root.theme.mSurfaceVariant
    radius: root.theme.radiusM
    border.color: root.theme.mOutline
    border.width: root.theme.borderS

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      ChangelogContent {
        theme: root.theme
        Layout.fillWidth: true
        Layout.fillHeight: true
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginS

        Item {
          Layout.fillWidth: true
        }

        NButton {
          icon: Icon.check
          text: I18n.tr("changelog.panel.buttons-dismiss")
          onClicked: root.pluginApi.closePanel(root.screen)
        }
      }
    }
  }
}

// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick

Item {
  id: root

  required property var pluginApi
  readonly property var theme: pluginApi.theme
  readonly property real contentPreferredWidth: Math.round(440 * theme.uiScaleRatio)
  readonly property real contentPreferredHeight: card.implicitHeight + theme.margin2L

  // Match the card and its inset in Control Center; panel chrome belongs to the host.
  WeatherCard {
    id: card
    theme: root.theme
    anchors.fill: parent
    anchors.margins: root.theme.marginL
  }
}

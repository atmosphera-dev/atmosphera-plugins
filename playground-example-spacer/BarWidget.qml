// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Bar/Widgets/Spacer.qml.
import QtQuick

Item {
  id: root
  required property var pluginApi
  readonly property var layout: pluginApi.layoutFor(root)
  readonly property bool vertical: layout?.barIsVertical ?? false
  readonly property real barHeight: layout?.barHeight ?? 0
  readonly property int spacerSize: pluginApi.pluginSettings?.width ?? 20

  implicitWidth: vertical ? barHeight : spacerSize
  implicitHeight: vertical ? spacerSize : barHeight
  width: implicitWidth
  height: implicitHeight
}

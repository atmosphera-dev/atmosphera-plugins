// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  required property var pluginApi
  spacing: pluginApi.theme.marginM

  NHeader { label: I18n.tr("common.bar") }
  BarSettings {
    Layout.fillWidth: true
    pluginApi: root.pluginApi
  }
  NHeader { label: I18n.tr("common.control-center") }
  ControlCenterSettings {
    Layout.fillWidth: true
    pluginApi: root.pluginApi
  }
}

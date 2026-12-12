// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import qs.Commons
import qs.Widgets

NTextInput {
  id: root
  required property var pluginApi
  label: I18n.tr("common.width")
  description: I18n.tr("bar.spacer.width-description")
  text: String(pluginApi.pluginSettings?.width ?? 20)
  placeholderText: I18n.tr("placeholders.enter-width-pixels")
  defaultValue: "20"
  onEditCommitted: pluginApi.field("width")?.set(Math.max(1, parseInt(text) || 20))
}

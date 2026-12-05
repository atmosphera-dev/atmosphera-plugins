pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Services.Plugins
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  required property var pluginApi
  readonly property var engine: pluginApi?.mainInstance?.backend ?? null
  readonly property var geometryPlaceholder: root
  readonly property bool allowAttach: true
  readonly property real contentPreferredWidth: 660 * root.theme.uiScaleRatio
  readonly property real contentPreferredHeight: 560 * root.theme.uiScaleRatio
  property string selectedKey: ""
  property string confirmingKey: ""
  property var entries: []
  property int catalogRevision: 0

  function tr(key, args) {
    const revision = pluginApi.translationVersion;
    return pluginApi.tr("panel." + key, args || {});
  }

  function captureFeedback() {
    const api = pluginApi, origin = root;
    return request => { if (origin) api?.showToast?.(origin, request); };
  }

  function refreshHistory() {
    const key = selectedKey;
    if (!engine?.isForked(key) || engine.cleanupPending(key)) {
      entries = [];
    } else {
      engine.history(key, captureFeedback()).then(result => {
        if (result.ok && root.selectedKey === key)
          root.entries = result.value;
      });
    }
  }

  onSelectedKeyChanged: {
    confirmingKey = "";
    entries = [];
    refreshHistory();
  }

  Connections {
    target: root.engine
    function onHistoryChanged(pluginId) {
      if (pluginId === root.selectedKey)
        root.refreshHistory();
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginM

    NText {
      Layout.fillWidth: true
      pointSize: root.theme.fontSizeXL
      font.weight: root.theme.fontWeightSemiBold
      text: root.tr("title")
    }

    NText {
      Layout.fillWidth: true
      visible: !root.engine?.ready || catalog.count === 0
      text: !root.engine?.supported ? root.tr("unsupported") : root.engine.startupError
        || (!root.engine.ready ? root.tr("loading") : root.tr("empty"))
    }

    ScrollView {
      id: scroll
      Layout.fillWidth: true
      Layout.fillHeight: true
      visible: !!root.engine?.ready && catalog.count > 0
      contentWidth: availableWidth

      ColumnLayout {
        width: scroll.availableWidth
        spacing: root.theme.marginM

        Repeater {
          id: catalog
          model: {
            const revision = root.catalogRevision;
            return root.engine?.ready ? root.engine.forkablePlugins() : [];
          }

          delegate: ColumnLayout {
            id: pluginRow
            required property var modelData
            readonly property string key: modelData.pluginId
            readonly property bool forked: root.engine.isForked(key)
            readonly property bool cleanup: root.engine.cleanupPending(key)
            readonly property bool busy: !!root.engine.busyPlugins[key]
            readonly property bool expanded: root.selectedKey === key
            readonly property var conflictInfo: root.engine.conflict(key)
            Layout.fillWidth: true

            RowLayout {
              Layout.fillWidth: true
              ColumnLayout {
                Layout.fillWidth: true
                NText {
                  Layout.fillWidth: true
                  font.weight: root.theme.fontWeightSemiBold
                  text: pluginRow.modelData.name
                }
                NText {
                  Layout.fillWidth: true
                  text: root.tr("installed", {source: pluginRow.modelData.source, version: pluginRow.modelData.version})
                }
              }
              NButton {
                keyboardAccessible: true
                visible: pluginRow.forked && !pluginRow.cleanup
                enabled: !pluginRow.busy
                text: root.tr(pluginRow.expanded ? "hide-history" : "history")
                onClicked: root.selectedKey = pluginRow.expanded ? "" : pluginRow.key
              }
              NButton {
                keyboardAccessible: true
                visible: root.engine.updatePaused(pluginRow.key)
                enabled: !pluginRow.busy
                text: root.tr("retry-update")
                onClicked: root.engine.retryUpdate(pluginRow.key, root.captureFeedback())
              }
              NButton {
                keyboardAccessible: true
                enabled: !pluginRow.busy && (pluginRow.forked || Registry.isPluginEnabled(pluginRow.key))
                text: root.tr(pluginRow.forked ? "unfork" : "fork")
                onClicked: {
                  if (pluginRow.forked)
                    root.confirmingKey = pluginRow.key;
                  else
                    root.engine.fork(pluginRow.key, root.captureFeedback());
                }
              }
            }

            RowLayout {
              Layout.fillWidth: true
              visible: root.confirmingKey === pluginRow.key
              NText {
                Layout.fillWidth: true
                text: root.tr("confirm-unfork")
              }
              NButton {
                keyboardAccessible: true
                text: root.tr("cancel")
                onClicked: root.confirmingKey = ""
              }
              NButton {
                keyboardAccessible: true
                enabled: !pluginRow.busy
                text: root.tr("discard-fork")
                onClicked: {
                  root.confirmingKey = "";
                  root.engine.unfork(pluginRow.key, root.captureFeedback());
                }
              }
            }

            NText {
              Layout.fillWidth: true
              visible: !!pluginRow.conflictInfo
              color: root.theme.mError
              text: pluginRow.conflictInfo ? root.tr("conflict", {version: pluginRow.conflictInfo.upstreamVersion}) : ""
            }
            Repeater {
              model: pluginRow.expanded ? pluginRow.conflictInfo?.files || [] : []
              delegate: NText {
                required property string modelData
                Layout.fillWidth: true
                text: modelData
              }
            }
            Repeater {
              model: pluginRow.expanded && !pluginRow.cleanup ? root.entries : []
              delegate: RowLayout {
                id: revisionRow
                required property var modelData
                Layout.fillWidth: true
                NText {
                  Layout.fillWidth: true
                  text: revisionRow.modelData.upstream.length ? root.tr("shipped", {version: revisionRow.modelData.upstream.join(", ")})
                    : revisionRow.modelData.subject
                }
                NButton {
                  keyboardAccessible: true
                  enabled: !pluginRow.busy && !pluginRow.conflictInfo
                  text: root.tr("revert")
                  onClicked: root.engine.revertTo(pluginRow.key, revisionRow.modelData.commit, root.captureFeedback())
                }
              }
            }
          }
        }
      }
    }
  }

  Connections {
    target: Registry
    function onPluginsChanged() { ++root.catalogRevision; }
  }
}

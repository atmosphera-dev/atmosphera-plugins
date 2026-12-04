pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  spacing: root.theme.marginL
  Layout.fillWidth: true

  property var pluginApi: null
  property string selectedPluginId: ""
  signal pluginSelected(string pluginId)

  // Track which plugins are currently updating
  property var updatingPlugins: ({})
  property int installedPluginsRefreshCounter: 0
  property string pluginSearchText: ""

  // Plugin id targeted by the add-to-bar context menu (set on click, read on action)
  property string _addToBarPluginId: ""

  // Add a plugin's bar widget to the given section on the current panel screen.
  // Mirrors the core Settings.Bar → MonitorWidgetsConfig._addWidgetToSection flow.
  function _addPluginToBar(pluginId, section, pluginName) {
    if (!pluginApi) return
    var screen = pluginApi.panelOpenScreen
    if (!screen || !screen.name) return
    var screenName = screen.name
    var widgetId = "plugin:" + pluginId

    var currentWidgets = Settings.getBarWidgetsForScreen(screenName)
    var widgets = {
      "left": [],
      "center": [],
      "right": []
    }
    try {
      widgets.left = JSON.parse(JSON.stringify(currentWidgets.left || []))
      widgets.center = JSON.parse(JSON.stringify(currentWidgets.center || []))
      widgets.right = JSON.parse(JSON.stringify(currentWidgets.right || []))
    } catch (e) {
      Logger.w("PluginManager", "Failed to clone bar widgets:", e)
    }

    var sections = ["left", "center", "right"]
    for (var s = 0; s < sections.length; s++) {
      var arr = widgets[sections[s]]
      for (var i = 0; i < arr.length; i++) {
        if (arr[i] && arr[i].id === widgetId) {
          var alreadyMsg = pluginApi.tr("panel.already-on-bar", { plugin: pluginName || pluginId })
          root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi.tr("panel.title"), description: alreadyMsg })
          return
        }
      }
    }

    var newWidget = { "id": widgetId }
    var meta = BarWidgetRegistry.pluginWidgetMetadata ? BarWidgetRegistry.pluginWidgetMetadata[widgetId] : null
    if (meta) {
      Object.keys(meta).forEach(function (key) {
        if (key !== "id") newWidget[key] = meta[key]
      })
    }

    if (!widgets[section]) widgets[section] = []
    widgets[section].push(newWidget)

    Settings.setScreenOverride(screenName, "widgets", widgets)
    BarService.widgetsRevision++

    var successMsg = pluginApi.tr("panel.add-to-bar-success", { plugin: pluginName || pluginId })
    root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi.tr("panel.title"), description: successMsg })
  }

  function stripAuthorEmail(author) {
    if (!author) return "";
    var lastBracket = author.lastIndexOf("<");
    if (lastBracket >= 0) {
      return author.substring(0, lastBracket).trim();
    }
    return author;
  }

  // Check for updates when tab becomes visible
  onVisibleChanged: {
    if (visible && PluginService.pluginsFullyLoaded) {
      PluginService.checkForUpdates();
    }
  }

  // Uninstall confirmation dialog
  Popup {
    id: uninstallDialog
    parent: Overlay.overlay
    modal: true
    dim: false
    anchors.centerIn: parent
    width: Math.round(400 * root.theme.uiScaleRatio)
    padding: root.theme.marginL

    property var pluginToUninstall: null

    background: Rectangle {
      color: root.theme.mSurface
      radius: root.theme.radiusS
      border.color: root.theme.mPrimary
      border.width: root.theme.borderM
    }

    contentItem: ColumnLayout {
      width: parent.width
      spacing: root.theme.marginL

      NHeader {
        label: pluginApi?.tr("panel.uninstall-dialog-title")
        description: {
          if (!pluginApi) return ""
          return pluginApi.tr("panel.uninstall-dialog-description", { plugin: uninstallDialog.pluginToUninstall?.name || "" })
        }
      }

      RowLayout {
        spacing: root.theme.marginM
        Layout.fillWidth: true

        Item {
          Layout.fillWidth: true
        }

        NButton {
          text: pluginApi?.tr("panel.cancel")
          onClicked: uninstallDialog.close()
        }

        NButton {
          text: pluginApi?.tr("panel.uninstall")
          backgroundColor: root.theme.mPrimary
          textColor: root.theme.mOnPrimary
          onClicked: {
            if (uninstallDialog.pluginToUninstall) {
              root.uninstallPlugin(uninstallDialog.pluginToUninstall.compositeKey);
              uninstallDialog.close();
            }
          }
        }
      }
    }
  }

  // Plugin settings popup
  NPluginSettingsPopup {
    id: pluginSettingsDialog
    parent: Overlay.overlay
    showToastOnSave: true
  }

  // Plugin name paired with _addToBarPluginId (kept for external call-backs)
  property var _addToBarPluginName: ""

  function uninstallPlugin(pluginId) {
    var manifest = PluginRegistry.getPluginManifest(pluginId);
    var pluginName = manifest?.name || pluginId;

    BarService.widgetsRevision++;

    if (!pluginApi) return;
    var title = pluginApi.tr("panel.title")
    var msg = pluginApi.tr("panel.uninstalling", { plugin: pluginName })
    root.pluginApi?.showToast?.(root, { kind: "notice", title: title, description: msg });

    PluginService.uninstallPlugin(pluginId, function (success, error) {
      if (!pluginApi) return;
      if (success) {
        var successMsg = pluginApi.tr("panel.uninstall-success", { plugin: pluginName })
        root.pluginApi?.showToast?.(root, { kind: "notice", title: title, description: successMsg });
      } else {
        var errorMsg = pluginApi.tr("panel.uninstall-error", { error: error || pluginApi.tr("panel.unknown-error") })
        root.pluginApi?.showToast?.(root, { kind: "error", title: title, description: errorMsg });
      }
    });
  }

  // Listen to plugin registry changes
  Connections {
    target: PluginRegistry

    function onPluginsChanged() {
      root.installedPluginsRefreshCounter++;
    }
  }

  // Auto-update toggle
  NToggle {
    label: pluginApi?.tr("panel.auto-update")
    description: pluginApi?.tr("panel.auto-update-description")
    checked: Settings.data.plugins.autoUpdate
    onToggled: checked => Settings.data.plugins.autoUpdate = checked
  }

  // Check for updates button
  NButton {
    property bool isChecking: Object.keys(PluginService.activeFetches).length > 0

    text: pluginApi?.tr("panel.refresh")
    icon: "refresh"
    enabled: !isChecking
    visible: Object.keys(PluginService.pluginUpdates).length === 0
    Layout.fillWidth: true
    onClicked: PluginService.checkForUpdates()
  }

  // Update All button
  NButton {
    property int updateCount: Object.keys(PluginService.pluginUpdates).length
    property bool isUpdating: false

    text: pluginApi?.tr("panel.update-all")
    icon: "download"
    visible: (updateCount > 0)
    enabled: !isUpdating
    backgroundColor: root.theme.mPrimary
    textColor: root.theme.mOnPrimary
    Layout.fillWidth: true
    onClicked: {
      isUpdating = true;
      var pluginIds = Object.keys(PluginService.pluginUpdates);
      var currentIndex = 0;

      function updateNext() {
        if (currentIndex >= pluginIds.length) {
          isUpdating = false;
          return;
        }

        var pluginId = pluginIds[currentIndex];
        currentIndex++;

        PluginService.updatePlugin(pluginId, function (success, error) {
          if (!success) {
            Logger.w("PluginManager", "Failed to update", pluginId + ":", error);
          }
          Qt.callLater(updateNext);
        });
      }

      updateNext();
    }
  }

  // Search input
  NTextInput {
    tooltipApi: root.pluginApi
    placeholderText: I18n.tr("placeholders.search")
    inputIconName: "search"
    text: root.pluginSearchText
    onTextChanged: root.pluginSearchText = text
    Layout.fillWidth: true
  }

  // Installed plugins list
  ColumnLayout {
    spacing: root.theme.marginM
    Layout.fillWidth: true

    Repeater {
      id: installedPluginsRepeater

      model: {
        void (root.installedPluginsRefreshCounter);

        var allIds = PluginRegistry.getAllInstalledPluginIds();
        var plugins = [];
        for (var i = 0; i < allIds.length; i++) {
          var compositeKey = allIds[i];
          var manifest = PluginRegistry.getPluginManifest(compositeKey);
          if (manifest) {
            var pluginData = JSON.parse(JSON.stringify(manifest));
            pluginData.compositeKey = compositeKey;
            pluginData.updateInfo = PluginService.pluginUpdates[compositeKey];
            pluginData.pendingUpdateInfo = PluginService.pluginUpdatesPending[compositeKey];
            pluginData.enabled = PluginRegistry.isPluginEnabled(compositeKey);

            var parsed = PluginRegistry.parseCompositeKey(compositeKey);
            pluginData.isFromOfficialRepo = parsed.isOfficial;
            if (!parsed.isOfficial) {
              pluginData.sourceName = PluginRegistry.getSourceNameByHash(parsed.sourceHash);
            }

            pluginData.official = false;
            pluginData.lastUpdated = null;
            var availablePlugins = PluginService.availablePlugins || [];
            for (var j = 0; j < availablePlugins.length; j++) {
              if (availablePlugins[j].id === manifest.id) {
                pluginData.official = availablePlugins[j].official === true;
                pluginData.lastUpdated = availablePlugins[j].lastUpdated || null;
                break;
              }
            }

            plugins.push(pluginData);
          }
        }

        // Apply fuzzy search
        var query = root.pluginSearchText.trim();
        if (query !== "") {
          var results = FuzzySort.go(query, plugins, {
            "keys": ["name", "description"],
            "limit": 50
          });
          var out = [];
          for (var k = 0; k < results.length; k++) {
            out.push(results[k].obj);
          }
          return out;
        }

        return plugins;
      }

      delegate: NBox {
        required property var modelData
        Layout.fillWidth: true
        Layout.leftMargin: root.theme.borderS
        Layout.rightMargin: root.theme.borderS
        implicitHeight: Math.round(contentColumn.implicitHeight + root.theme.margin2L)
        color: modelData.compositeKey === root.selectedPluginId ? root.theme.mHover : root.theme.mSurface

        MouseArea {
          anchors.fill: parent
          propagateComposedEvents: true
          cursorShape: Qt.PointingHandCursor
          onClicked: mouse => {
            root.pluginSelected(modelData.compositeKey)
            mouse.accepted = false
          }
        }

        ColumnLayout {
          id: contentColumn
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginS

          // Row 1: icon, name, badge
          RowLayout {
            spacing: root.theme.marginM
            Layout.fillWidth: true

            AtmoIcon {
              icon: "plugin"
              pointSize: root.theme.fontSizeL
              color: PluginService.hasPluginError(modelData.compositeKey) ? root.theme.mError : root.theme.mPrimary
            }

            NText {
              text: modelData.name
              color: root.theme.mPrimary
              elide: Text.ElideRight
              Layout.fillWidth: true
            }

            // Official badge
            Rectangle {
              visible: modelData.official === true
              color: root.theme.mSecondary
              radius: root.theme.radiusXS
              implicitWidth: officialBadgeRow.implicitWidth + root.theme.margin2S
              implicitHeight: officialBadgeRow.implicitHeight + root.theme.margin2XS

              RowLayout {
                id: officialBadgeRow
                anchors.centerIn: parent
                spacing: root.theme.marginXS

                AtmoIcon {
                  icon: "official-plugin"
                  pointSize: root.theme.fontSizeXXS
                  color: root.theme.mOnSecondary
                }

                NText {
                  text: pluginApi?.tr("panel.official")
                  font.pointSize: root.theme.fontSizeXXS
                  font.weight: root.theme.fontWeightMedium
                  color: root.theme.mOnSecondary
                }
              }
            }
          }

          // Row 2: action buttons left, toggle right
          RowLayout {
            spacing: root.theme.marginXS
            Layout.fillWidth: true

            AtmoIconButtonHot {
              tooltipApi: root.pluginApi
              icon: "bug"
              hot: PluginService.isPluginHotReloadEnabled(modelData.id)
              tooltipText: pluginApi?.tr("panel.hot-reload")
              baseSize: root.theme.baseWidgetSize * 0.7
              onClicked: PluginService.togglePluginHotReload(modelData.id)
              visible: Settings.isDebug
            }

            AtmoIconButton {
              id: addToBarBtn
              tooltipApi: root.pluginApi
              icon: "plus"
              tooltipText: pluginApi?.tr("panel.add-to-bar")
              baseSize: root.theme.baseWidgetSize * 0.7
              visible: (modelData.entryPoints?.barWidget !== undefined)
              enabled: modelData.enabled
              onClicked: {
                var rootRef = root
                var pid = modelData.id
                var pname = modelData.name
                var main = pluginApi?.mainInstance
                if (!main) return
                main.showAddToBarMenu(pid, pname, function (chosenId, chosenAction, chosenName) {
                  rootRef._addPluginToBar(chosenId, chosenAction, chosenName)
                })
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "settings"
              tooltipText: pluginApi?.tr("panel.open-settings")
              baseSize: root.theme.baseWidgetSize * 0.7
              visible: (modelData.entryPoints?.settings !== undefined)
              enabled: modelData.enabled
              onClicked: {
                pluginSettingsDialog.openPluginSettings(modelData);
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "external-link"
              tooltipText: pluginApi?.tr("panel.open-plugin-page")
              baseSize: root.theme.baseWidgetSize * 0.7
              onClicked: {
                var sourceUrl = PluginRegistry.getPluginSourceUrl(modelData.compositeKey) || "";
                Qt.openUrlExternally(sourceUrl && !PluginRegistry.isMainSource(sourceUrl) ? sourceUrl : "https://noctalia.dev/plugins/" + modelData.id);
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: "trash"
              tooltipText: pluginApi?.tr("panel.uninstall")
              baseSize: root.theme.baseWidgetSize * 0.7
              onClicked: {
                uninstallDialog.pluginToUninstall = modelData;
                uninstallDialog.open();
              }
            }

            NButton {
              id: updateButton
              property string pluginId: modelData.compositeKey
              property bool isUpdating: root.updatingPlugins[pluginId] === true

              text: pluginApi?.tr("panel.update")
              icon: isUpdating ? "" : "download"
              visible: modelData.updateInfo !== undefined
              enabled: !isUpdating
              backgroundColor: root.theme.mPrimary
              textColor: root.theme.mOnPrimary
              fontSize: root.theme.fontSizeXXS
              fontWeight: root.theme.fontWeightMedium
              onClicked: {
                var pid = pluginId;
                var pname = modelData.name;
                var pversion = modelData.updateInfo?.availableVersion || "";
                var rootRef = root;
                var updates = Object.assign({}, rootRef.updatingPlugins);
                updates[pid] = true;
                rootRef.updatingPlugins = updates;

                PluginService.updatePlugin(pid, function (success, error) {
                  var updates2 = Object.assign({}, rootRef.updatingPlugins);
                  updates2[pid] = false;
                  rootRef.updatingPlugins = updates2;

                  var api = rootRef.pluginApi;
                  if (!api) return;
                  if (success) {
                    var title = api.tr("panel.title")
                    var msg = api.tr("panel.install-success", { plugin: pname })
                    root.pluginApi?.showToast?.(root, { kind: "notice", title: title, description: msg });
                  } else {
                    var title2 = api.tr("panel.title")
                    var errMsg = api.tr("panel.install-error", { error: error || api.tr("panel.unknown-error") })
                    root.pluginApi?.showToast?.(root, { kind: "error", title: title2, description: errMsg });
                  }
                });
              }
            }

            Item { Layout.fillWidth: true }

            NToggle {
              checked: modelData.enabled
              baseSize: root.theme.baseWidgetSize * 0.7
              onToggled: checked => {
                if (checked) {
                  PluginService.enablePlugin(modelData.compositeKey);
                } else {
                  PluginService.disablePlugin(modelData.compositeKey);
                }
              }
            }
          }

          // Description
          NText {
            visible: modelData.description
            text: modelData.description || ""
            font.pointSize: root.theme.fontSizeXS
            color: root.theme.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Layout.fillWidth: true
          }

          // Details row
          RowLayout {
            spacing: root.theme.marginS
            Layout.fillWidth: true

            NText {
              text: {
                if (modelData.updateInfo) {
                  return pluginApi?.tr("panel.version-update", { from: modelData.version, to: modelData.updateInfo.availableVersion })
                }
                return pluginApi?.tr("panel.version-display", { version: modelData.version });
              }
              font.pointSize: root.theme.fontSizeXS
              color: modelData.updateInfo ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
              font.weight: modelData.updateInfo ? root.theme.fontWeightMedium : root.theme.fontWeightRegular
            }

            NText {
              text: pluginApi?.tr("panel.separator")
              font.pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
            }

            NText {
              text: stripAuthorEmail(modelData.author)
              font.pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
            }

            Item {
              Layout.fillWidth: true
            }
          }

          // Error indicator
          RowLayout {
            spacing: root.theme.marginS
            visible: PluginService.hasPluginError(modelData.compositeKey)

            AtmoIcon {
              icon: "alert-triangle"
              pointSize: root.theme.fontSizeS
              color: root.theme.mError
            }

            NText {
              property var errorInfo: PluginService.getPluginError(modelData.compositeKey)
              text: errorInfo ? errorInfo.error : ""
              font.pointSize: root.theme.fontSizeXXS
              color: root.theme.mError
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
              elide: Text.ElideRight
              maximumLineCount: 3
            }
          }
        }
      }
    }

    NLabel {
      visible: PluginRegistry.getAllInstalledPluginIds().length === 0
      label: pluginApi?.tr("panel.no-plugins-installed")
      Layout.fillWidth: true
    }
  }
}

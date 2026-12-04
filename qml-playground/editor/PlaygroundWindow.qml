pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import "Documents.js" as Documents

FloatingWindow {
  id: root

  required property var theme
  required property var tr
  required property var installedPlugins
  required property var previewEntries
  required property var stagePreview
  required property var previewCurrent
  required property var readFile
  property var workspacePlugins: []
  property alias pickerWindow: picker
  readonly property alias previewOwner: workspace
  property var documents: Documents.empty()
  readonly property int openedIndex: Documents.activeIndex(documents)
  readonly property var openedFile: documents.tabs[openedIndex] ?? null
  readonly property real scale: theme.uiScaleRatio

  title: tr("editor.title")
  visible: false
  implicitWidth: 1440 * scale
  implicitHeight: 900 * scale
  minimumSize: Qt.size(720 * scale, 480 * scale)
  color: theme.mSurface
  onVisibleChanged: {
    if (!visible) {
      picker.closePicker();
      workspace.clear();
    } else {
      for (const plugin of workspacePlugins)
        workspace.load(plugin);
    }
  }

  function toggle() {
    visible = !visible;
    if (visible)
      contentItem.Window.window?.requestActivate();
  }

  function addPlugin(plugin) {
    if (workspacePlugins.some(row => row.pluginId === plugin.pluginId))
      return false;
    workspacePlugins = workspacePlugins.concat([plugin]);
    if (visible)
      workspace.load(plugin);
    return true;
  }

  function removePlugin(pluginId) {
    workspace.remove(pluginId);
    documents = Documents.removePlugin(documents, pluginId);
    workspacePlugins = workspacePlugins.filter(row => row.pluginId !== pluginId);
  }

  function resetWorkspace() {
    workspace.clear();
    documents = Documents.empty();
    workspacePlugins = [];
  }

  function refreshPreview(key) {
    const plugin = workspacePlugins.find(row => row.pluginId === key);
    if (visible && plugin)
      workspace.schedule(plugin);
  }

  function openFile(key, file) {
    const plugin = workspacePlugins.find(row => row.pluginId === key);
    if (!plugin)
      return;
    const next = Documents.select(documents, key, file, plugin.name);
    documents = next.state;
    if (next.request)
      readFile(key, file).then(result => root.finishRead(next.request, result),
                              () => root.finishRead(next.request, {ok: false}));
  }

  function finishRead(request, result) {
    documents = Documents.settle(documents, request, result);
  }

  AddPluginWindow {
    id: picker
    parentWindow: root
    theme: root.theme
    tr: root.tr
    onPluginAdded: plugin => root.addPlugin(plugin)
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: 0

    RowLayout {
      objectName: "playgroundTitleBand"
      Layout.fillWidth: true
      Layout.preferredHeight: 55 * root.scale
      Layout.leftMargin: root.theme.margin2S
      Layout.rightMargin: root.theme.marginL
      spacing: root.theme.marginL

      Text {
        text: root.title
        color: root.theme.mOnSurface
        font.pixelSize: 16 * root.scale
        font.weight: root.theme.fontWeightSemiBold
      }

      Flickable {
        id: pills
        Layout.fillWidth: true
        Layout.preferredHeight: pillRow.implicitHeight
        contentWidth: pillRow.width
        contentHeight: pillRow.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        clip: true

        RowLayout {
          id: pillRow
          spacing: root.theme.marginS

          Repeater {
            model: root.workspacePlugins
            delegate: PluginPill {
              required property var modelData
              theme: root.theme
              label: modelData.name
              removeLabel: root.tr("editor.remove", {plugin: label})
              onRemoved: root.removePlugin(modelData.pluginId)
            }
          }

          WindowIconButton {
            objectName: "playgroundAdd"
            theme: root.theme
            iconName: "plus"
            label: root.tr("editor.picker")
            rounded: true
            onClicked: picker.open(root.installedPlugins(), root.workspacePlugins)
          }
        }
      }

      NButton {
        objectName: "playgroundReset"
        text: root.tr("editor.reset")
        keyboardAccessible: true
        outlined: true
        backgroundColor: root.theme.mOnSurface
        enabled: root.workspacePlugins.length > 0
        onClicked: root.resetWorkspace()
      }

      WindowIconButton {
        theme: root.theme
        iconName: root.fullscreen ? "minimize" : "maximize"
        label: root.tr(root.fullscreen ? "editor.normal" : "editor.fullscreen")
        onClicked: root.fullscreen = !root.fullscreen
      }

      WindowIconButton {
        theme: root.theme
        iconName: "x"
        label: root.tr("editor.close")
        onClicked: root.visible = false
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.theme.borderS
      color: root.theme.mOutline
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: 0

      Workspace {
        id: workspace
        theme: root.theme
        tr: root.tr
        previewEntries: root.previewEntries
        stagePreview: root.stagePreview
        previewCurrent: root.previewCurrent
        openedFile: root.openedFile
        onFileRequested: (key, file) => root.openFile(key, file)
        Layout.fillWidth: true
        Layout.fillHeight: true
      }

      Rectangle {
        Layout.fillHeight: true
        Layout.preferredWidth: root.theme.borderS
        color: root.theme.mOutline
      }

      EditorPane {
        theme: root.theme
        tr: root.tr
        hasWorkspacePlugins: root.workspacePlugins.length > 0
        tabs: root.documents.tabs
        openedIndex: root.openedIndex
        onTabRequested: (key, file) => root.openFile(key, file)
        Layout.fillHeight: true
        Layout.preferredWidth: Math.min(820 * root.scale, root.width * 820 / 1920)
      }
    }
  }
}

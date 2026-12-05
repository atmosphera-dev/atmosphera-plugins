pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property ShellScreen screen

  // SmartPanel contract (PluginPanelSlot reads these)
  readonly property real contentPreferredWidth: 460
  readonly property real contentPreferredHeight: Math.min(600, column.implicitHeight + root.theme.margin2L)

  property var index: ({ "maxMtime": 0, "count": 0, "entries": [] })

  function markSeen() {
    if (pluginApi && pluginApi.pluginSettings && index.maxMtime > 0) {
      pluginApi.pluginSettings.seenMtime = index.maxMtime;
      pluginApi.saveSettings();
    }
  }

  Component.onCompleted: markSeen()
  onVisibleChanged: if (visible) markSeen()

  FileView {
    id: indexFile
    path: Quickshell.env("HOME") + "/Digest/.index.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root._parse()
  }

  function _parse() {
    try { root.index = JSON.parse(indexFile.text()); }
    catch (e) { /* half-written index; keep last good */ }
  }

  ColumnLayout {
    id: column
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginM

    NText {
      text: "Model digests — " + root.index.count + " finds"
      pointSize: root.theme.fontSizeL
      font.weight: Font.Bold
      color: root.theme.mOnSurface
    }
    NText {
      text: "click = copy path · shift+click = open"
      pointSize: root.theme.fontSizeS
      color: root.theme.mOnSurfaceVariant
    }

    ListView {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: 0
      implicitHeight: Math.max(contentHeight, emptyLabel.visible ? emptyLabel.implicitHeight : 0)
      clip: true
      spacing: root.theme.marginS
      model: root.index.entries

      delegate: Rectangle {
        required property var modelData
        width: ListView.view.width
        implicitHeight: delegateColumn.implicitHeight + root.theme.marginM
        radius: root.theme.radiusM
        color: mouseArea.containsMouse ? root.theme.mSurfaceVariant : root.theme.mSurface

        ColumnLayout {
          id: delegateColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: root.theme.marginS
          spacing: 2

          NText {
            text: modelData.title || modelData.rel
            pointSize: root.theme.fontSizeM
            font.weight: Font.DemiBold
            color: root.theme.mOnSurface
            wrapMode: Text.Wrap
            Layout.fillWidth: true
          }
          NText {
            text: modelData.summary || ""
            pointSize: root.theme.fontSizeS
            color: root.theme.mOnSurfaceVariant
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            visible: (modelData.summary || "") !== ""
          }
          NText {
            text: (modelData.week || "") + " · " + (modelData.date || "") +
                  (modelData.fit ? " · fits: " + modelData.fit : "")
            pointSize: root.theme.fontSizeS
            color: root.theme.mPrimary
            wrapMode: Text.NoWrap
            Layout.fillWidth: true
            elide: Text.ElideRight
          }
        }

        MouseArea {
          id: mouseArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: function (mouse) {
            if (mouse.modifiers & Qt.ShiftModifier) {
              Quickshell.execDetached(["xdg-open", modelData.path]);
            } else {
              Quickshell.execDetached(["wl-copy", modelData.path]);
              root.pluginApi?.showToast?.(root, { kind: "notice", title: "Digest", description: "Path copied:\n" + modelData.path, icon: "", durationMs: 2500 });
            }
          }
        }
      }

      NText {
        id: emptyLabel
        anchors.centerIn: parent
        visible: root.index.count === 0
        text: "No digests yet — the scout runs Fridays 18:00"
        pointSize: root.theme.fontSizeM
        color: root.theme.mOnSurfaceVariant
      }
    }
  }
}

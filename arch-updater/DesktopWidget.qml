pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets
import qs.Commons
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  // Results belong to this API's selected configuration client.
  readonly property var updater: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  // Scale dimensions by widgetScale
  implicitWidth: Math.round(320 * widgetScale)
  implicitHeight: Math.round(180 * widgetScale)
  width: implicitWidth
  height: implicitHeight

  // Shared column width reference
  readonly property real tableContentWidth: root.implicitWidth - 2 * root.theme.marginXL

  Column {
    spacing: root.theme.marginL
    padding: root.theme.marginXL

    Rectangle { // Heading
      width: root.tableContentWidth
      height: root.theme.fontSizeXL
      color: "transparent"

      NText {
        text: ((root.updater?.updates ?? []).length).toString() + " " + pluginApi.trp("desktop.header", (root.updater?.updates ?? []).length)
        pointSize: root.theme.fontSizeXL
        font.weight: Font.Bold
        color: root.theme.mOnSurface
        anchors.centerIn: parent
      }
    }

    NDivider {
      color: root.theme.mOnSurface
      width: root.tableContentWidth
      height: 1
      Layout.topMargin: root.theme.marginL
      Layout.bottomMargin: root.theme.marginL
    }

    // Headers
    RowLayout {
      width: root.tableContentWidth
      spacing: root.theme.marginS

      NText {
        Layout.preferredWidth: 0.4 * root.tableContentWidth
        text: pluginApi.tr("desktop.name")
        pointSize: root.theme.fontSizeM
        font.weight: Font.Bold
        color: root.theme.mOnSurface
        horizontalAlignment: Text.AlignLeft
      }
      NText {
        Layout.preferredWidth: 0.3 * root.tableContentWidth
        text: pluginApi.tr("desktop.oldVer")
        pointSize: root.theme.fontSizeM
        font.weight: Font.Bold
        color: root.theme.mOnSurface
        horizontalAlignment: Text.AlignHCenter
      }
      NText {
        Layout.preferredWidth: 0.3 * root.tableContentWidth
        text: pluginApi.tr("desktop.newVer")
        pointSize: root.theme.fontSizeM
        font.weight: Font.Bold
        color: root.theme.mOnSurface
        horizontalAlignment: Text.AlignHCenter
      }
    }

    // Table
    NListView {
      id: tableView
      width: root.tableContentWidth
      height: root.implicitHeight - root.theme.fontSizeXL - root.theme.fontSizeM - 4 * root.theme.marginL - 2 * root.theme.marginXL - 1
      model: (root.updater?.updates ?? [])
      clip: true
      spacing: root.theme.marginXS
      onContentYChanged: hoverTip.visible = false

      delegate: RowLayout {
        required property var modelData
        width: tableView.width
        spacing: root.theme.marginS

        NText { // Name
          Layout.preferredWidth: 0.4 * root.tableContentWidth
          text: modelData.name
          pointSize: root.theme.fontSizeM
          color: (modelData.source == "flatpak") ? root.theme.mTertiary : (modelData.source == "system") ? root.theme.mSecondary : root.theme.mPrimary
          elide: Text.ElideRight
          maximumLineCount: 1
        }
        NText { // Old Version
          Layout.preferredWidth: 0.3 * root.tableContentWidth
          text: modelData.oldVer
          pointSize: root.theme.fontSizeM
          color: (modelData.source == "flatpak") ? root.theme.mTertiary : (modelData.source == "system") ? root.theme.mSecondary : root.theme.mPrimary
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          maximumLineCount: 1
        }
        NText { // New Version
          Layout.preferredWidth: 0.3 * root.tableContentWidth
          text: modelData.newVer
          pointSize: root.theme.fontSizeM
          font.weight: (pluginApi.pluginSettings.boldVerDesktop ?? pluginApi.manifest.metadata.defaultSettings.boldVerDesktop) ? Font.Bold : Font.Normal
          color: (modelData.source == "flatpak") ? root.theme.mTertiary : (modelData.source == "system") ? root.theme.mSecondary : root.theme.mPrimary
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          maximumLineCount: 1
        }
      }
    }
  }

  Rectangle { // Hover Tip
    id: hoverTip

    width: root.width - (root.theme.marginL * widgetScale)
    height: root.height - (root.theme.marginL * widgetScale)
    anchors.centerIn: parent
    radius: root.theme.marginL

    color: root.theme.mShadow
    opacity: 0

    Behavior on opacity {
      NumberAnimation {
        duration: 200
        easing.type: Easing.InOutQuad
      }
    }

    NText {
      anchors.centerIn: parent
      horizontalAlignment: Text.AlignHCenter

      pointSize: root.theme.fontSizeXL
      font.weight: Font.Bold
      color: root.theme.mOnSurface

      text: pluginApi.tr("desktop.tipLeft") + "\n---------------\n" + pluginApi.tr("desktop.tipMiddle") + "\n---------------\n" + pluginApi.tr("desktop.tipRight")
    }
  }

  MouseArea { // Clicks
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        Logger.d("Arch Updater", "Refreshing from desktop widget...");
        hoverTip.visible = false;
        root.updater?.refresh(request => root.pluginApi?.showToast?.(root, request));
      } else if (mouse.button === Qt.MiddleButton) {
        Logger.d("Arch Updater", "Updating from desktop widget...");
        const api = root.pluginApi;
        root.updater?.update(request => api?.showToast?.(root, request));
      } else if (mouse.button === Qt.RightButton) {
        Logger.d("Arch Updater", "Opening settings from desktop widget...");
        root.pluginApi?.openSettings(root);
      }
    }

    Timer {
      id: hoverTimer
      interval: 1500
      running: false
      repeat: false
      onTriggered: {
        Logger.d("Arch Updater", "Showing hover tip...");
        hoverTip.opacity = 0.85;
        hoverTip.visible = true;
      }
    }

    onEntered: {
      if (pluginApi.pluginSettings.hoverTip ?? pluginApi.manifest.metadata.defaultSettings.hoverTip) {
        Logger.d("Arch Updater", "Starting hover tip timer...");
        hoverTimer.restart();
      }
    }

    onExited: {
      Logger.d("Arch Updater", "Hover tip timer stopped!");
      hoverTimer.stop();
      hoverTip.opacity = 0;
      hoverTip.visible = false;
    }
  }
}

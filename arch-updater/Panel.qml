pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property ShellScreen screen
  readonly property var layout: pluginApi?.layoutFor(root)
  // Results belong to this API's selected configuration client.
  readonly property var updater: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 600 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 420 * root.theme.uiScaleRatio + (pluginApi.pluginSettings.closeButton ?? pluginApi.manifest.metadata.defaultSettings.closeButton ? title.implicitHeight + root.theme.marginM * 2 : 0)

  anchors.fill: parent

  // Shared column width reference (content area minus outer margins, table inner margins, and column spacing)
  readonly property real tableContentWidth: panelContainer.width - 2 * root.theme.marginL - 2 * root.theme.marginS - 2 * root.theme.marginS - 2 * root.theme.marginM

  function openPackageMenu(item, point, packageID, source, name, text) {
    pluginApi?.showContextMenu(item, () => [ // Spaces are added here instead of in i18n
      {
        "label": pluginApi.tr("panel.context.copy") + ' "' + text + '"',
        "id": "copy",
        "icon": "copy"
      },
      {
        "label": pluginApi.tr("panel.context.open") + " " + packageID + " " + pluginApi.tr("panel.context.repo"),
        "id": "open",
        "icon": "external-link"
      },
      {
        "label": pluginApi.tr("panel.context.open") + " " + name + " " + pluginApi.tr("panel.context.homepage"),
        "id": "homepage",
        "icon": "home"
      }
    ], action => {
      if (action === "copy") {
        Logger.d("Arch Updater", "copy");
        root.pluginApi.mainInstance.copy(text, root, root.pluginApi); // Copy text
      } else if (action === "open") {
        Logger.d("Arch Updater", "Open URL");
        const api = root.pluginApi;
        api.mainInstance.openURL(source, packageID, request => api?.showToast?.(root, request));
      } else if (action === "homepage") {
        Logger.d("Arch Updater", "Open Homepage");
        root.updater?.openHomepage(source, packageID, request => root.pluginApi?.showToast?.(root, request));
      }
    }, { anchor: point, kind: "content" });
  }

  component TableTooltip: MouseArea {
    property var theme
    id: cell
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    property string packageID: ""
    property string source: ""
    property string name: ""
    property string text: ""
    property string tooltipDirection: "auto"

    Item { // Empty item that tracks mouse
      id: cursorProxy
      x: parent.mouseX
      y: parent.mouseY
      width: 0
      height: cell.theme.marginL
    }

    onEntered: {
      if (pluginApi.pluginSettings.panelTooltip ?? pluginApi.manifest.metadata.defaultSettings.panelTooltip) {
        // Show the tooltip at the cursor
        root.pluginApi?.showTooltip?.(cell, text, { anchor: cursorProxy, side: tooltipDirection });
      }
    }
    onExited: root.pluginApi?.hideTooltip?.(cell, cursorProxy)
    onClicked: mouse => {
      if (mouse.button === Qt.LeftButton) {
        // Copy text
        root.pluginApi.mainInstance.copy(text, root, root.pluginApi);
      } else if (mouse.button === Qt.RightButton && (pluginApi.pluginSettings.panelContext ?? pluginApi.manifest.metadata.defaultSettings.panelContext)) {
        root.openPackageMenu(cell, Qt.point(mouse.x, mouse.y), packageID, source, name, text);
      }
    }
  }

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginL
      }
      spacing: root.theme.marginL

      NBox {
        visible: pluginApi.pluginSettings.closeButton ?? pluginApi.manifest.metadata.defaultSettings.closeButton
        Layout.fillWidth: true
        Layout.preferredHeight: title.implicitHeight + root.theme.marginM * 2

        RowLayout {
          id: title
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginS

          AtmoIcon {
            icon: "arrow-big-down-lines"
            color: root.theme.mPrimary
            pointSize: root.theme.fontSizeXL
          }

          NText {
            Layout.fillWidth: true
            text: pluginApi?.tr("panel.title")
            font.weight: root.theme.fontWeightBold
            pointSize: root.theme.fontSizeXL
            color: root.theme.mOnSurface
          }

          AtmoIconButton {
            icon: "close"
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: pluginApi.closePanel(pluginApi.panelOpenScreen)
          }
        }
      }

      NBox {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: table.implicitHeight

        ColumnLayout {
          id: table
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          // Headers
          RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: root.theme.marginS
            spacing: root.theme.marginS

            NText {
              Layout.preferredWidth: 0.4 * root.tableContentWidth
              text: pluginApi?.tr("panel.name")
              pointSize: root.theme.fontSizeL
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              horizontalAlignment: Text.AlignLeft
            }
            NText {
              Layout.preferredWidth: 0.3 * root.tableContentWidth
              text: pluginApi?.tr("panel.oldVer")
              pointSize: root.theme.fontSizeL
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              horizontalAlignment: Text.AlignHCenter
            }
            NText {
              Layout.preferredWidth: 0.3 * root.tableContentWidth
              text: pluginApi?.tr("panel.newVer")
              pointSize: root.theme.fontSizeL
              font.weight: Font.Bold
              color: root.theme.mOnSurface
              horizontalAlignment: Text.AlignHCenter
            }
          }

          // Table
          ClippingRectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Qt.alpha(root.theme.mSurface, 0.6)
            radius: root.theme.radiusL

            NListView {
              id: tableView
              anchors.fill: parent
              anchors.margins: root.theme.marginS
              model: (root.updater?.updates ?? []) ?? []
              clip: true
              spacing: root.theme.marginXS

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

                  TableTooltip {
                    theme: root.theme
                    anchors.fill: parent
                    packageID: modelData.id
                    source: modelData.source
                    name: modelData.name
                    text: modelData.name
                    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(root.screen?.name)
                  }
                }
                NText { // Old Version
                  Layout.preferredWidth: 0.3 * root.tableContentWidth
                  text: modelData.oldVer
                  pointSize: root.theme.fontSizeM
                  color: (modelData.source == "flatpak") ? root.theme.mTertiary : (modelData.source == "system") ? root.theme.mSecondary : root.theme.mPrimary
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                  maximumLineCount: 1

                  TableTooltip {
                    theme: root.theme
                    anchors.fill: parent
                    packageID: modelData.id
                    source: modelData.source
                    name: modelData.name
                    text: modelData.oldVer
                    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(root.screen?.name)
                  }
                }
                NText { // New Version
                  Layout.preferredWidth: 0.3 * root.tableContentWidth
                  text: modelData.newVer
                  pointSize: root.theme.fontSizeM
                  font.weight: (pluginApi.pluginSettings.boldVerPanel ?? pluginApi.manifest.metadata.defaultSettings.boldVerPanel) ? Font.Bold : Font.Normal
                  color: (modelData.source == "flatpak") ? root.theme.mTertiary : (modelData.source == "system") ? root.theme.mSecondary : root.theme.mPrimary
                  horizontalAlignment: Text.AlignHCenter
                  elide: Text.ElideRight
                  maximumLineCount: 1

                  TableTooltip {
                    theme: root.theme
                    anchors.fill: parent
                    packageID: modelData.id
                    source: modelData.source
                    name: modelData.name
                    text: modelData.newVer
                    tooltipDirection: root.layout?.tooltipDirection ?? BarService.getTooltipDirection(root.screen?.name)
                  }
                }
              }
            }
          }
        }
      }

      // Footer
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: footer.implicitHeight + 2 * root.theme.marginM

        ColumnLayout {
          id: footer
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginL

          RowLayout {
            spacing: root.theme.marginXL
            NButton {
              Layout.fillWidth: true
              text: pluginApi?.tr("panel.refresh")
              onClicked: {
                Logger.d("Arch Updater", "Refreshing from panel...");
                root.updater?.refresh(request => root.pluginApi?.showToast?.(root, request));
              }
            }
            NButton {
              Layout.fillWidth: true
              text: pluginApi?.tr("panel.update")
              onClicked: {
                Logger.d("Arch Updater", "Updating from panel...");
                const api = root.pluginApi;
                const updater = root.updater;
                // The panel closes on click; only the admission verdict belongs to it.
                updater?.update(request => api?.showToast?.(root, request), () => updater.backgroundFeedback);
                pluginApi.closePanel(pluginApi.panelOpenScreen);
              }
            }
            AtmoIconButton {
              icon: "settings"
              onClicked: {
                Logger.d("Arch Updater", "Opening settings from panel...");
                pluginApi.openSettings(root, {
                  closeSource: pluginApi.pluginSettings.closeOnSettings ?? pluginApi.manifest.metadata.defaultSettings.closeOnSettings
                });
              }
            }
          }
        }
      }
    }
  }
}

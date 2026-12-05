pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  property real contentPreferredWidth: 320 * root.theme.uiScaleRatio
  property real contentPreferredHeight: 400 * root.theme.uiScaleRatio

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property int activeCount: mainInstance?.activeCount ?? 0

  // Search state
  property string searchQuery: ""
  property int selectedIndex: -1

  function getFilteredHosts() {
    var hosts = root.mainInstance?.sortedHosts ?? []
    if (!root.searchQuery || root.searchQuery.trim() === "") return hosts

    var results = FuzzySort.go(root.searchQuery, hosts, {
      keys: ["host.name", "host.hostname", "host.user"],
      limit: 50
    })
    return results.map(function(r) { return r.obj })
  }

  function connectSelected() {
    var filtered = getFilteredHosts()
    if (root.selectedIndex >= 0 && root.selectedIndex < filtered.length) {
      root.mainInstance?.connectToHost(filtered[root.selectedIndex].host.name)
    }
  }

  onVisibleChanged: {
    if (visible) {
      root.searchQuery = ""
      root.selectedIndex = -1
      Qt.callLater(function() {
        if (searchInput && searchInput.inputItem) {
          searchInput.inputItem.forceActiveFocus()
        }
      })
    }
  }

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors {
        fill: parent
        margins: root.theme.marginXL
      }
      spacing: root.theme.marginL

      // ======== Header ========
      NText {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: root.theme.marginM
        text: {
          if (root.activeCount === 0) return pluginApi?.tr("panel.noActive")
          if (root.activeCount === 1) return pluginApi?.tr("bar.oneSession")
          return root.activeCount + " " + pluginApi?.tr("bar.multipleSessions")
        }
        pointSize: root.theme.fontSizeL
        font.weight: Font.DemiBold
        color: root.activeCount > 0 ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
      }

      // ======== Search input ========
      NTextInput {
        id: searchInput
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        placeholderText: pluginApi?.tr("panel.search")
        text: root.searchQuery
        onTextChanged: {
          root.searchQuery = text
          root.selectedIndex = text.length > 0 ? 0 : -1
        }

        Keys.onDownPressed: {
          var filtered = root.getFilteredHosts()
          if (filtered.length > 0) {
            root.selectedIndex = Math.min(root.selectedIndex + 1, filtered.length - 1)
          }
        }
        Keys.onUpPressed: {
          if (root.selectedIndex > 0) {
            root.selectedIndex = root.selectedIndex - 1
          }
        }
        Keys.onReturnPressed: root.connectSelected()
        Keys.onEscapePressed: {
          if (root.searchQuery !== "") {
            root.searchQuery = ""
            searchInput.text = ""
            root.selectedIndex = -1
          } else {
            if (pluginApi) pluginApi.closePanel(pluginApi.panelOpenScreen)
          }
        }
      }

      // ======== Scrollable host list ========
      NScrollView {
        id: hostScrollView
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth

        ColumnLayout {
          id: hostColumn
          width: hostScrollView.availableWidth
          spacing: root.theme.marginS

          Repeater {
            model: root.getFilteredHosts()

            delegate: NBox {
              required property var modelData
              required property int index
              Layout.fillWidth: true
              Layout.preferredHeight: hostRow.implicitHeight + root.theme.marginM * 2
              color: index === root.selectedIndex ? Qt.alpha(root.theme.mPrimary, 0.15) : root.theme.mSurfaceVariant

              RowLayout {
                id: hostRow
                anchors.fill: parent
                anchors.margins: root.theme.marginM
                spacing: root.theme.marginM

                // Status dot
                Rectangle {
                  width: 8 * root.theme.uiScaleRatio
                  height: width
                  radius: width / 2
                  color: modelData.isActive ? root.theme.mPrimary : "transparent"
                  border.width: modelData.isActive ? 0 : 1.5 * root.theme.uiScaleRatio
                  border.color: root.theme.mOnSurfaceVariant
                  opacity: modelData.isActive ? 1.0 : 0.5
                  Layout.alignment: Qt.AlignVCenter
                }

                // Host info
                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: root.theme.marginXS

                  NText {
                    text: modelData.host.name
                    pointSize: root.theme.fontSizeM
                    font.weight: modelData.isActive ? Font.DemiBold : Font.Normal
                    color: root.theme.mOnSurface
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }

                  NText {
                    text: root.mainInstance?.getHostDescription(modelData.host) ?? ""
                    pointSize: root.theme.fontSizeS
                    color: root.theme.mOnSurfaceVariant
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                  }
                }

                // Connect button
                AtmoIcon {
                  icon: "terminal"
                  pointSize: root.theme.fontSizeM
                  color: connectArea.containsMouse ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
                  Layout.alignment: Qt.AlignVCenter

                  MouseArea {
                    id: connectArea
                    anchors.fill: parent
                    anchors.margins: -root.theme.marginS
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.mainInstance?.connectToHost(modelData.host.name)
                  }
                }
              }
            }
          }

          // No hosts message
          NText {
            visible: (root.mainInstance?.hostList ?? []).length === 0 && root.mainInstance?.configLoaded
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: root.theme.marginXL
            Layout.bottomMargin: root.theme.marginXL
            text: pluginApi?.tr("panel.noHosts")
            pointSize: root.theme.fontSizeM
            color: root.theme.mOnSurfaceVariant
          }
        }
      }

      // ======== Footer ========
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        NButton {
          Layout.fillWidth: true
          text: pluginApi?.tr("panel.refresh")
          onClicked: root.mainInstance?.fullRefresh()
        }

        AtmoIconButton {
          icon: "settings"
          onClicked: pluginApi?.openSettings(root, {closeSource: true})
        }
      }
    }
  }
}

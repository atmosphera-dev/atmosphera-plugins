import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  // Plugin API
  property var pluginApi: null

  // SmartPanel integration
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool allowAttach: true

  // Preferred dimensions
  property real contentPreferredWidth: Math.round(380 * root.theme.uiScaleRatio)
  property real contentPreferredHeight: Math.round(480 * root.theme.uiScaleRatio)

  // Shortcut to service
  readonly property var service: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null

  readonly property bool defaultIncludeWallpapers:
    pluginApi?.pluginSettings?.includeWallpapers ??
    pluginApi?.manifest?.metadata?.defaultSettings?.includeWallpapers ??
    true

  property string searchQuery: ""

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // ── Header ──────────────────────────────────────────────────────────────
      NBox {
        id: headerBox
        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + root.theme.margin2M

        RowLayout {
          id: headerRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          AtmoIcon {
            icon: pluginApi?.pluginSettings?.icon || "bookmark"
            pointSize: root.theme.fontSizeXXL
            color: root.theme.mPrimary
          }

          NLabel {
            label: pluginApi?.tr("panel.title")
            Layout.fillWidth: true
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "settings"
            tooltipText: I18n.tr("tooltips.open-settings")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: root.pluginApi?.openSettings(root)
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "close"
            tooltipText: I18n.tr("common.close")
            baseSize: root.theme.baseWidgetSize * 0.8
            onClicked: pluginApi?.closePanel(pluginApi.panelOpenScreen)
          }
        }
      }

      // ── Save bar ─────────────────────────────────────────────────────────────
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: saveRow.implicitHeight + root.theme.margin2M

        RowLayout {
          id: saveRow
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          NTextInput {
            id: saveInput
            tooltipApi: root.pluginApi
            Layout.fillWidth: true
            placeholderText: pluginApi?.tr("panel.save-placeholder")
            Keys.onReturnPressed: {
              if (saveBtn.enabled) saveBtn.clicked()
            }
          }

          NButton {
            id: saveBtn
            text: pluginApi?.tr("panel.save-button")
            icon: "bookmark-plus"
            enabled: saveInput.text.trim() !== "" && !(service?.isBusy ?? false)
            onClicked: {
              var name = saveInput.text.trim()
              var err = service?.validateName(name) || ""
              if (err) { saveError.text = err; return }
              service?.saveProfile(name, function(ok, msg) {
                if (ok) {
                  saveInput.text = ""
                  saveError.text = ""
                } else {
                  saveError.text = msg
                }
              }, root.pluginApi)
            }
          }
        }
      }

      NText {
        id: saveError
        visible: text !== ""
        color: root.theme.mError
        pointSize: root.theme.fontSizeS
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        Layout.leftMargin: root.theme.marginS
      }

      // ── Search filter ─────────────────────────────────────────────────────────
      NTextInput {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        placeholderText: pluginApi?.tr("panel.search-placeholder")
        inputIconName: "search"
        visible: (service?.profiles?.length ?? 0) > 0
        onTextChanged: root.searchQuery = text
      }

      // ── Profile list ─────────────────────────────────────────────────────────
      NScrollView {
        id: profileScrollView
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalPolicy: ScrollBar.AlwaysOff
        verticalPolicy: ScrollBar.AsNeeded
        reserveScrollbarSpace: false
        gradientColor: root.theme.mSurface

        ColumnLayout {
          id: listColumn
          width: profileScrollView.availableWidth
          spacing: root.theme.marginM

          // Empty state
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: emptyCol.implicitHeight + root.theme.margin2XL
            visible: (service?.profiles?.length ?? 0) === 0

            ColumnLayout {
              id: emptyCol
              anchors.centerIn: parent
              spacing: root.theme.marginM

              AtmoIcon {
                icon: "bookmark-off"
                pointSize: root.theme.fontSizeXXL * 2
                color: root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: pluginApi?.tr("panel.empty")
                pointSize: root.theme.fontSizeM
                color: root.theme.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.maximumWidth: Math.round(260 * root.theme.uiScaleRatio)
              }
            }
          }

          // Profile rows
          Repeater {
            model: {
              var all = service?.profiles ?? []
              if (root.searchQuery.trim() === "") return all
              var q = root.searchQuery.toLowerCase()
              return all.filter(function(p) { return p.toLowerCase().indexOf(q) !== -1 })
            }

            delegate: ProfileRow {
              profileName: modelData
              includeWallpapers: root.defaultIncludeWallpapers
              service: root.service
              pluginApi: root.pluginApi
              panelRef: root
              Layout.fillWidth: true
            }
          }
        }
      }
    }
  }

  // Refresh list each time the panel opens
  onVisibleChanged: {
    if (visible)
      service?.listProfiles()
  }
}

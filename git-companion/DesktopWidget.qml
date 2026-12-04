import QtQuick
import QtQuick.Layouts
import qs.Modules.DesktopWidgets
import qs.Widgets

DraggableDesktopWidget {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  readonly property var cfg: pluginApi?.pluginSettings ?? ({})
  readonly property var defaults: pluginApi?.manifest?.metadata?.defaultSettings ?? ({})
  readonly property string platform: cfg.platform ?? defaults.platform
  readonly property var main: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  property string selectedRepo: cfg.selectedRepo ?? defaults.selectedRepo
  property string requestLabel: platform === 'gitlab' ? pluginApi?.tr("panel.mr") : pluginApi?.tr("panel.pr")
  property string text: pluginApi?.tr("desktop.text", {
                                        issues: main?.issuesCount ?? 0,
                                        requestCount: main?.prsCount ?? 0,
                                        requestLabel
                                      })
  property var pluginApi: null

  implicitHeight: 120
  implicitWidth: 200

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.theme.marginL
    spacing: root.theme.marginS

    AtmoIcon {
      Layout.alignment: Qt.AlignHCenter
      icon: root.platform === 'gitlab' ? 'brand-gitlab' : "brand-github"
      pointSize: root.theme.fontSizeXXL
    }
    NText {
      Layout.alignment: Qt.AlignHCenter
      font.pointSize: root.theme.fontSizeM
      text: root.selectedRepo
    }
    NText {
      Layout.alignment: Qt.AlignHCenter
      color: root.theme.mOnSurfaceVariant
      font.pointSize: root.theme.fontSizeS
      text: root.text
    }
  }
}

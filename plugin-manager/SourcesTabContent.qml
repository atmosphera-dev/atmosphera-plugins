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

  // List of plugin sources
  ColumnLayout {
    spacing: root.theme.marginM
    Layout.fillWidth: true

    Repeater {
      id: pluginSourcesRepeater
      model: PluginRegistry.pluginSources || []

      delegate: NBox {
        required property int index
        required property var modelData
        Layout.fillWidth: true
        implicitHeight: sourceRow.implicitHeight + root.theme.margin2L
        color: root.theme.mSurface

        RowLayout {
          id: sourceRow
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginM

          AtmoIcon {
            icon: "brand-github"
            pointSize: root.theme.fontSizeL
          }

          ColumnLayout {
            spacing: root.theme.marginXS
            Layout.fillWidth: true

            NText {
              text: modelData.name
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            NText {
              text: modelData.url
              font.pointSize: root.theme.fontSizeXS
              color: root.theme.mOnSurfaceVariant
              Layout.fillWidth: true
              elide: Text.ElideRight
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "trash"
            tooltipText: pluginApi?.tr("panel.uninstall")
            visible: index !== 0
            baseSize: root.theme.baseWidgetSize * 0.7
            onClicked: {
              PluginRegistry.removePluginSource(modelData.url);
            }
          }

          NToggle {
            checked: modelData.enabled !== false
            baseSize: root.theme.baseWidgetSize * 0.7
            onToggled: checked => {
              PluginRegistry.setSourceEnabled(modelData.url, checked);
              PluginService.refreshAvailablePlugins();
            }
          }
        }
      }
    }
  }

  // Add custom repository
  NButton {
    text: I18n.tr("panels.plugins.sources-add-custom")
    icon: "plus"
    onClicked: {
      addSourceDialog.open();
    }
    Layout.fillWidth: true
  }

  // Add source dialog
  Popup {
    id: addSourceDialog
    parent: Overlay.overlay
    modal: true
    dim: false
    anchors.centerIn: parent
    width: Math.round(500 * root.theme.uiScaleRatio)
    padding: root.theme.marginL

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
        label: I18n.tr("panels.plugins.sources-add-dialog-title")
        description: I18n.tr("panels.plugins.sources-add-dialog-description")
      }

      NTextInput {
        id: sourceNameInput
        label: I18n.tr("panels.plugins.sources-add-dialog-name")
        placeholderText: I18n.tr("panels.plugins.sources-add-dialog-name-placeholder")
        Layout.fillWidth: true
      }

      NTextInput {
        id: sourceUrlInput
        label: I18n.tr("panels.plugins.sources-add-dialog-url")
        placeholderText: "https://github.com/user/repo"
        Layout.fillWidth: true
      }

      RowLayout {
        spacing: root.theme.marginM
        Layout.fillWidth: true

        Item {
          Layout.fillWidth: true
        }

        NButton {
          text: pluginApi?.tr("panel.cancel")
          onClicked: addSourceDialog.close()
        }

        NButton {
          text: I18n.tr("common.add")
          backgroundColor: root.theme.mPrimary
          textColor: root.theme.mOnPrimary
          enabled: sourceNameInput.text.length > 0 && sourceUrlInput.text.length > 0
          onClicked: {
            if (PluginRegistry.addPluginSource(sourceNameInput.text, sourceUrlInput.text)) {
              PluginService.refreshAvailablePlugins();
              addSourceDialog.close();
              sourceNameInput.text = "";
              sourceUrlInput.text = "";
            }
          }
        }
      }
    }
  }

  // Listen to plugin registry changes
  Connections {
    target: PluginRegistry

    function onPluginsChanged() {
      pluginSourcesRepeater.model = undefined;
      Qt.callLater(function () {
        pluginSourcesRepeater.model = Qt.binding(function () {
          return PluginRegistry.pluginSources || [];
        });
      });
    }
  }
}

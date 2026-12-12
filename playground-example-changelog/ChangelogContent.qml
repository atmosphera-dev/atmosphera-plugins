// SPDX-License-Identifier: GPL-3.0-only
// Adapted from Atmosphera Modules/Panels/Changelog/ChangelogContent.qml.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "PortalPaths.js" as PortalPaths
import qs.Commons
import qs.Services
import qs.Widgets

ColumnLayout {
  id: contentRoot
  required property var theme
  spacing: theme.marginM

  readonly property string currentVersion: Version.currentVersion
  readonly property string previousVersion: Version.previousVersion
  readonly property bool hasPreviousVersion: previousVersion && previousVersion.length > 0
  readonly property string releaseContent: Version.releaseContent || ""

  function colorizeHeaders(text) {
    if (!text)
      return "";
    const color = theme.mPrimary;
    return text.replace(/^# (.*)$/gm, `<br/><h1 style="color:${color}">$1</h1><br/>`).replace(/^## (.*)$/gm, `<br/><h2 style="color:${color}">$1</h2><br/>`);
  }

  readonly property string subtitleText: hasPreviousVersion ? I18n.tr("changelog.panel.subtitle-updated", {
                                                                        "previousVersion": previousVersion
                                                                      }) : I18n.tr("changelog.panel.subtitle-fresh")

  RowLayout {
    Layout.fillWidth: true
    spacing: contentRoot.theme.marginM

    AtmoIcon {
      icon: Icon.changelog
      color: contentRoot.theme.mPrimary
      pointSize: contentRoot.theme.fontSizeXXL
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: contentRoot.theme.marginXS

      NText {
        text: I18n.tr("changelog.panel.title", {
                        "version": currentVersion || Version.currentVersion
                      })
        pointSize: contentRoot.theme.fontSizeXL
        font.weight: contentRoot.theme.fontWeightBold
        color: contentRoot.theme.mPrimary
        wrapMode: Text.WordWrap
      }

      NText {
        text: subtitleText
        color: contentRoot.theme.mOnSurface
        opacity: contentRoot.theme.opacityMedium
        wrapMode: Text.WordWrap
      }
    }
  }

  Rectangle {
    clip: true
    Layout.fillWidth: true
    color: Qt.alpha(contentRoot.theme.mPrimary, 0.08)
    radius: contentRoot.theme.radiusS
    border.color: contentRoot.theme.mPrimary
    border.width: contentRoot.theme.borderS

    RowLayout {
      anchors.fill: parent
      anchors.margins: contentRoot.theme.marginM
      spacing: contentRoot.theme.marginS

      NText {
        text: hasPreviousVersion ? previousVersion : I18n.tr("changelog.panel.version-new-user")
        font.weight: contentRoot.theme.fontWeightSemiBold
        color: contentRoot.theme.mPrimary
      }

      AtmoIcon {
        icon: Icon.uiArrowRight
        color: contentRoot.theme.mPrimary
      }

      NText {
        text: currentVersion || Version.currentVersion
        font.weight: contentRoot.theme.fontWeightSemiBold
        color: contentRoot.theme.mPrimary
      }
    }
  }

  NDivider {
    Layout.fillWidth: true
  }

  NScrollView {
    id: releaseScrollView
    Layout.fillWidth: true
    Layout.fillHeight: true
    horizontalPolicy: ScrollBar.AlwaysOff
    verticalPolicy: ScrollBar.AsNeeded
    padding: 0

    ColumnLayout {
      width: releaseScrollView.availableWidth
      spacing: contentRoot.theme.marginM

      NImageText {
        Layout.fillWidth: true
        visible: releaseContent.length > 0
        text: contentRoot.colorizeHeaders(releaseContent)
        baseUrl: PortalPaths.pathToUri(Version.changelogPath).uri || ""
        wrapMode: Text.WordWrap
        format: "markdown"
        color: contentRoot.theme.mOnSurface
      }

      NText {
        visible: releaseContent.length === 0
        text: I18n.tr("changelog.panel.empty")
        color: contentRoot.theme.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }
    }
  }
}

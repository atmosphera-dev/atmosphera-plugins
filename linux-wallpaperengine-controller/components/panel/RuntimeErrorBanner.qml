import QtQuick
import QtQuick.Layouts
import Quickshell

import qs.Widgets

Rectangle {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  property var mainInstance: null
  property bool errorDetailsExpanded: false

  signal errorDetailsExpandedRequested(bool value)
  signal dismissRequested()

  function copiedErrorText() {
    const summary = String(mainInstance?.lastError || "").trim();
    const details = String(mainInstance?.lastErrorDetails || "").trim();
    if (details.length === 0) {
      return summary;
    }
    return summary + "\n\n" + details;
  }

  visible: !!(mainInstance?.lastError && mainInstance.lastError.length > 0)
  Layout.fillWidth: true
  implicitHeight: errorBannerContent.implicitHeight + root.theme.marginS * 2
  Layout.preferredHeight: implicitHeight
  radius: root.theme.radiusM
  color: Qt.alpha(root.theme.mError, 0.08)
  border.width: root.theme.borderS
  border.color: Qt.alpha(root.theme.mError, 0.32)

  ColumnLayout {
    id: errorBannerContent
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: root.theme.marginS
    anchors.rightMargin: root.theme.marginS
    anchors.topMargin: root.theme.marginS
    spacing: root.theme.marginXS

    RowLayout {
      Layout.fillWidth: true

      AtmoIcon {
        icon: "alert-triangle"
        pointSize: root.theme.fontSizeL
        color: root.theme.mError
      }

      NText {
        text: pluginApi?.tr("panel.errorBannerTitle")
        color: root.theme.mError
        font.weight: Font.Bold
      }

      Item { Layout.fillWidth: true }

      AtmoIconButton {
        tooltipApi: root.pluginApi
        icon: "copy"
        tooltipText: pluginApi?.tr("panel.errorCopy")
        onClicked: {
          const text = root.copiedErrorText();
          if (text.length === 0) {
            return;
          }
          Quickshell.clipboardText = text;
          root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("panel.title"), description: pluginApi?.tr("panel.errorCopied"), icon: "copy" });
        }
      }

      NButton {
        text: root.errorDetailsExpanded
          ? pluginApi?.tr("panel.errorHideDetails")
          : pluginApi?.tr("panel.errorShowDetails")
        icon: root.errorDetailsExpanded ? "chevron-up" : "chevron-down"
        onClicked: root.errorDetailsExpandedRequested(!root.errorDetailsExpanded)
      }

      AtmoIconButton {
        tooltipApi: root.pluginApi
        icon: "x"
        tooltipText: pluginApi?.tr("panel.errorDismiss")
        onClicked: root.dismissRequested()
      }
    }

    NText {
      Layout.fillWidth: true
      text: mainInstance?.lastError ?? ""
      color: root.theme.mOnSurface
      wrapMode: Text.WordWrap
      font.weight: Font.Medium
    }

    Rectangle {
      visible: root.errorDetailsExpanded && (mainInstance?.lastErrorDetails ?? "").length > 0
      Layout.fillWidth: true
      Layout.preferredHeight: 136 * root.theme.uiScaleRatio
      radius: root.theme.radiusS
      color: Qt.alpha(root.theme.mSurface, 0.55)
      border.width: root.theme.borderS
      border.color: Qt.alpha(root.theme.mError, 0.18)

      NScrollView {
        anchors.fill: parent
        anchors.margins: root.theme.marginXS
        showScrollbarWhenScrollable: true
        gradientColor: "transparent"

        NText {
          width: parent.width
          text: mainInstance?.lastErrorDetails ?? ""
          color: root.theme.mOnSurface
          wrapMode: Text.WrapAnywhere
        }
      }
    }
  }
}

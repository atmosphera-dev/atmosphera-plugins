pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Widgets

Popup {
  readonly property var theme: pluginApi?.theme ?? null
  id: root
  modal: true
  dim: false
  closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
  anchors.centerIn: Overlay.overlay

  property var pluginApi: null
  property var mainInstance: null
  property var screen: null
  property var sessions: []
  readonly property real maxHeight: (screen ? screen.height : 800) * 0.5
  readonly property real rowHeight: 44 * root.theme.uiScaleRatio

  signal sessionSelected(string sessionId)

  implicitWidth: Math.min(680 * root.theme.uiScaleRatio, (screen ? screen.width * 0.7 : 680))
  implicitHeight: Math.min(Math.max(sessions.length * rowHeight, rowHeight) + headerHeight + padding * 2, maxHeight)
  padding: root.theme.marginM

  readonly property real headerHeight: 32 * root.theme.uiScaleRatio

  background: Rectangle {
    radius: root.theme.radiusL
    color: root.theme.mSurface
    border.color: root.theme.mPrimary
    border.width: root.theme.borderM
  }

  contentItem: ColumnLayout {
    spacing: 0

    RowLayout {
      Layout.fillWidth: true
      Layout.preferredHeight: root.headerHeight

      NText {
        text: pluginApi?.tr("panel.sessions")
        pointSize: root.theme.fontSizeM
        font.weight: root.theme.fontWeightBold
        color: root.theme.mOnSurface
        Layout.fillWidth: true
      }

      NText {
        text: root.sessions.length > 0 ? root.sessions.length + " sessions" : ""
        pointSize: root.theme.fontSizeXXS
        color: root.theme.mOnSurfaceVariant
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
      color: root.theme.mOutline
      Layout.bottomMargin: root.theme.marginS
    }

    NScrollView {
      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPolicy: ScrollBar.AlwaysOff

      ColumnLayout {
        width: parent ? parent.availableWidth : root.width
        spacing: root.theme.marginXXS

        Repeater {
          model: root.sessions

          ItemDelegate {
            required property int index
            required property var modelData
            Layout.fillWidth: true
            Layout.preferredHeight: root.rowHeight
            background: Rectangle {
              radius: root.theme.radiusM
              color: hovered ? Qt.alpha(root.theme.mPrimary, 0.08) : "transparent"
            }
            onClicked: {
              root.sessionSelected(modelData.id);
              root.close();
            }

            contentItem: RowLayout {
              spacing: root.theme.marginM

              NText {
                text: String(index + 1) + "."
                pointSize: root.theme.fontSizeS
                font.weight: root.theme.fontWeightSemiBold
                color: root.theme.mPrimary
                Layout.preferredWidth: 30 * root.theme.uiScaleRatio
              }

              NText {
                text: modelData.title || modelData.preview || modelData.id?.substring(0, 8) || "Session"
                pointSize: root.theme.fontSizeS
                font.weight: root.theme.fontWeightSemiBold
                color: root.theme.mOnSurface
                elide: Text.ElideRight
                Layout.fillWidth: true
              }

              NText {
                text: _relativeTime(modelData.started_at)
                pointSize: root.theme.fontSizeXXS
                color: root.theme.mOnSurfaceVariant
                Layout.preferredWidth: 48 * root.theme.uiScaleRatio
              }
            }
          }
        }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true
          visible: root.sessions.length === 0

          NText {
            anchors.centerIn: parent
            text: pluginApi?.tr("panel.noSessions")
            pointSize: root.theme.fontSizeS
            color: root.theme.mOnSurfaceVariant
          }
        }
      }
    }
  }

  function _relativeTime(ts) {
    if (!ts || ts <= 0) return "";
    var diff = Date.now() - ts * 1000;
    var minutes = Math.floor(diff / 60000);
    if (minutes < 1) return "now";
    if (minutes < 60) return minutes + "m";
    var hours = Math.floor(minutes / 60);
    if (hours < 24) return hours + "h";
    return Math.floor(hours / 24) + "d";
  }

  function openNear(_buttonItem) {
    open();
  }
}

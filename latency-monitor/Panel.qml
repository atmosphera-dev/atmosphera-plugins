pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 400 * root.theme.uiScaleRatio
  readonly property real maxHeight: 540 * root.theme.uiScaleRatio
  property real contentPreferredHeight: Math.min(contentColumn.implicitHeight + root.theme.marginL * 2, maxHeight)
  property bool panelReady: false
  readonly property bool allowAttach: true

  Behavior on contentPreferredHeight {
    enabled: panelReady
    NumberAnimation {
      duration: 180
      easing.type: Easing.InOutCubic
    }
  }

  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var hosts: mainInstance?.hosts ?? []
  readonly property int thresholdGood: mainInstance?.thresholdGood ?? 20
  readonly property int thresholdWarning: mainInstance?.thresholdWarning ?? 70

  property int _activeHost: 0
  property int _windowMinutes: 30     // 10 | 30 | 60

  readonly property var _host: hosts[_activeHost] ?? null

  readonly property var _currentSamples: {
    void (_host?.samples);
    return _host ? _host.samplesInWindow(_windowMinutes) : [];
  }

  readonly property var _currentRtts: _currentSamples.map(s => s.rtt)

  function statusColor(status) {
    switch (status) {
    case "good":
      return mainInstance?.colorGood ?? root.theme.mOnSurface;
    case "warning":
      return mainInstance?.colorWarning ?? root.theme.mOnSurface;
    case "critical":
      return mainInstance?.colorCritical ?? root.theme.mOnSurface;
    default:
      return "onSurface";
    }
  }

  function _threshY(thresh, maxVal, h) {
    if (maxVal <= 0 || h <= 0)
      return -1;
    const pad = maxVal * 0.12;                  // curvePadding
    const norm = (thresh + pad) / (maxVal + pad * 2);
    return h * (1.0 - norm);                         // flip: y=0 is top
  }

  anchors.fill: parent

  Rectangle {
    id: panelContainer
    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: contentColumn
      anchors {
        fill: parent
        margins: root.theme.marginL
      }
      spacing: root.theme.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        AtmoIcon {
          icon: "cloud"
          pointSize: root.theme.fontSizeXL
          color: root.theme.mPrimary
          Layout.alignment: Qt.AlignVCenter
        }
        NText {
          text: pluginApi?.tr("panel.title")
          pointSize: root.theme.fontSizeL
          font.weight: Font.Bold
          color: root.theme.mOnSurface
          Layout.alignment: Qt.AlignVCenter
        }
        Item {
          Layout.fillWidth: true
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "settings"
          tooltipText: pluginApi?.tr("menu.settings")
          onClicked: pluginApi?.openSettings(root, {closeSource: true})
          Layout.alignment: Qt.AlignVCenter
        }
        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "x"
          tooltipText: pluginApi?.tr("panel.close")
          onClicked: {
            const s = pluginApi?.panelOpenScreen;
            if (s)
              pluginApi.closePanel(s);
          }
          Layout.alignment: Qt.AlignVCenter
        }
      }

      Repeater {
        model: hosts

        delegate: RowLayout {
          id: rootHostLayout
          required property int index
          required property var modelData

          Layout.fillWidth: true

          NButton {
            tooltipApi: root.pluginApi
            text: modelData.name
            fontSize: root.theme.fontSizeXS
            backgroundColor: root._activeHost == index ? root.theme.mPrimary : root.theme.mSecondary
            tooltipText: modelData.address
            onClicked: {
              root._activeHost = index;
            }
            opacity: index === root._activeHost ? 1.0 : 0.5
          }
          Item {
            Layout.fillWidth: true
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            Repeater {
              model: [
                {
                  labelKey: "panel.timings.1h",
                  avg: rootHostLayout.modelData.avg60m ?? -1
                },
                {
                  labelKey: "panel.timings.30m",
                  avg: rootHostLayout.modelData.avg30m ?? -1
                },
                {
                  labelKey: "panel.timings.10m",
                  avg: rootHostLayout.modelData.avg10m ?? -1
                },
                {
                  labelKey: "panel.timings.last",
                  avg: rootHostLayout.modelData.lastRtt ?? -1
                },
              ]

              delegate: Rectangle {
                id: tagRoot
                required property var modelData
                readonly property int rtt: Math.round(modelData.avg)
                readonly property var accentColor: root.statusColor(rootHostLayout.modelData.rttToStatus(rtt))

                implicitWidth: timeoutLabel.implicitWidth + root.theme.marginM * 2
                implicitHeight: timeoutLabel.implicitHeight + root.theme.marginXS * 2

                radius: root.theme.radiusS
                color: Qt.alpha(root.theme.mError, 0.12)
                border.color: accentColor
                border.width: root.theme.marginXXS
                opacity: rootHostLayout.index === root._activeHost ? 1.0 : 0.5

                NText {
                  id: timeoutLabel
                  anchors.centerIn: parent
                  text: `${rtt}ms`
                  pointSize: root.theme.fontSizeXS
                  color: accentColor
                }

                property var tooltipText: pluginApi?.tr(modelData.labelKey)
                property bool hovered: false
                signal entered
                signal exited

                MouseArea {
                  id: mouseArea
                  anchors.fill: parent
                  enabled: tagRoot.enabled
                  hoverEnabled: true
                  cursorShape: tagRoot.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                  onEntered: {
                    tagRoot.hovered = tagRoot.enabled ? true : false;
                    tagRoot.entered();
                    if (tagRoot.hovered && tagRoot.tooltipText && (!Array.isArray(tagRoot.tooltipText) || tagRoot.tooltipText.length > 0)) {
                      root.pluginApi?.showTooltip?.(tagRoot, tagRoot.tooltipText);
                    }
                  }
                  onExited: {
                    tagRoot.hovered = false;
                    tagRoot.exited();
                    root.pluginApi?.hideTooltip?.(tagRoot);
                  }
                  onCanceled: {
                    tagRoot.hovered = false;
                    root.pluginApi?.hideTooltip?.(tagRoot);
                  }
                }
              }
            }
          }
        }
      }

      NDivider {
        Layout.fillWidth: true
        opacity: 0.4
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginXS

        NTabBar {
          id: windowBar
          Layout.fillWidth: true
          currentIndex: root._windowMinutes === 10 ? 0 : root._windowMinutes === 30 ? 1 : 2
          color: "transparent"

          Repeater {
            model: [
              {
                label: pluginApi?.tr("panel.timings.10m"),
                value: 10
              },
              {
                label: pluginApi?.tr("panel.timings.30m"),
                value: 30
              },
              {
                label: pluginApi?.tr("panel.timings.1h"),
                value: 60
              },
            ]

            delegate: NTabButton {
              required property var modelData
              required property int index

              text: modelData.label ?? ""
              tabIndex: index
              checked: root._windowMinutes === modelData.value
              onClicked: root._windowMinutes = modelData.value
            }
          }
        }
      }

      Item {
        Layout.fillWidth: true
        implicitHeight: 140 * root.theme.uiScaleRatio + timeRow.implicitHeight + root.theme.marginXS

        Item {
          id: graphArea
          anchors {
            left: parent.left
            right: parent.right
            top: parent.top
          }
          height: 140 * root.theme.uiScaleRatio

          NGraph {
            id: graph
            anchors.fill: parent

            values: root._currentRtts
            minValue: 0
            maxValue: root._currentRtts.length > 0 ? Math.max(...root._currentRtts, root.thresholdWarning) * 1.15 : root.thresholdWarning * 1.15
            animateScale: true
            fill: true
            updateInterval: (mainInstance?.intervalSeconds ?? 5) * 1000

            color: root.statusColor(root._host?.status ?? "unknown")
          }

          Repeater {
            model: [
              {
                thresh: root.thresholdGood,
                color: mainInstance?.colorGood ?? root.theme.mOnSurface
              },
              {
                thresh: root.thresholdWarning,
                color: mainInstance?.colorWarning ?? root.theme.mOnSurface
              },
            ]
            delegate: Item {
              required property var modelData
              anchors {
                left: parent.left
                right: parent.right
              }

              readonly property real _y: root._threshY(modelData.thresh, graph.maxValue, graph.height)
              readonly property color _col: modelData.color

              visible: _y >= 0 && _y <= graph.height
              y: _y

              Row {
                anchors {
                  left: parent.left
                  right: labelBox.left
                  rightMargin: root.theme.marginXS
                }
                spacing: root.theme.marginXS
                Repeater {
                  model: Math.ceil(parent.width / 7)
                  delegate: Rectangle {
                    width: root.theme.marginS
                    height: 1
                    color: Qt.alpha(parent.parent.parent._col, 0.40)
                  }
                }
              }

              Rectangle {
                id: labelBox
                anchors.right: parent.right
                y: -height / 2
                implicitWidth: threshLabel.implicitWidth + root.theme.marginXS * 2
                implicitHeight: threshLabel.implicitHeight + 2
                radius: root.theme.radiusXS
                color: Qt.alpha(parent._col, 0.12)
                NText {
                  id: threshLabel
                  anchors.centerIn: parent
                  text: modelData.thresh + "ms"
                  pointSize: root.theme.fontSizeXS * 0.85
                  color: parent.parent._col
                }
              }
            }
          }

          MouseArea {
            id: graphHover
            anchors.fill: parent
            hoverEnabled: true

            readonly property int _idx: {
              const n = root._currentSamples.length;
              if (n < 2 || !containsMouse)
                return -1;
              return Math.max(0, Math.min(n - 1, Math.round(mouseX / width * (n - 1))));
            }
            readonly property var _sample: _idx >= 0 ? root._currentSamples[_idx] : null

            Rectangle {
              visible: graphHover._idx >= 0
              x: graphHover._idx >= 0 ? (graphHover._idx / Math.max(root._currentSamples.length - 1, 1)) * parent.width - width / 2 : 0
              width: 1
              height: parent.height
              color: Qt.alpha(root.theme.mOnSurface, 0.25)

              Rectangle {
                readonly property string _label: {
                  const s = graphHover._sample;
                  if (!s)
                    return "";
                  const d = new Date(s.ts);
                  const hms = d.getHours().toString().padStart(2, "0") + ":" + d.getMinutes().toString().padStart(2, "0") + ":" + d.getSeconds().toString().padStart(2, "0");
                  return `${s.rtt}ms · ${hms}`;
                }

                readonly property real _rawX: -(implicitWidth / 2)
                x: Math.max(-parent.x, Math.min(graphArea.width - parent.x - implicitWidth, _rawX))
                y: root.theme.marginXS

                implicitWidth: bubbleText.implicitWidth + root.theme.marginS * 2
                implicitHeight: bubbleText.implicitHeight + root.theme.marginXS * 2
                radius: root.theme.radiusS
                color: root.theme.mSurfaceVariant
                border.color: Qt.alpha(root.theme.mOnSurface, 0.15)
                border.width: root.theme.marginM

                NText {
                  id: bubbleText
                  anchors.centerIn: parent
                  text: parent._label
                  pointSize: root.theme.fontSizeXS
                  color: root.theme.mOnSurface
                }
              }
            }
          }
        }

        Row {
          id: timeRow
          anchors {
            left: parent.left
            right: parent.right
            top: graphArea.bottom
            topMargin: root.theme.marginXS
          }
          visible: root._currentSamples.length >= 2

          Repeater {
            model: 3   // start · mid · end
            delegate: Item {
              required property int index
              width: timeRow.width / 3
              height: timeLabel.implicitHeight

              readonly property int _sIdx: {
                const n = root._currentSamples.length;
                if (n < 2)
                  return -1;
                return index === 0 ? 0 : index === 1 ? Math.floor(n / 2) : n - 1;
              }

              NText {
                id: timeLabel
                anchors.horizontalCenter: parent.horizontalCenter
                visible: parent._sIdx >= 0

                text: {
                  const s = root._currentSamples[parent._sIdx];
                  if (!s)
                    return "";
                  const d = new Date(s.ts);
                  return d.getHours().toString().padStart(2, "0") + ":" + d.getMinutes().toString().padStart(2, "0");
                }
                pointSize: root.theme.fontSizeXS * 0.85
                color: Qt.alpha(root.theme.mSecondary, 0.6)
              }
            }
          }
        }
      }
    }
  }
}

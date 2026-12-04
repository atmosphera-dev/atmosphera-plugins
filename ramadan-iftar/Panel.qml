pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null

  readonly property var geometryPlaceholder: panelContainer
  property real contentPreferredWidth: 360 * root.theme.uiScaleRatio
  readonly property real maxHeight: 580 * root.theme.uiScaleRatio
  property real contentPreferredHeight: Math.min(contentColumn.implicitHeight + root.theme.marginL * 2, maxHeight)
  readonly property bool allowAttach: true

  anchors.fill: parent

  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  readonly property bool use12h: Settings.data.location.use12hourFormat;

  // Shared state from Main.qml
  readonly property var mainInstance: pluginApi?.mainInstance?.settingsConsumerFor(pluginApi.settingsContext) ?? null
  readonly property var prayerTimings: mainInstance?.prayerTimings ?? null
  readonly property bool isRamadan: mainInstance ? mainInstance.isRamadan : false
  readonly property bool isLoading: mainInstance ? mainInstance.isLoading : false
  readonly property bool hasError: mainInstance ? mainInstance.hasError : false
  readonly property string errorMessage: mainInstance ? mainInstance.errorMessage : ""
  readonly property int secondsToIftar: mainInstance ? mainInstance.secondsToIftar : -1
  readonly property bool iftarPassed: mainInstance ? mainInstance.iftarPassed : false
  readonly property string hijriDateStr: mainInstance ? mainInstance.hijriDateStr : ""
  readonly property int hijriMonth: mainInstance ? mainInstance.hijriMonth : 0
  readonly property int hijriYear: mainInstance ? mainInstance.hijriYear : 0
  readonly property string hijriMonthName: mainInstance ? mainInstance.hijriMonthName : ""
  readonly property string gregorianDateStr: mainInstance ? mainInstance.gregorianDateStr : ""

  // Update countdown every second in panel
  Timer {
    interval: 1000
    running: secondsToIftar > 0
    repeat: true
    onTriggered: mainInstance?.updateCountdown()
  }

  function formatTime(rawTime) {
    if (!rawTime) return "--:--";
    if (!use12h) return rawTime;
    const parts = rawTime.split(":");
    let h = parseInt(parts[0]);
    const m = parts[1];
    const ampm = h >= 12 ? "PM" : "AM";
    h = h % 12 || 12;
    return `${h}:${m} ${ampm}`;
  }

  function formatCountdown(secs) {
    if (secs <= 0) return "";
    const h = Math.floor(secs / 3600);
    const m = Math.floor((secs % 3600) / 60);
    const s = secs % 60;
    if (h > 0) return `${h}h ${m.toString().padStart(2, "0")}m ${s.toString().padStart(2, "0")}s`;
    if (m > 0) return `${m}m ${s.toString().padStart(2, "0")}s`;
    return `${s}s`;
  }

  // Ordered list of prayer names to display
  readonly property var prayerOrder: [
    { key: "Imsak",   labelKey: "panel.suhoor",   icon: "moon",    highlight: "suhoor" },
    { key: "Fajr",    labelKey: "panel.fajr",     icon: "sunrise", highlight: "" },
    { key: "Sunrise", labelKey: "panel.sunrise",  icon: "sun",     highlight: "" },
    { key: "Dhuhr",   labelKey: "panel.dhuhr",    icon: "sun-high",highlight: "" },
    { key: "Asr",     labelKey: "panel.asr",      icon: "sun-low", highlight: "" },
    { key: "Maghrib", labelKey: "panel.iftar",    icon: "sunset",  highlight: "iftar" },
    { key: "Isha",    labelKey: "panel.isha",      icon: "moon-stars", highlight: "" }
  ]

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

      // Header
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginM

        AtmoIcon {
          icon: "moon-stars"
          pointSize: root.theme.fontSizeXL
          color: root.theme.mPrimary
          Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
          spacing: 0

          NText {
            text: pluginApi?.tr("panel.title") || "Prayer Times"
            pointSize: root.theme.fontSizeL
            font.weight: Font.Bold
            color: root.theme.mOnSurface
          }

          NText {
            visible: hijriDateStr !== ""
            text: hijriDateStr !== "" ? `${hijriMonthName} ${hijriYear} AH` : ""
            pointSize: root.theme.fontSizeS
            color: isRamadan ? root.theme.mPrimary : root.theme.mSecondary
          }
        }

        Item { Layout.fillWidth: true }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "refresh"
          tooltipText: pluginApi?.tr("panel.refresh") || "Refresh"
          enabled: !isLoading
          onClicked: mainInstance?.fetchPrayerTimes()
          Layout.alignment: Qt.AlignVCenter
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "settings"
          tooltipText: pluginApi?.tr("menu.settings") || "Settings"
          onClicked: pluginApi?.openSettings(root, {closeSource: true})
          Layout.alignment: Qt.AlignVCenter
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: "x"
          tooltipText: pluginApi?.tr("panel.close") || "Close"
          onClicked: {
            const screen = pluginApi?.panelOpenScreen;
            if (screen) pluginApi.closePanel(screen);
          }
          Layout.alignment: Qt.AlignVCenter
        }
      }

      // Date
      NText {
        visible: gregorianDateStr !== ""
        text: gregorianDateStr
        pointSize: root.theme.fontSizeS
        color: root.theme.mSecondary
      }

      NDivider {
        Layout.fillWidth: true;
        visible: prayerTimings === null
      }

      // Countdown or past-Iftar message
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: countdownColumn.implicitHeight + root.theme.marginM * 2
        color: iftarPassed ? root.theme.mSurfaceVariant : Qt.alpha(root.theme.mPrimary, 0.12)
        radius: root.theme.radiusL
        visible: prayerTimings !== null

        ColumnLayout {
          id: countdownColumn
          anchors.centerIn: parent
          spacing: root.theme.marginXS

          NText {
            Layout.alignment: Qt.AlignHCenter
            text: {
              if (iftarPassed) return pluginApi?.tr("panel.iftarPassed") || "Iftar has passed";
              return pluginApi?.tr("panel.iftarIn") || "Iftar in";
            }
            pointSize: root.theme.fontSizeS
            color: iftarPassed ? root.theme.mSecondary : root.theme.mPrimary
          }

          NText {
            Layout.alignment: Qt.AlignHCenter
            visible: !iftarPassed && secondsToIftar > 0
            text: formatCountdown(secondsToIftar)
            pointSize: root.theme.fontSizeXXL
            font.weight: Font.Bold
            color: root.theme.mPrimary
          }

          NText {
            Layout.alignment: Qt.AlignHCenter
            visible: !iftarPassed && prayerTimings !== null && prayerTimings.Maghrib !== undefined
            text: formatTime(prayerTimings?.Maghrib || "")
            pointSize: iftarPassed ? root.theme.fontSizeXL : root.theme.fontSizeM
            color: iftarPassed ? root.theme.mOnSurface : root.theme.mSecondary
          }
        }
      }

      // Loading / error state
      Item {
        Layout.fillWidth: true
        implicitHeight: root.theme.baseWidgetSize
        visible: isLoading || hasError

        NBusyIndicator {
          anchors.centerIn: parent
          visible: isLoading
          running: isLoading
        }

        NText {
          anchors.centerIn: parent
          visible: hasError && !isLoading
          text: errorMessage || (pluginApi?.tr("error.generic") || "Failed to load prayer times")
          color: root.theme.mError
          pointSize: root.theme.fontSizeS
          wrapMode: Text.Wrap
          horizontalAlignment: Text.AlignHCenter
          width: parent.width
        }
      }

      // Prayer times list
      NScrollView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(prayerListColumn.implicitHeight, root.maxHeight * 0.6)
        horizontalPolicy: ScrollBar.AlwaysOff
        reserveScrollbarSpace: false
        visible: prayerTimings !== null

        ColumnLayout {
          id: prayerListColumn
          width: parent.width
          spacing: root.theme.marginS

          Repeater {
            model: root.prayerOrder

            delegate: Rectangle {
              required property var modelData

              readonly property string rawTime: prayerTimings?.[modelData.key] || ""
              readonly property bool isHighlightIftar: modelData.highlight === "iftar"
              readonly property bool isHighlightSuhoor: modelData.highlight === "suhoor"
              readonly property bool isHighlighted: isHighlightIftar || isHighlightSuhoor

              Layout.fillWidth: true
              implicitWidth: parent.width
              implicitHeight: rowLayout.implicitHeight + root.theme.marginS * 2
              radius: root.theme.radiusM
              color: {
                if (isHighlightIftar) return Qt.alpha(root.theme.mPrimary, 0.15);
                if (isHighlightSuhoor) return Qt.alpha(root.theme.mSecondary, 0.12);
                return root.theme.mSurfaceVariant;
              }

              RowLayout {
                id: rowLayout
                anchors {
                  fill: parent
                  leftMargin: root.theme.marginM
                  rightMargin: root.theme.marginM
                  topMargin: root.theme.marginS
                  bottomMargin: root.theme.marginS
                }
                spacing: root.theme.marginM

                AtmoIcon {
                  icon: modelData.icon
                  pointSize: root.theme.fontSizeM
                  color: isHighlightIftar ? root.theme.mPrimary : (isHighlightSuhoor ? root.theme.mSecondary : root.theme.mOnSurfaceVariant)
                  Layout.alignment: Qt.AlignVCenter
                }

                NText {
                  text: pluginApi?.tr(modelData.labelKey) || modelData.key
                  pointSize: root.theme.fontSizeM
                  font.weight: isHighlighted ? root.theme.fontWeightSemiBold : root.theme.fontWeightRegular
                  color: isHighlightIftar ? root.theme.mPrimary : (isHighlightSuhoor ? root.theme.mSecondary : root.theme.mOnSurface)
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                }

                NText {
                  text: rawTime ? formatTime(rawTime) : "—"
                  pointSize: root.theme.fontSizeM
                  font.weight: isHighlighted ? root.theme.fontWeightBold : root.theme.fontWeightRegular
                  color: isHighlightIftar ? root.theme.mPrimary : (isHighlightSuhoor ? root.theme.mSecondary : root.theme.mOnSurface)
                  Layout.alignment: Qt.AlignVCenter
                }
              }
            }
          }
        }
      }

      // Empty state
      Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: prayerTimings === null && !isLoading && !hasError

        ColumnLayout {
          anchors.centerIn: parent
          spacing: root.theme.marginM

          AtmoIcon {
            icon: "moon-stars"
            pointSize: root.theme.fontSizeXXXL
            color: root.theme.mSecondary
            Layout.alignment: Qt.AlignHCenter
          }

          NText {
            text: pluginApi?.tr("panel.configure") || "Configure your city in settings"
            color: root.theme.mSecondary
            pointSize: root.theme.fontSizeM
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignHCenter
          }
        }
      }
    }
  }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

// World Clock Bar Widget Component
Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property var pluginApi: null
  readonly property var layout: pluginApi?.layoutFor(root)

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  // Bar positioning properties
  readonly property string screenName: screen ? screen.name : ""
  readonly property string barPosition: root.layout?.barPosition ?? Settings.getBarPositionForScreen(screenName)
  readonly property bool isVertical: root.layout?.barIsVertical ?? (barPosition === "left" || barPosition === "right")
  readonly property real barHeight: root.layout?.barHeight ?? root.theme.getBarHeightForScreen(screenName)
  readonly property real capsuleHeight: root.layout?.capsuleHeight ?? root.theme.getCapsuleHeightForScreen(screenName)
  readonly property real barFontSize: root.layout?.barFontSize ?? root.theme.getBarFontSizeForScreen(screenName)

  // Configuration
  property var cfg: pluginApi?.pluginSettings || ({})
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})

  // Get timezones from settings
  readonly property var timezones: cfg.timezones || defaults.timezones || []
  readonly property int rotationInterval: cfg.rotationInterval ?? defaults.rotationInterval ?? 5000
  readonly property string timeFormat: cfg.timeFormat || defaults.timeFormat || "HH:mm"

  // Filter enabled timezones
  readonly property var enabledTimezones: {
    let enabled = [];
    for (let i = 0; i < timezones.length; i++) {
      if (timezones[i].enabled) {
        enabled.push(timezones[i]);
      }
    }
    return enabled;
  }

  property int currentIndex: 0
  property string currentTime: ""
  property string currentCity: ""

  readonly property real visualContentWidth: {
    if (isVertical) return root.capsuleHeight;
    var iconWidth = root.theme.toOdd(root.capsuleHeight * 0.6)
    var textWidth = timeText ? (timeText.implicitWidth + cityText.implicitWidth + root.theme.marginS * 2) : 100;
    return iconWidth + textWidth + root.theme.marginM * 2;
  }

  readonly property real visualContentHeight: {
    if (!isVertical) return root.capsuleHeight;
    var iconHeight = root.theme.toOdd(root.capsuleHeight * 0.45);
    var textHeight = root.barFontSize * 0.65 * 1.4; // Approximate text height
    return iconHeight + textHeight + root.theme.marginS * 2 + root.theme.marginM * 2;
  }

  readonly property real contentWidth: isVertical ? root.capsuleHeight : visualContentWidth
  readonly property real contentHeight: isVertical ? visualContentHeight : root.capsuleHeight

  implicitWidth: contentWidth
  implicitHeight: contentHeight

  // Rotation timer
  Timer {
    id: rotationTimer
    interval: root.rotationInterval
    running: enabledTimezones.length > 1
    repeat: true
    onTriggered: {
      root.currentIndex = (root.currentIndex + 1) % enabledTimezones.length;
      updateTime();
    }
  }

  // Update time when Time singleton changes
  Connections {
    target: Time
    function onNowChanged() {
      updateTime();
    }
  }

  property var timeProcesses: ({})

  function updateTime() {
    if (enabledTimezones.length === 0) {
      currentCity = I18n.tr("world-clock.no-timezone");
      currentTime = "--:--";
      return;
    }

    let tz = enabledTimezones[currentIndex];
    currentCity = tz.name;

    // Get time using date command with TZ environment variable
    getTimeInTimezone(tz.timezone);
  }

  function getTimeInTimezone(timezone) {
    // Create format string based on user preference
    let format = timeFormat;
    if (format === "HH:mm") format = "+%H:%M";
    else if (format === "HH:mm:ss") format = "+%H:%M:%S";
    else if (format === "h:mm A") format = "+%I:%M %p";
    else if (format === "h:mm:ss A") format = "+%I:%M:%S %p";
    else format = "+%H:%M";

    let processId = "time_" + timezone.replace(/\//g, "_");
    
    if (!timeProcesses[processId]) {
      timeProcesses[processId] = timeProcessComponent.createObject(root, {
        processId: processId,
        timezone: timezone,
        dateFormat: format
      });
    } else {
      timeProcesses[processId].dateFormat = format;
      timeProcesses[processId].running = true;
    }
  }

  Component {
    id: timeProcessComponent
    Process {
      property string processId: ""
      property string timezone: ""
      property string dateFormat: "+%H:%M"
      
      running: false
      command: ["sh", "-c", "TZ=" + timezone + " date '" + dateFormat + "'"]
      stdout: StdioCollector {}
      
      Component.onCompleted: {
        running = true;
      }
      
      onExited: (exitCode) => {
        if (exitCode === 0) {
          root.currentTime = stdout.text.trim();
        }
      }
    }
  }

  readonly property string displayText: {
    if (enabledTimezones.length === 0) return I18n.tr("world-clock.no-timezone");
    return `${currentCity} ${currentTime}`;
  }

  readonly property string tooltipText: {
    if (enabledTimezones.length === 0) return pluginApi?.tr("world-clock.configure");
    return `${currentCity}\n${currentTime}\n${pluginApi?.tr("world-clock.tooltip.click")}`;
  }

  Rectangle {
    id: visualCapsule
    x: root.theme.pixelAlignCenter(parent.width, width)
    y: root.theme.pixelAlignCenter(parent.height, height)
    width: root.contentWidth
    height: root.contentHeight
    radius: root.theme.radiusM
    color: mouseArea.containsMouse ? root.theme.mHover : root.theme.capsuleColor
    border.color: root.theme.capsuleBorderColor
    border.width: root.theme.capsuleBorderWidth

    // Horizontal layout
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: isVertical ? 0 : root.theme.marginS 
      anchors.rightMargin: isVertical ? 0 : root.theme.marginS 
      anchors.topMargin: isVertical ? root.theme.marginS : 0
      anchors.bottomMargin: isVertical ? root.theme.marginS : 0
      spacing: root.theme.marginXS
      visible: !isVertical

      AtmoIcon {
        icon: "history"
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        pointSize: root.theme.toOdd((root.layout?.capsuleHeight ?? root.theme.capsuleHeight) * 0.5)
        Layout.alignment: Qt.AlignVCenter
      }

      NText {
        id: cityText
        text: root.currentCity
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        pointSize: root.barFontSize
        applyUiScale: false
        Layout.alignment: Qt.AlignVCenter
      }

      NText {
        id: timeText
        text: root.currentTime
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        pointSize: root.barFontSize
        font.weight: Font.Bold
        applyUiScale: false
        Layout.alignment: Qt.AlignVCenter
      }
    }

    // Vertical layout
    ColumnLayout {
      anchors.centerIn: parent
      spacing: root.theme.marginXS
      visible: isVertical

      AtmoIcon {
        icon: "history"
        pointSize: root.theme.toOdd(root.capsuleHeight * 0.45)
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        Layout.alignment: Qt.AlignHCenter
      }

      NText {
        text: root.currentTime.substring(0, 5)
        color: mouseArea.containsMouse ? root.theme.mOnHover : root.theme.mOnSurface
        pointSize: root.barFontSize * 0.65
        applyUiScale: false
        Layout.alignment: Qt.AlignHCenter
        visible: enabledTimezones.length > 0
      }
    }
  }

  // Mouse interaction
  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton

    onClicked: {
      if (pluginApi) {
        root.pluginApi.openSettings(root);
      }
    }

    onEntered: {
      if (tooltipText) {
        root.pluginApi?.showTooltip?.(root, tooltipText);
      }
    }

    onExited: {
      root.pluginApi?.hideTooltip?.(root);
    }
  }

  Component.onCompleted: {
    updateTime();
  }
}

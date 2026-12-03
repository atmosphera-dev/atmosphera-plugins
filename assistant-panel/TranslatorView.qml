import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

Item {
  id: root
  signal requestTabCycleForward
  signal requestTabCycleBackward

  property var pluginApi: null
  property var mainInstance: null
  readonly property var settingsConsumer: pluginApi && mainInstance ? mainInstance.settingsConsumerFor(pluginApi.settingsContext) : null
  readonly property bool originCurrent: settingsConsumer?.current ?? false
  onOriginCurrentChanged: if (!originCurrent) translateTimer.stop()
  onPluginApiChanged: translateTimer.stop()

  // State from main instance
  readonly property string translatedText: mainInstance?.translatedText || ""
  readonly property bool isTranslating: mainInstance?.isTranslating || false
  readonly property string translationError: mainInstance?.translationError || ""

  // Settings
  readonly property string backend: pluginApi?.pluginSettings?.translator?.backend || "google"
  property string sourceLanguage: pluginApi?.pluginSettings?.translator?.sourceLanguage || "auto"
  property string targetLanguage: pluginApi?.pluginSettings?.translator?.targetLanguage || "en"
  readonly property bool realTimeTranslation: pluginApi?.pluginSettings?.translator?.realTimeTranslation ?? true

  // Input text
  property string inputText: ""

  // Common languages
  readonly property var languages: [
    {
      "code": "auto",
      "name": pluginApi?.tr("languages.auto")
    },
    {
      "code": "en",
      "name": pluginApi?.tr("languages.en")
    },
    {
      "code": "es",
      "name": pluginApi?.tr("languages.es")
    },
    {
      "code": "fr",
      "name": pluginApi?.tr("languages.fr")
    },
    {
      "code": "de",
      "name": pluginApi?.tr("languages.de")
    },
    {
      "code": "it",
      "name": pluginApi?.tr("languages.it")
    },
    {
      "code": "pt",
      "name": pluginApi?.tr("languages.pt")
    },
    {
      "code": "ru",
      "name": pluginApi?.tr("languages.ru")
    },
    {
      "code": "ja",
      "name": pluginApi?.tr("languages.ja")
    },
    {
      "code": "ko",
      "name": pluginApi?.tr("languages.ko")
    },
    {
      "code": "zh",
      "name": pluginApi?.tr("languages.zh")
    },
    {
      "code": "ar",
      "name": pluginApi?.tr("languages.ar")
    },
    {
      "code": "hi",
      "name": pluginApi?.tr("languages.hi")
    },
    {
      "code": "nl",
      "name": pluginApi?.tr("languages.nl")
    },
    {
      "code": "pl",
      "name": pluginApi?.tr("languages.pl")
    },
    {
      "code": "tr",
      "name": pluginApi?.tr("languages.tr")
    },
    {
      "code": "uk",
      "name": pluginApi?.tr("languages.uk")
    },
    {
      "code": "vi",
      "name": pluginApi?.tr("languages.vi")
    }
  ]

  // Debounce timer for real-time translation
  Timer {
    id: translateTimer
    interval: 500
    repeat: false
    onTriggered: {
      if (inputText.trim() !== "" && mainInstance && root.originCurrent) {
        mainInstance.translate(inputText, targetLanguage, sourceLanguage, pluginApi?.settingsContext);
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: Style.marginM

    // Header
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      AtmoIcon {
        icon: "language"
        color: AtmoColor.mPrimary
        pointSize: Style.fontSizeM
        applyUiScale: false
      }

      NText {
        text: pluginApi?.tr("translator.title")
        color: AtmoColor.mOnSurface
        pointSize: Style.fontSizeM
        applyUiScale: false
        font.weight: Font.Medium
        Layout.fillWidth: true
      }

      AtmoIcon {
        icon: "loader-2"
        visible: isTranslating
        color: AtmoColor.mPrimary
        pointSize: Style.fontSizeS
        applyUiScale: false

        RotationAnimation on rotation {
          from: 0
          to: 360
          duration: 1000
          loops: Animation.Infinite
          running: isTranslating
        }
      }

      NText {
        text: backend === "google" ? "Google" : "DeepL"
        color: AtmoColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        applyUiScale: false
      }
    }

    // Language selectors
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      // Source language
      LanguageSelector {
        Layout.fillWidth: true
        label: pluginApi?.tr("translator.from")
        languages: root.languages
        currentCode: sourceLanguage
        showAuto: true
        onLanguageSelected: function (code) {
          if (pluginApi && root.originCurrent) {
            sourceLanguage = code;
            pluginApi.pluginSettings.translator.sourceLanguage = code;
            pluginApi.saveSettings();
            if (inputText.trim() !== "") {
              translateTimer.restart();
            }
          }
        }
      }

      // Swap button
      AtmoIconButton {
        tooltipApi: root.pluginApi
        icon: "arrows-exchange"
        colorFg: AtmoColor.mOnSurfaceVariant
        tooltipText: pluginApi?.tr("translator.swap")
        enabled: sourceLanguage !== "auto"
        opacity: enabled ? 1.0 : 0.5
        onClicked: {
          if (pluginApi && root.originCurrent && sourceLanguage !== "auto") {
            var temp = sourceLanguage;
            sourceLanguage = targetLanguage;
            targetLanguage = temp;
            pluginApi.pluginSettings.translator.sourceLanguage = sourceLanguage;
            pluginApi.pluginSettings.translator.targetLanguage = targetLanguage;
            pluginApi.saveSettings();
            if (inputText.trim() !== "") {
              translateTimer.restart();
            }
          }
        }
      }

      // Target language
      LanguageSelector {
        Layout.fillWidth: true
        label: pluginApi?.tr("translator.to")
        languages: root.languages.filter(function (l) {
          return l.code !== "auto";
        })
        currentCode: targetLanguage
        showAuto: false
        onLanguageSelected: function (code) {
          if (pluginApi && root.originCurrent) {
            targetLanguage = code;
            pluginApi.pluginSettings.translator.targetLanguage = code;
            pluginApi.saveSettings();
            if (inputText.trim() !== "") {
              translateTimer.restart();
            }
          }
        }
      }
    }

    // Input area
    Rectangle {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: parent.height * 0.35
      color: AtmoColor.mSurface
      radius: Style.radiusM

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginS
        spacing: Style.marginXS

        ScrollView {
          Layout.fillWidth: true
          Layout.fillHeight: true

          TextArea {
            id: inputField
            placeholderText: pluginApi?.tr("translator.inputPlaceholder")
            placeholderTextColor: AtmoColor.mOnSurfaceVariant
            color: AtmoColor.mOnSurface
            font.pointSize: Style.fontSizeM
            wrapMode: TextArea.Wrap
            background: null
            selectByMouse: true

            onTextChanged: {
              root.inputText = text;
              if (realTimeTranslation && text.trim() !== "") {
                translateTimer.restart();
              } else if (text.trim() === "") {
                if (mainInstance) {
                  mainInstance.translate("", targetLanguage, sourceLanguage, pluginApi?.settingsContext);
                }
              }
            }
            Keys.onPressed: function (event) {
              if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                root.requestTabCycleBackward();
                event.accepted = true;
              } else if (event.key === Qt.Key_Tab && !event.modifiers) {
                root.requestTabCycleForward();
                event.accepted = true;
              }
            }
          }
        }

        // Input actions
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          Item {
            Layout.fillWidth: true
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "clipboard"
            colorFg: AtmoColor.mOnSurfaceVariant
            tooltipText: pluginApi?.tr("translator.paste")
            onClicked: {
              inputField.text = Quickshell.clipboardText;
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "x"
            colorFg: AtmoColor.mOnSurfaceVariant
            tooltipText: pluginApi?.tr("translator.clear")
            enabled: inputField.text.length > 0
            opacity: enabled ? 1.0 : 0.5
            onClicked: {
              inputField.text = "";
            }
          }

          NButton {
            text: pluginApi?.tr("translator.translate")
            icon: "language"
            enabled: inputField.text.trim() !== "" && !isTranslating
            visible: !realTimeTranslation
            onClicked: {
              if (mainInstance && inputText.trim() !== "") {
                mainInstance.translate(inputText, targetLanguage, sourceLanguage, pluginApi?.settingsContext);
              }
            }
          }
        }
      }
    }

    // Divider with arrow
    RowLayout {
      Layout.fillWidth: true
      Layout.preferredHeight: 24

      Rectangle {
        Layout.fillWidth: true
        height: 1
        color: AtmoColor.mOutline
      }

      AtmoIcon {
        id: dividerIcon
        icon: "chevron-down"
        color: AtmoColor.mOnSurfaceVariant
        pointSize: Style.fontSizeM
        applyUiScale: false
      }

      Rectangle {
        Layout.fillWidth: true
        height: 1
        color: AtmoColor.mOutline
      }
    }

    // Output area
    Rectangle {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: parent.height * 0.35
      color: AtmoColor.mSurface
      radius: Style.radiusM

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginS
        spacing: Style.marginXS

        ScrollView {
          Layout.fillWidth: true
          Layout.fillHeight: true

          TextArea {
            id: outputField
            text: translatedText
            placeholderText: pluginApi?.tr("translator.outputPlaceholder")
            placeholderTextColor: AtmoColor.mOnSurfaceVariant
            color: AtmoColor.mOnSurface
            font.pointSize: Style.fontSizeM
            wrapMode: TextArea.Wrap
            background: null
            readOnly: true
            selectByMouse: true
          }
        }

        // Output actions
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          // Error display
          RowLayout {
            visible: translationError !== ""
            spacing: Style.marginXS

            AtmoIcon {
              icon: "alert-triangle"
              color: AtmoColor.mError
              pointSize: Style.fontSizeS
            }

            NText {
              text: translationError
              color: AtmoColor.mError
              pointSize: Style.fontSizeXS
              Layout.fillWidth: true
              elide: Text.ElideRight
            }
          }

          Item {
            Layout.fillWidth: true
            visible: translationError === ""
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "copy"
            colorFg: AtmoColor.mOnSurfaceVariant
            tooltipText: pluginApi?.tr("translator.copy")
            enabled: translatedText.trim() !== ""
            opacity: enabled ? 1.0 : 0.5
            onClicked: {
              Quickshell.clipboardText = translatedText;
              root.pluginApi?.showToast?.(root, { kind: "notice", title: pluginApi?.tr("toast.copied") });
            }
          }

          AtmoIconButton {
            tooltipApi: root.pluginApi
            icon: "external-link"
            colorFg: AtmoColor.mOnSurfaceVariant
            tooltipText: pluginApi?.tr("translator.search")
            enabled: translatedText.trim() !== ""
            opacity: enabled ? 1.0 : 0.5
            onClicked: {
              Qt.openUrlExternally("https://www.google.com/search?q=" + encodeURIComponent(translatedText));
            }
          }
        }
      }
    }
  }

  // Language selector component
  component LanguageSelector: Rectangle {
    id: selector

    property string label: ""
    property var languages: []
    property string currentCode: ""
    property bool showAuto: false
    property real uiScale: pluginApi?.pluginSettings?.scale ?? pluginApi?.manifest?.metadata?.defaultSettings?.scale ?? 1

    signal languageSelected(string code)

    color: selectorMouse.containsMouse ? AtmoColor.mHover : AtmoColor.mSurface
    radius: Style.iRadiusS
    implicitHeight: selectorContent.implicitHeight + Style.marginS * 2

    RowLayout {
      id: selectorContent
      anchors.fill: parent
      anchors.margins: Style.marginS
      spacing: Style.marginS

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        NText {
          text: selector.label
          color: AtmoColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
        }

        NText {
          text: {
            for (var i = 0; i < languages.length; i++) {
              if (languages[i].code === currentCode) {
                return languages[i].name;
              }
            }
            return currentCode;
          }
          color: AtmoColor.mOnSurface
          pointSize: Style.fontSizeS
          font.weight: Font.Medium
        }
      }

      AtmoIcon {
        icon: "chevron-down"
        color: AtmoColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
      }
    }

    MouseArea {
      id: selectorMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: languagePopup.open()
    }

    Popup {
      id: languagePopup
      x: 0
      y: parent.height + Style.marginXS
      width: parent.width * selector.uiScale
      height: Math.min(300 * selector.uiScale, langList.contentHeight + Style.marginS * 2)

      background: Rectangle {
        color: AtmoColor.mSurface
        radius: Style.radiusM
        border.color: AtmoColor.mOutline
        border.width: 1
      }

      contentItem: ListView {
        id: langList
        clip: true
        model: selector.languages

        delegate: Rectangle {
          width: langList.width
          height: (langItemContent.implicitHeight * selector.uiScale) + (Style.marginS * 2)
          color: langItemMouse.containsMouse ? AtmoColor.mHover : "transparent"
          radius: Style.iRadiusXS

          RowLayout {
            id: langItemContent
            anchors.fill: parent
            anchors.margins: Style.marginS * 0.6
            spacing: Style.marginS * 0.6

            NText {
              text: modelData.name
              color: modelData.code === selector.currentCode ? AtmoColor.mPrimary : AtmoColor.mOnSurface
              pointSize: Style.fontSizeS * selector.uiScale
              font.weight: modelData.code === selector.currentCode ? Font.Medium : Font.Normal
              Layout.fillWidth: true
            }

            AtmoIcon {
              icon: "check"
              color: AtmoColor.mPrimary
              pointSize: Style.fontSizeS * selector.uiScale
              visible: modelData.code === selector.currentCode
            }
          }

          MouseArea {
            id: langItemMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              selector.languageSelected(modelData.code);
              languagePopup.close();
            }
          }
        }
      }
    }
  }

  // Safe focusInput method for parent to call
  function focusInput() {
    if (typeof inputField !== 'undefined' && inputField && inputField.forceActiveFocus) {
      inputField.forceActiveFocus();
    }
  }
}

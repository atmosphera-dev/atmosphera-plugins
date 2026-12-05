import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Widgets
import "CurrencyData.js" as CurrencyData

Item {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  readonly property bool allowAttach: true
  property var cfg: pluginApi?.pluginSettings || ({})
  property real contentPreferredHeight: 280 * root.theme.uiScaleRatio
  property real contentPreferredWidth: 420 * root.theme.uiScaleRatio
  property var currencyModel: CurrencyData.buildCompactModel()
  property var defaults: pluginApi?.manifest?.metadata?.defaultSettings || ({})
  property real fromAmount: 1.0
  property string fromCurrency: cfg.sourceCurrency || defaults.sourceCurrency
  readonly property var geometryPlaceholder: panelContainer
  readonly property bool loaded: main?.loaded || false
  readonly property bool loading: main?.loading || false
  readonly property var main: pluginApi?.mainInstance && pluginApi?.settingsContext ? pluginApi.mainInstance.settingsConsumerFor(pluginApi.settingsContext) : null
  property var pluginApi: null
  readonly property real rate: main ? main.getRate(fromCurrency, toCurrency) : 0
  readonly property real toAmount: main ? main.convert(fromAmount, fromCurrency, toCurrency) : 0
  property string toCurrency: cfg.targetCurrency || defaults.targetCurrency

  function swapCurrencies() {
    var temp = fromCurrency;
    fromCurrency = toCurrency;
    toCurrency = temp;
  }

  anchors.fill: parent

  Component.onCompleted: {
    if (main) {
      main.fetchRates();
    }
  }

  ListModel {
    id: currencyListModel

    Component.onCompleted: {
      for (var i = 0; i < CurrencyData.currencies.length; i++) {
        var code = CurrencyData.currencies[i];
        append({
          "key": code,
          "name": code
        });
      }
    }
  }
  Rectangle {
    id: panelContainer

    anchors.fill: parent
    color: "transparent"

    ColumnLayout {
      id: mainColumn

      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Header
      NBox {
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight + (root.theme.marginXL)

        RowLayout {
          id: headerRow

          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          AtmoIcon {
            color: root.theme.mPrimary
            icon: "currency-dollar"
            pointSize: root.theme.fontSizeXXL
          }
          NText {
            Layout.fillWidth: true
            color: root.theme.mOnSurface
            font.weight: root.theme.fontWeightBold
            pointSize: root.theme.fontSizeL
            text: pluginApi?.tr("panel.title") || "Currency Converter"
          }
          AtmoIconButton {
            tooltipApi: root.pluginApi
            baseSize: root.theme.baseWidgetSize * 0.8
            icon: "settings"
            tooltipText: pluginApi?.tr("panel.settings") || "Settings"

            onClicked: root.pluginApi?.openSettings(root)
          }
          AtmoIconButton {
            tooltipApi: root.pluginApi
            baseSize: root.theme.baseWidgetSize * 0.8
            icon: "refresh"
            tooltipText: pluginApi?.tr("panel.refresh") || "Refresh rates"

            onClicked: {
              if (main)
                main.fetchRates(true);
            }
          }
          AtmoIconButton {
            tooltipApi: root.pluginApi
            baseSize: root.theme.baseWidgetSize * 0.8
            icon: "close"
            tooltipText: pluginApi?.tr("panel.close") || "Close"

            onClicked: {
              if (pluginApi)
                pluginApi.withCurrentScreen(s => pluginApi.closePanel(s));
            }
          }
        }
      }

      // Converter Form
      NBox {
        Layout.fillHeight: true
        Layout.fillWidth: true
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusM

        ColumnLayout {
          anchors.fill: parent
          anchors.margins: root.theme.marginM
          spacing: root.theme.marginM

          // Row 1: From input + From combo
          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            Rectangle {
              id: fromInputRect

              Layout.fillWidth: true
              Layout.preferredHeight: root.theme.baseWidgetSize
              Layout.preferredWidth: 100
              border.color: fromInput.activeFocus ? root.theme.mPrimary : root.theme.mOutline
              border.width: fromInput.activeFocus ? 2 : root.theme.borderS
              color: root.theme.mSurfaceVariant
              radius: root.theme.iRadiusM

              TextInput {
                id: fromInput

                anchors.fill: parent
                anchors.leftMargin: root.theme.marginL
                anchors.rightMargin: root.theme.marginL
                color: root.theme.mOnSurface
                font.pointSize: root.theme.fontSizeM
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignRight
                selectByMouse: true
                text: fromAmount.toString()
                verticalAlignment: Text.AlignVCenter

                validator: RegularExpressionValidator {
                  regularExpression: /^\d*[.,]?\d{0,2}$/
                }

                onTextChanged: {
                  var normalized = text.replace(",", ".");
                  var val = parseFloat(normalized);
                  if (!isNaN(val) && val >= 0) {
                    fromAmount = val;
                  }
                }
              }
            }
            CurrencyComboBox {
              theme: root.theme
              id: fromCombo

              Layout.fillWidth: true
              Layout.preferredWidth: 100
              currentKey: fromCurrency
              minimumWidth: 100
              model: currencyListModel

              onSelected: key => {
                fromCurrency = key;
              }
            }
          }

          // Swap row
          RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.theme.baseWidgetSize * 0.8
            spacing: root.theme.marginS

            Item {
              Layout.fillWidth: true
            }
            AtmoIconButton {
              tooltipApi: root.pluginApi
              baseSize: root.theme.baseWidgetSize * 0.7
              icon: "arrows-exchange"
              tooltipText: pluginApi?.tr("panel.swap") || "Swap currencies"

              onClicked: swapCurrencies()
            }
            Item {
              Layout.fillWidth: true
            }
          }

          // Row 2: To input (result) + To combo
          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginS

            Rectangle {
              id: toInputRect

              Layout.fillWidth: true
              Layout.preferredHeight: root.theme.baseWidgetSize
              Layout.preferredWidth: 100
              color: root.theme.mPrimary
              radius: root.theme.iRadiusM

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.theme.marginL
                anchors.rightMargin: root.theme.marginS
                spacing: root.theme.marginXS

                NText {
                  Layout.fillHeight: true
                  Layout.fillWidth: true
                  color: root.theme.mOnPrimary
                  font.weight: root.theme.fontWeightBold
                  horizontalAlignment: Text.AlignRight
                  pointSize: root.theme.fontSizeM
                  text: loaded ? toAmount.toFixed(2) : (loading ? "..." : "--")
                  verticalAlignment: Text.AlignVCenter
                }
                AtmoIconButton {
                  id: copyBtn
                  tooltipApi: root.pluginApi

                  Layout.alignment: Qt.AlignVCenter
                  baseSize: root.theme.baseWidgetSize * 0.7
                  icon: "copy"
                  tooltipText: pluginApi?.tr("panel.copy_result") || "Copy result"
                  visible: loaded && toAmount > 0

                  onClicked: main.copyToClipboard(toAmount.toFixed(2))
                }
              }
            }
            CurrencyComboBox {
              theme: root.theme
              id: toCombo

              Layout.fillWidth: true
              Layout.preferredWidth: 100
              currentKey: toCurrency
              minimumWidth: 100
              model: currencyListModel

              onSelected: key => {
                toCurrency = key;
              }
            }
          }
          Item {
            Layout.fillHeight: true
          }

          // Rate info
          NText {
            Layout.fillWidth: true
            color: root.theme.mOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            pointSize: root.theme.fontSizeS
            text: {
              if (loading)
                return pluginApi?.tr("panel.loading") || "Loading rates...";
              if (!loaded)
                return pluginApi?.tr("panel.error") || "Could not load rates";
              return pluginApi?.tr("panel.rate_format", {
                from: fromCurrency,
                rate: main?.formatNumber(rate),
                to: toCurrency
              }) || ("1 " + fromCurrency + " = " + main?.formatNumber(rate) + " " + toCurrency);
            }
          }

          // Last update time
          NText {
            Layout.fillWidth: true
            color: root.theme.mOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            opacity: 0.6
            pointSize: root.theme.fontSizeXS
            text: {
              if (!main?.lastFetch)
                return "";
              var date = new Date(main.lastFetch);
              var timeStr = date.toLocaleTimeString(Qt.locale(), "HH:mm");
              return pluginApi?.tr("panel.updated", {
                time: timeStr
              }) || ("Updated " + timeStr);
            }
            visible: loaded && main?.lastFetch > 0
          }
        }
      }
    }
  }
}

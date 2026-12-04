pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Services.System
import qs.Widgets

ColumnLayout {
	readonly property var theme: pluginApi?.theme ?? null
	id: root
	spacing: root.theme.marginM

	property var pluginApi: null
	property var widgetSettings: null
    signal settingsChanged(var settings)

    // --- Read from widgetSettings.data ---
    property string scrambleSpeed: widgetSettings?.data?.scrambleSpeed ?? "medium"
    property string scrambleChars: widgetSettings?.data?.scrambleChars ?? "mix"
    property bool showAuthor: widgetSettings?.data?.showAuthor ?? true
    property bool autoChangeDaily: widgetSettings?.data?.autoChangeDaily ?? true
    property var userQuotes: widgetSettings?.data?.userQuotes ?? []
    property string quoteFont: widgetSettings?.data?.quoteFont ?? ""
    property string authorFont: widgetSettings?.data?.authorFont ?? ""
    property bool showBackground: widgetSettings?.data?.showBackground ?? true
    property bool showGradientOverlay: widgetSettings?.data?.showGradientOverlay ?? true
    property string gradientDirection: widgetSettings?.data?.gradientDirection ?? "vertical"
    property string quoteColor: widgetSettings?.data?.quoteColor ?? "primary"
    property string textAlign: widgetSettings?.data?.textAlign ?? "left"

    function saveSettings(fields) {
        if (fields)
            settingsChanged(fields);
    }

	// --- Header ---
	NLabel {
		label: "Daily Quote"
		description: "Widget de frases diarias con efecto scramble decode"
		Layout.fillWidth: true
	}

	NDivider { Layout.fillWidth: true }

	// --- User Quotes List ---
	NLabel {
		label: "Tus frases"
		description: userQuotes.length + " frases personalizadas"
		Layout.fillWidth: true
	}

ListView {
    id: quotesList
    Layout.fillWidth: true
    Layout.preferredHeight: Math.min(quotesList.contentHeight, 220)
    Layout.minimumHeight: root.userQuotes.length > 0 ? 60 : 0
    Layout.maximumHeight: 220
    clip: true
    spacing: root.theme.marginS
    model: root.userQuotes
    visible: root.userQuotes.length > 0

    delegate: Rectangle {
        required property int index
        required property var modelData
        id: quoteCard
        width: quotesList.width
        height: quoteContent.height + root.theme.marginM * 2
        color: root.theme.mSurfaceVariant
        radius: root.theme.radiusM

        RowLayout {
            id: quoteRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.marginM
            spacing: root.theme.marginS

            ColumnLayout {
                id: quoteContent
                Layout.fillWidth: true
                spacing: 2

                NText {
                    text: modelData.text
                    color: root.theme.mOnSurface
                    pointSize: root.theme.fontSizeS
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                NText {
                    text: modelData.author ? "\u2014 " + modelData.author : ""
                    color: root.theme.mOnSurfaceVariant
                    pointSize: root.theme.fontSizeXS
                    visible: modelData.author && modelData.author !== ""
                    Layout.fillWidth: true
                }
            }

            AtmoIconButton {
                icon: "close"
                color: hovering ? root.theme.mError : root.theme.mOnSurfaceVariant
                Layout.alignment: Qt.AlignTop
                onClicked: {
                    var quotes = root.userQuotes.slice();
                    quotes.splice(index, 1);
                    root.userQuotes = quotes;
                    root.saveSettings({userQuotes: root.userQuotes});
                }
            }
        }
    }
}

	NDivider { Layout.fillWidth: true }

	// --- Add new quote ---
	NLabel {
		label: "Agregar frase"
		Layout.fillWidth: true
	}

	ColumnLayout {
		Layout.fillWidth: true
		spacing: root.theme.marginS

		NTextInput {
			id: newQuoteInput
			tooltipApi: root.pluginApi
			Layout.fillWidth: true
			placeholderText: "Escribe tu frase aqui..."
		}

		NTextInput {
			id: newAuthorInput
			tooltipApi: root.pluginApi
			Layout.fillWidth: true
			placeholderText: "Autor (opcional)..."
		}

		NButton {
			text: "+ Agregar"
			Layout.fillWidth: true
			onClicked: {
				if (newQuoteInput.text.trim() !== "") {
					var quotes = root.userQuotes.slice();
					quotes.push({
						"text": newQuoteInput.text.trim(),
						"author": newAuthorInput.text.trim()
					});
					root.userQuotes = quotes;
					root.saveSettings({userQuotes: root.userQuotes});
					newQuoteInput.text = "";
					newAuthorInput.text = "";
				}
			}
		}
	}

    NDivider { Layout.fillWidth: true }

    // --- Typography ---
    NLabel {
        label: "Tipografia"
        Layout.fillWidth: true
    }

    NSearchableComboBox {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        label: "Fuente de la frase"
        model: FontService.availableFonts
        currentKey: root.quoteFont
        placeholder: "Predeterminada del sistema"
        searchPlaceholder: "Buscar fuente..."
        popupHeight: 320
        minimumWidth: 260
        onSelected: function(key) {
            root.quoteFont = key;
            root.saveSettings({quoteFont: root.quoteFont});
        }
        defaultValue: ""
    }

    NSearchableComboBox {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        label: "Fuente del autor"
        model: FontService.availableFonts
        currentKey: root.authorFont
        placeholder: "Predeterminada del sistema"
        searchPlaceholder: "Buscar fuente..."
        popupHeight: 320
        minimumWidth: 260
        onSelected: function(key) {
            root.authorFont = key;
            root.saveSettings({authorFont: root.authorFont});
        }
        defaultValue: ""
    }

    NColorChoice {
        tooltipApi: root.pluginApi
        Layout.fillWidth: true
        label: "Color del texto"
        currentKey: root.quoteColor
        onSelected: function(key) {
            root.quoteColor = key;
            root.saveSettings({quoteColor: root.quoteColor});
        }
        defaultValue: "primary"
    }

    NComboBox {
        Layout.fillWidth: true
        label: "Alineacion"
        model: [
            { "key": "left", "name": "Izquierda" },
            { "key": "center", "name": "Centro" },
            { "key": "right", "name": "Derecha" }
        ]
        currentKey: root.textAlign
        onSelected: function(key) {
            root.textAlign = key;
            root.saveSettings({textAlign: root.textAlign});
        }
    }

    NDivider { Layout.fillWidth: true }

    // --- Options ---
	NLabel {
		label: "Opciones"
		Layout.fillWidth: true
	}

	NComboBox {
		Layout.fillWidth: true
		label: "Velocidad decodificacion"
		model: [
			{ "key": "fast", "name": "Rapido" },
			{ "key": "medium", "name": "Medio" },
			{ "key": "slow", "name": "Lento" }
		]
		currentKey: root.scrambleSpeed
		onSelected: function(key) {
			root.scrambleSpeed = key;
			root.saveSettings({scrambleSpeed: root.scrambleSpeed});
		}
	}

	NComboBox {
		Layout.fillWidth: true
		label: "Estilo caracteres"
		model: [
			{ "key": "mix", "name": "Mixto" },
			{ "key": "ascii", "name": "ASCII" },
			{ "key": "symbols", "name": "Simbolos" }
		]
		currentKey: root.scrambleChars
		onSelected: function(key) {
			root.scrambleChars = key;
			root.saveSettings({scrambleChars: root.scrambleChars});
		}
	}

    NToggle {
        Layout.fillWidth: true
        label: "Mostrar fondo"
        checked: root.showBackground
        defaultValue: true
        onToggled: function(val) {
            root.showBackground = val;
            root.saveSettings({showBackground: root.showBackground});
        }
    }

    NToggle {
        Layout.fillWidth: true
        label: "Gradiente sobre wallpaper"
        description: "Suave velo para mejorar legibilidad (se adapta al modo claro/oscuro)"
        visible: !root.showBackground
        checked: root.showGradientOverlay
        defaultValue: true
        onToggled: function(val) {
            root.showGradientOverlay = val;
            root.saveSettings({showGradientOverlay: root.showGradientOverlay});
        }
    }

    NComboBox {
        Layout.fillWidth: true
        visible: !root.showBackground && root.showGradientOverlay
        label: "Direccion del gradiente"
        model: [
            { "key": "vertical", "name": "Vertical" },
            { "key": "horizontal", "name": "Horizontal" }
        ]
        currentKey: root.gradientDirection
        onSelected: function(key) {
            root.gradientDirection = key;
            root.saveSettings({gradientDirection: root.gradientDirection});
        }
    }

    NToggle {
        Layout.fillWidth: true
        label: "Mostrar autor"
		checked: root.showAuthor
		defaultValue: true
		onToggled: function(val) {
			root.showAuthor = val;
			root.saveSettings({showAuthor: root.showAuthor});
		}
	}

	NToggle {
		Layout.fillWidth: true
		label: "Cambio automatico diario"
		checked: root.autoChangeDaily
		defaultValue: true
		onToggled: function(val) {
			root.autoChangeDaily = val;
			root.saveSettings({autoChangeDaily: root.autoChangeDaily});
		}
	}
}

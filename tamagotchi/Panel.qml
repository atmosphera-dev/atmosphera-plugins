import "./components"
import QtMultimedia
import QtQuick
import QtQuick.Layouts

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    property var pluginApi: null
    readonly property var game: pluginApi?.settingsReady ? pluginApi?.mainInstance?.gameFor(pluginApi) : null
    property real contentPreferredWidth: 400 * root.theme.uiScaleRatio
    property real contentPreferredHeight: 430 * root.theme.uiScaleRatio
    readonly property var geometryPlaceholder: root
    readonly property bool allowAttach: true

    anchors.fill: parent

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.theme.marginXS
        spacing: root.theme.marginXL

        StatBars {
            Layout.fillWidth: true
            pluginApi: root.pluginApi
            game: root.game
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 350

            Pet {
                pluginApi: root.pluginApi
                game: root.game
                anchors.centerIn: parent
            }

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right

                Item {
                    Layout.fillWidth: true
                }

                Bed {
                    pluginApi: root.pluginApi
                    game: root.game
                }

                Item {
                    Layout.fillWidth: true
                }

                Food {
                    pluginApi: root.pluginApi
                    game: root.game
                }

                Item {
                    Layout.fillWidth: true
                }

                Soap {
                  theme: root.theme
                }

                Item {
                    Layout.fillWidth: true
                }
            }
        }

        Ball {
            theme: root.theme
            game: root.game
            Layout.alignment: Qt.AlignHCenter
        }

        DebugButtons {
            pluginApi: root.pluginApi
            game: root.game
            Layout.alignment: Qt.AlignHCenter
        }
    }
}

import QtQuick

Item {
  id: root

  required property var pluginApi
  readonly property alias backend: engine

  Backend {
    id: engine
    pluginApi: root.pluginApi
  }
}

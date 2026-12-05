pragma ComponentBehavior: Bound
import QtQuick

Item {
  id: root

  required property var pluginApi
  visible: false

  // Do not close the source from inside its Loader's creation stack.
  Component.onCompleted: Qt.callLater(() => root.pluginApi?.mainInstance?.openLibraryFromPanel(root.pluginApi))
}

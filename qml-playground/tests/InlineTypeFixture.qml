import QtQuick

QtObject {
  component Values: QtObject {
    readonly property color mPrimary: "#a8c7fa"
  }

  property Values values: Values {}
}

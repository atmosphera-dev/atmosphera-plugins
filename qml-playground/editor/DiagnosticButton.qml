import QtQuick
import QtQuick.Controls.Basic

Button {
  id: root

  focusPolicy: enabled ? Qt.StrongFocus : Qt.NoFocus
  activeFocusOnTab: visible && enabled

  function activateFromKeyboard(event: KeyEvent): void {
    if (!visible || !enabled)
      return;
    event.accepted = true;
    if (!event.isAutoRepeat)
      root.click();
  }

  Keys.onReturnPressed: event => root.activateFromKeyboard(event)
  Keys.onEnterPressed: event => root.activateFromKeyboard(event)
}

import QtQuick
import Quickshell.Io
import "translatorUtils.js" as TranslatorUtils

Item {
  id: root
  property var pluginApi: null

  function translationQuery(language, text) {
    const code = language && language.trim() !== "" ? TranslatorUtils.getLanguageCode(language) : "";
    return ">translate " + (code ? code + " " : "") + (text || "");
  }

  IpcHandler {
    target: "plugin:translator"
    function toggle(language: string, text: string) {
      root.pluginApi?.requestLauncher?.({
        action: "toggle", query: root.translationQuery(language, text), matchPrefix: ">translate"
      });
    }
  }
}

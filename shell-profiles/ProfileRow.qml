import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

NBox {
  readonly property var theme: pluginApi?.theme ?? null
  id: root

  property string profileName: ""
  property bool includeWallpapers: true
  property var service: null
  property var pluginApi: null
  property var panelRef: null

  // Computed from service state
  readonly property bool isActive: profileName !== "" && profileName === (service?.lastAppliedProfile ?? "")
  readonly property string savedAtFormatted: {
    var s = service?.profileMeta?.[profileName]?.savedAt ?? "";
    if (!s)
      return "";
    try {
      var d = new Date(s);
      return Qt.formatDate(d, "dd MMM yyyy") + "  " + Qt.formatTime(d, "HH:mm");
    } catch (e) {
      return "";
    }
  }

  Layout.fillWidth: true
  Layout.leftMargin: root.theme.borderS
  Layout.rightMargin: root.theme.borderS
  implicitHeight: savedAtFormatted !== "" ? 60 : 48

  // Active profile left accent bar
  Rectangle {
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    anchors.leftMargin: -root.theme.borderS
    width: 3
    radius: root.theme.radiusXS
    color: root.theme.mPrimary
    visible: root.isActive

    Behavior on opacity {
      NumberAnimation {
        duration: root.theme.animationFast
      }
    }
  }

  // ── Context menu ──────────────────────────────────────────────────────────

  function openProfileMenu() {
    const profileName = root.profileName;
    root.pluginApi?.showContextMenu(dotsBtn, () => [
      { id: "overwrite", label: root.pluginApi.tr("panel.action-overwrite"), icon: "edit" },
      { id: "rename", label: root.pluginApi.tr("panel.action-rename"), icon: "pencil" },
      { id: "delete", label: root.pluginApi.tr("panel.action-delete"), icon: "trash" }
    ], action => {
      if (profileName !== root.profileName)
        return;
      if (action === "overwrite") {
        root.service?.saveProfile(profileName, null, root.pluginApi);
      } else if (action === "rename") {
        renameInput.text = profileName;
        renameError.text = "";
        renameDialog.open();
      } else if (action === "delete") {
        deleteDialog.open();
      }
    }, { anchor: Qt.point(dotsBtn.width / 2, dotsBtn.height / 2), kind: "content" });
  }

  // ── Delete confirmation dialog ────────────────────────────────────────────

  Popup {
    id: deleteDialog
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.round(320 * root.theme.uiScaleRatio)
    padding: root.theme.marginL
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
      color: root.theme.mSurface
      radius: root.theme.radiusM
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    contentItem: ColumnLayout {
      spacing: root.theme.marginM

      AtmoIcon {
        icon: "trash"
        pointSize: root.theme.fontSizeXXL * 1.5
        color: root.theme.mError
        Layout.alignment: Qt.AlignHCenter
      }

      NLabel {
        label: pluginApi?.tr("panel.delete-confirm-title")
        Layout.alignment: Qt.AlignHCenter
      }

      NText {
        text: (pluginApi?.tr("panel.delete-confirm-message")).replace("{name}", root.profileName)
        pointSize: root.theme.fontSizeS
        color: root.theme.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true
      }

      RowLayout {
        spacing: root.theme.marginM
        Layout.fillWidth: true
        Layout.topMargin: root.theme.marginXS

        NButton {
          text: I18n.tr("common.cancel")
          outlined: true
          Layout.fillWidth: true
          onClicked: deleteDialog.close()
        }

        NButton {
          text: pluginApi?.tr("panel.action-delete")
          backgroundColor: root.theme.mError
          textColor: root.theme.mOnError
          Layout.fillWidth: true
          onClicked: {
            deleteDialog.close();
            service?.deleteProfile(root.profileName, null, root.pluginApi);
          }
        }
      }
    }
  }

  // ── Rename dialog ─────────────────────────────────────────────────────────

  Popup {
    id: renameDialog
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.round(340 * root.theme.uiScaleRatio)
    padding: root.theme.marginL
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
      color: root.theme.mSurface
      radius: root.theme.radiusM
      border.color: root.theme.mOutline
      border.width: root.theme.borderS
    }

    contentItem: ColumnLayout {
      spacing: root.theme.marginM

      NLabel {
        label: pluginApi?.tr("panel.rename-title")
      }

      NTextInput {
        id: renameInput
        Layout.fillWidth: true
        placeholderText: pluginApi?.tr("panel.rename-placeholder")
        Keys.onReturnPressed: renameApplyBtn.clicked()
      }

      NText {
        id: renameError
        visible: text !== ""
        color: root.theme.mError
        pointSize: root.theme.fontSizeS
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
      }

      RowLayout {
        spacing: root.theme.marginM
        Layout.fillWidth: true

        NButton {
          text: I18n.tr("common.cancel")
          outlined: true
          Layout.fillWidth: true
          onClicked: renameDialog.close()
        }

        NButton {
          id: renameApplyBtn
          text: I18n.tr("common.apply")
          Layout.fillWidth: true
          enabled: renameInput.text.trim() !== "" && renameInput.text.trim() !== root.profileName
          onClicked: {
            var newName = renameInput.text.trim();
            var err = service?.validateName(newName) || "";
            if (err) {
              renameError.text = err;
              return;
            }
            if (service?.profileExists(newName)) {
              renameError.text = pluginApi?.tr("error.name-exists");
              return;
            }
            service?.renameProfile(root.profileName, newName, function (ok, msg) {
              if (ok)
                renameDialog.close();
              else
                renameError.text = msg;
            }, root.pluginApi);
          }
        }
      }
    }
  }

  // ── Row content ────────────────────────────────────────

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: root.theme.marginM
    anchors.rightMargin: root.theme.marginM
    spacing: root.theme.marginS

    // Active check icon
    Rectangle {
      id: activeIcon
      width: root.isActive ? Math.round(root.theme.baseWidgetSize * 0.45) : 0
      height: Math.round(root.theme.baseWidgetSize * 0.45)
      radius: height / 2
      color: root.theme.mPrimary
      opacity: root.isActive ? 1 : 0
      visible: root.isActive
      Layout.alignment: Qt.AlignVCenter

      Behavior on width {
        NumberAnimation {
          duration: root.theme.animationFast
        }
      }
      Behavior on opacity {
        NumberAnimation {
          duration: root.theme.animationFast
        }
      }

      AtmoIcon {
        anchors.centerIn: parent
        icon: "check"
        color: root.theme.mOnPrimary
        pointSize: root.theme.fontSizeS
      }
    }

    // Profile name + date
    ColumnLayout {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      spacing: root.theme.marginXS

      NText {
        id: nameText
        Layout.fillWidth: true
        text: root.profileName
        pointSize: root.theme.fontSizeM
        font.weight: root.theme.fontWeightSemiBold
        color: root.isActive ? root.theme.mPrimary : root.theme.mOnSurface
        elide: Text.ElideRight

        Behavior on color {
          ColorAnimation {
            duration: root.theme.animationFast
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: root.savedAtFormatted
        visible: root.savedAtFormatted !== ""
        pointSize: root.theme.fontSizeXS
        color: root.theme.mOnSurfaceVariant
        elide: Text.ElideRight
      }
    }

    NButton {
      id: applyBtn
      text: pluginApi?.tr("panel.action-apply")
      icon: "download"
      enabled: !(service?.isBusy ?? false)
      Layout.alignment: Qt.AlignVCenter
      onClicked: {
        service?.applyProfile(root.profileName, root.includeWallpapers, null, root.pluginApi);
        if (root.panelRef)
          pluginApi?.closePanel(pluginApi.panelOpenScreen);
      }
    }

    AtmoIconButton {
      id: wallpaperToggle
      tooltipApi: root.pluginApi
      icon: "photo"
      tooltipText: pluginApi?.tr("panel.include-wallpapers")
      baseSize: Math.round(root.theme.fontSizeXXL * root.theme.uiScaleRatio)
      colorBg: "transparent"
      colorFg: root.includeWallpapers ? root.theme.mPrimary : root.theme.mOnSurfaceVariant
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.includeWallpapers = !root.includeWallpapers
    }

    AtmoIconButton {
      id: dotsBtn
      tooltipApi: root.pluginApi
      icon: "dots-vertical"
      tooltipText: pluginApi?.tr("panel.more-actions")
      baseSize: Math.round(root.theme.fontSizeXXL * root.theme.uiScaleRatio)
      colorBg: "transparent"
      colorFg: root.theme.mOnSurfaceVariant
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.openProfileMenu()
    }
  }
}

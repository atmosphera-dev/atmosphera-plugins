/*
 * SPDX-FileCopyrightText: 2025 cod3ddot@proton.me
 *
 * SPDX-License-Identifier: MIT
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import qs.Commons
import qs.Widgets

import qs.Modules.Bar.Extras

Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // Plugin API (injected by PluginPanelSlot)
    property var pluginApi: null
    readonly property var pluginCore: pluginApi?.mainInstance
    readonly property var settingsConsumer: pluginCore?.settingsConsumerFor(pluginApi?.settingsContext)

    // SmartPanel properties (required for panel behavior)
    readonly property Rectangle geometryPlaceholder: panelContainer
    readonly property bool allowAttach: true

    readonly property int contentPreferredWidth: 420 * root.theme.uiScaleRatio
    readonly property int contentPreferredHeight: 170 * root.theme.uiScaleRatio

    anchors.fill: parent

    component GPUButton: Rectangle {
        property var theme
        id: gpuButton

        required property int mode

        readonly property bool _current: mode === root.pluginCore?.mode
        readonly property bool _pending: mode === root.pluginCore?.pendingMode
        readonly property bool _supported: root.pluginCore?.isModeSupported(mode) ?? false

        readonly property bool _hovered: mouse.hovered

        readonly property bool _enabled: {
            const available = root.pluginCore?.available && !root.pluginCore?.busy;
            return available && _supported;
        }

        readonly property bool _interactive: {
            // make sure that we can only switch back to current mode
            // this is useful because it allows us to "cancel"
            // the switch
            // TODO: investigate how supergfxctl behaves after switching back and
            // forth without performing necessary steps (pending action) to apply the mode switch
            const active = _current && root.pluginCore?.pendingMode === Main.SGFXMode.None;

            return _enabled && !_pending && !active;
        }

        readonly property color textColor: {
            // instead of using _enabled
            // retain text color if busy
            // lower opacity will signal the button is currently disabled
            if (!root.pluginCore?.available || !_supported) {
                return gpuButton.theme.mOutline;
            }

            if (_hovered) {
                return gpuButton.theme.mTertiary;
            }

            if (_pending) {
                return gpuButton.theme.mOnTertiary;
            }

            if (_current) {
                return gpuButton.theme.mOnPrimary;
            }

            return gpuButton.theme.mPrimary;
        }

        readonly property color backgroundColor: {
            // retain background color if busy
            // opacity will signal the button is currently disabled
            if (!root.pluginCore?.available || !_supported) {
                return Qt.lighter(gpuButton.theme.mSurfaceVariant, 1.2);
            }

            if (_hovered) {
                return "transparent";
            }

            if (_current) {
                return gpuButton.theme.mPrimary;
            }

            if (_pending) {
                return gpuButton.theme.mTertiary;
            }

            // non-current default
            return "transparent";
        }

        readonly property color borderColor: {
            if (!_enabled) {
                return gpuButton.theme.mOutline;
            }

            if (_pending || _hovered) {
                return gpuButton.theme.mTertiary;
            }

            return gpuButton.theme.mPrimary;
        }

        readonly property ColorAnimation animationBehaviour: ColorAnimation {
            duration: gpuButton.theme.animationFast
            easing.type: Easing.OutCubic
        }

        Layout.fillWidth: true
        implicitWidth: contentRow.implicitWidth + (gpuButton.theme.marginL * 2)
        implicitHeight: contentRow.implicitHeight + (gpuButton.theme.marginL * 2)

        radius: gpuButton.theme.iRadiusS
        color: backgroundColor
        border.width: gpuButton.theme.borderM
        border.color: borderColor

        opacity: _enabled ? 1.0 : 0.6

        Behavior on color {
            animation: gpuButton.animationBehaviour
        }

        Behavior on border.color {
            animation: gpuButton.animationBehaviour
        }

        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: gpuButton.theme.marginXS

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/AtmoIcon.qml
            AtmoIcon {
                icon: root.pluginCore?.getModeIcon(mode) ?? ""
                pointSize: gpuButton.theme.fontSizeL
                color: gpuButton.textColor

                Behavior on color {
                    animation: gpuButton.animationBehaviour
                }
            }

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/NText.qml
            NText {
                text: root.pluginCore?.getModeLabel(mode) ?? ""
                pointSize: gpuButton.theme.fontSizeM
                font.weight: gpuButton.theme.fontWeightBold
                color: gpuButton.textColor

                Behavior on color {
                    animation: gpuButton.animationBehaviour
                }
            }
        }

        TapHandler {
            enabled: gpuButton._interactive
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.pluginCore?.setMode(gpuButton.mode, root.pluginApi?.settingsContext)
        }

        HoverHandler {
            id: mouse
            enabled: gpuButton._interactive
            cursorShape: Qt.PointingHandCursor
        }
    }

    component Header: NBox {
        property var theme
        id: header

        Layout.fillWidth: true
        Layout.preferredHeight: headerRow.implicitHeight + header.theme.marginM * 2

        RowLayout {
            id: headerRow
            anchors.fill: parent
            anchors.margins: header.theme.marginM
            spacing: header.theme.marginM

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/AtmoIcon.qml
            AtmoIcon {
                icon: root.pluginCore?.getModeIcon(pluginCore?.mode) ?? ""
                pointSize: header.theme.fontSizeXXL
                color: header.theme.mPrimary
            }

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/NText.qml
            NText {
                Layout.fillWidth: true
                text: root.pluginApi?.tr("gpu") ?? ""
                pointSize: header.theme.fontSizeL
                font.weight: header.theme.fontWeightBold
                color: header.theme.mOnSurface
            }

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/AtmoIconButton.qml
            AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: root.pluginCore?.getActionIcon(root.pluginCore?.pendingAction) ?? ""
                tooltipText: root.pluginCore?.getActionLabel(root.pluginCore?.pendingAction) ?? ""
                baseSize: header.theme.baseWidgetSize * 0.8
                visible: root.pluginCore?.hasPendingAction ?? false
                onClicked: root.pluginApi?.requestShellPanel?.(root, "sessionMenu", { action: "toggle" })
            }

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/AtmoIconButton.qml
            AtmoIconButton {
                id: refreshButton
                tooltipApi: root.pluginApi
                icon: "refresh"
                tooltipText: I18n.tr("tooltips.refresh")
                baseSize: header.theme.baseWidgetSize * 0.8
                enabled: root.pluginCore?.available && !root.pluginCore?.busy
                onClicked: root.settingsConsumer?.refresh()

                RotationAnimation {
                    id: rotationAnimator
                    target: refreshButton
                    property: "rotation"
                    to: 360
                    duration: 2000
                    loops: Animation.Infinite
                    running: root.pluginCore?.busy
                }
            }

            // https://github.com/noctalia-dev/noctalia-shell/blob/main/Widgets/AtmoIconButton.qml
            AtmoIconButton {
                tooltipApi: root.pluginApi
                icon: "close"
                tooltipText: I18n.tr("tooltips.close")
                baseSize: header.theme.baseWidgetSize * 0.8
                onClicked: root.pluginApi?.withCurrentScreen(screen => {
                    root.pluginApi?.closePanel(screen);
                })
            }
        }
    }

    Rectangle {
        id: panelContainer
        x: root.theme.marginM
        y: root.theme.marginM
        color: "transparent"

        ColumnLayout {
            spacing: root.theme.marginM

            Header {
              theme: root.theme
            }

            RowLayout {
                spacing: root.theme.marginM

                GPUButton {
                    theme: root.theme
                    mode: Main.SGFXMode.Integrated
                }
                GPUButton {
                    theme: root.theme
                    mode: Main.SGFXMode.Hybrid
                }
                GPUButton {
                    theme: root.theme
                    mode: Main.SGFXMode.AsusMuxDgpu
                }
            }

            RowLayout {
                spacing: root.theme.marginM

                GPUButton {
                    theme: root.theme
                    mode: Main.SGFXMode.AsusEgpu
                }
                GPUButton {
                    theme: root.theme
                    mode: Main.SGFXMode.Vfio
                }
            }
        }
    }
}

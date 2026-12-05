/*
 * SPDX-FileCopyrightText: 2025 cod3ddot@proton.me
 *
 * SPDX-License-Identifier: MIT
 */

pragma ValueTypeBehavior: Addressable

import QtQuick

import Quickshell

import qs.Modules.Bar.Extras
import qs.Services.UI

/**
	Bar widget for showing the current GPU mode, with an optional badge when a pending
	action is available.

	Left click to open the plugin panel
	Right click to open a context menu
 */
Item {
    readonly property var theme: pluginApi?.theme ?? null
    id: root

    // Plugin API (injected by PluginPanelSlot)
    property var pluginApi: null
    readonly property var layout: pluginApi?.layoutFor(root)
    readonly property var pluginCore: pluginApi?.mainInstance
    readonly property var settingsConsumer: pluginCore?.settingsConsumerFor(pluginApi?.settingsContext)

    // Required properties for bar widgets
    property ShellScreen screen
    property string widgetId: ""
    property string section: ""
    property int sectionWidgetIndex: -1
    property int sectionWidgetsCount: 0

    readonly property string currentIcon: pluginCore?.getModeIcon(pluginCore.mode) ?? ""
    readonly property string currentLabel: pluginCore?.getModeLabel(pluginCore.mode) ?? ""

    implicitWidth: pill.width
    implicitHeight: pill.height

    // https://github.com/noctalia-dev/noctalia-shell/blob/main/Modules/Bar/Extras/BarPill.qml
    BarPill {
        id: pill
        tooltipApi: root.pluginApi
        barLayout: root.layout

        screen: root.screen
        oppositeDirection: root.layout?.pillOppositeDirection ?? BarService.getPillDirection(root)

        // makes the tooltip delay shorter
        forceClose: true

        opacity: root.pluginCore?.available ? 1.0 : 0.5
        icon: root.currentIcon
        tooltipText: root.pluginCore?.getTooltip() ?? ""

        onClicked: root.pluginApi?.openPanel(root.screen, this)

        onRightClicked: root.openWidgetMenu(pill)

        Rectangle {
            id: badge
            visible: root.pluginCore?.hasPendingAction ?? false
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 2
            anchors.topMargin: 1
            z: 2
            height: 8
            width: 8
            radius: root.theme.radiusXS
            color: root.theme.mTertiary
            border.color: root.theme.mSurface
            border.width: root.theme.borderS
        }
    }

    function openWidgetMenu(item) {
        root.pluginApi?.showContextMenu(item, () => [
            {
                "label": root.currentLabel,
                "id": "current",
                "icon": root.currentIcon,
                "enabled": false
            },
            {
                "label": root.pluginApi?.tr("context-menu.refresh"),
                "id": "refresh",
                "icon": "refresh",
                "enabled": (root.pluginCore?.available ?? false) && !root.pluginCore?.busy
            },
            {
                "label": "Access settings in the control center",
                "id": "settings-info",
                "icon": "settings",
                "enabled": false
            }
        ], action => {
            if (action === "refresh")
                root.settingsConsumer?.refresh();
        }, { kind: "content" });
    }
}

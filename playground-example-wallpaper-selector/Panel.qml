// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "WallpaperSelection.js" as WallpaperSelection
import qs.Commons
import qs.Services.Theming
import qs.Services.UI
import qs.Widgets

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  property rect panelWorkArea
  readonly property var theme: pluginApi.theme
  readonly property bool isPanelOpen: !!screen && pluginApi.panelOpenScreen === screen
  signal opened()
  signal closed()

  onIsPanelOpenChanged: {
    if (isPanelOpen)
      opened();
    else
      closed();
  }

  function close() {
    pluginApi.closePanel(screen);
  }

  readonly property real contentPreferredWidth: Math.max(800 * root.theme.uiScaleRatio, (screen?.width ?? 0) * 0.5)
  readonly property real contentPreferredHeight: Math.max(650 * root.theme.uiScaleRatio, (screen?.height ?? 0) * 0.5)

  // Positioning
  readonly property string screenBarPosition: {
    const edge = pluginApi.layoutFor(root)?.barPosition;
    return edge && edge !== "none" ? edge : "top";
  }
  readonly property string panelPosition: {
    if (Settings.data.wallpaper.panelPosition === "follow_bar") {
      if (screenBarPosition === "left" || screenBarPosition === "right") {
        return `center_${screenBarPosition}`;
      } else {
        return `${screenBarPosition}_center`;
      }
    } else {
      return Settings.data.wallpaper.panelPosition;
    }
  }
  readonly property bool panelAnchorHorizontalCenter: panelPosition === "center" || panelPosition.endsWith("_center")
  readonly property bool panelAnchorVerticalCenter: panelPosition === "center"
  readonly property bool panelAnchorLeft: panelPosition !== "center" && panelPosition.endsWith("_left")
  readonly property bool panelAnchorRight: panelPosition !== "center" && panelPosition.endsWith("_right")
  readonly property bool panelAnchorBottom: panelPosition.startsWith("bottom_")
  readonly property bool panelAnchorTop: panelPosition.startsWith("top_")

  // Store direct reference to content for instant access
  property var contentItem: null

  // Override keyboard handlers to enable grid navigation
  function onDownPressed() {
    if (!contentItem)
      return;
    let view = contentItem.screenRepeater.itemAt(contentItem.currentScreenIndex);
    if (view?.gridView) {
      if (!view.gridView.hasActiveFocus) {
        view.gridView.forceActiveFocus();
        if (view.gridView.currentIndex < 0 && view.gridView.model.length > 0) {
          view.gridView.currentIndex = 0;
        }
      } else {
        if (view.gridView.currentIndex < 0 && view.gridView.model.length > 0) {
          view.gridView.currentIndex = 0;
        } else {
          view.gridView.moveCurrentIndexDown();
        }
      }
    }
  }

  function onUpPressed() {
    if (!contentItem)
      return;
    let view = contentItem.screenRepeater.itemAt(contentItem.currentScreenIndex);
    if (view?.gridView?.hasActiveFocus) {
      if (view.gridView.currentIndex < 0 && view.gridView.model.length > 0) {
        view.gridView.currentIndex = 0;
      } else {
        view.gridView.moveCurrentIndexUp();
      }
    }
  }

  function onLeftPressed() {
    if (!contentItem)
      return;
    let view = contentItem.screenRepeater.itemAt(contentItem.currentScreenIndex);
    if (view?.gridView?.hasActiveFocus) {
      if (view.gridView.currentIndex < 0 && view.gridView.model.length > 0) {
        view.gridView.currentIndex = 0;
      } else {
        view.gridView.moveCurrentIndexLeft();
      }
    }
  }

  function onRightPressed() {
    if (!contentItem)
      return;
    let view = contentItem.screenRepeater.itemAt(contentItem.currentScreenIndex);
    if (view?.gridView?.hasActiveFocus) {
      if (view.gridView.currentIndex < 0 && view.gridView.model.length > 0) {
        view.gridView.currentIndex = 0;
      } else {
        view.gridView.moveCurrentIndexRight();
      }
    }
  }

  function onReturnPressed() {
    if (!contentItem)
      return;

    // Check if Wallhaven page input has focus
    if (contentItem.wallhavenView && contentItem.wallhavenView.visible && contentItem.wallhavenView.pageInput && contentItem.wallhavenView.pageInput.inputItem.activeFocus) {
      contentItem.wallhavenView.pageInput.submitPage();
      return;
    }

    let view = contentItem.screenRepeater.itemAt(contentItem.currentScreenIndex);
    if (view?.gridView?.hasActiveFocus) {
      let gridView = view.gridView;
      if (gridView.currentIndex >= 0 && gridView.currentIndex < gridView.model.count) {
        var item = gridView.model.get(gridView.currentIndex);
        view.selectItem(item.path, item.isDirectory);
      }
    }
  }

  function onEnterPressed() {
    onReturnPressed();
  }

  Rectangle {
    id: panelContent
    anchors.fill: parent

    property alias wallhavenView: wallhavenView
    property int currentScreenIndex: {
      if (root.screen !== null) {
        for (var i = 0; i < Quickshell.screens.length; i++) {
          if (Quickshell.screens[i].name == root.screen.name) {
            return i;
          }
        }
      }
      return 0;
    }
    property var currentScreen: Quickshell.screens[currentScreenIndex]
    property string filterText: ""
    property string selectedPoolId: ""
    property int appearanceTabIndex: 0
    readonly property bool headerScreensStripAvailable: !Settings.data.wallpaper.setWallpaperOnAllMonitors || Settings.data.wallpaper.enableMultiMonitorDirectories
    readonly property bool headerDevicesButtonVisible: Quickshell.screens.length > 1 || Settings.data.wallpaper.enableMultiMonitorDirectories
    property alias screenRepeater: screenRepeater

    Component.onCompleted: {
      root.contentItem = panelContent;
    }

    // Function to update Wallhaven resolution filter
    function updateWallhavenResolution() {
      if (typeof WallhavenService === "undefined") {
        return;
      }

      var width = Settings.data.wallpaper.wallhavenResolutionWidth || "";
      var height = Settings.data.wallpaper.wallhavenResolutionHeight || "";
      var mode = Settings.data.wallpaper.wallhavenResolutionMode || "atleast";

      if (width && height) {
        var resolution = width + "x" + height;
        if (mode === "atleast") {
          WallhavenService.minResolution = resolution;
          WallhavenService.resolutions = "";
        } else {
          WallhavenService.minResolution = "";
          WallhavenService.resolutions = resolution;
        }
      } else {
        WallhavenService.minResolution = "";
        WallhavenService.resolutions = "";
      }

      // Trigger new search with updated resolution
      if (Settings.data.wallpaper.useWallhaven) {
        if (wallhavenView) {
          wallhavenView.loading = true;
        }
        WallhavenService.search(Settings.data.wallpaper.wallhavenQuery || "", 1);
      }
    }

    color: "transparent"

    // Wallhaven settings popup
    Loader {
      id: wallhavenSettingsPopup
      sourceComponent: WallhavenSettingsPopup {
        screen: root.screen
        pluginApi: root.pluginApi
      }
    }

    // Solid color picker dialog
    ColorPickerDialog {
      id: solidColorPicker
      pluginApi: root.pluginApi
      screen: root.screen
      selectedColor: Settings.data.wallpaper.solidColor
      onColorSelected: color => WallpaperService.setSolidColor(color.toString())
    }

    // Focus management
    Connections {
      target: root
      function onOpened() {
        // Ensure contentItem is set
        if (!root.contentItem) {
          root.contentItem = panelContent;
        }
        // Reset grid view selections
        for (var i = 0; i < screenRepeater.count; i++) {
          let item = screenRepeater.itemAt(i);
          if (item && item.gridView) {
            item.gridView.currentIndex = -1;
          }
        }
        if (wallhavenView && wallhavenView.gridView) {
          wallhavenView.gridView.currentIndex = -1;
        }
        panelContent.appearanceTabIndex = Settings.data.colorSchemes.darkMode ? 1 : 0;
        WallpaperService.wallpaperSelectionAppearance = panelContent.appearanceTabIndex === 1 ? "dark" : "light";
        // Give initial focus to search input
        Qt.callLater(() => {
          if (searchInput.inputItem) {
            searchInput.inputItem.forceActiveFocus();
          }
        });
      }
    }

    // Debounce timer for search
    Timer {
      id: searchDebounceTimer
      interval: 150
      onTriggered: {
        panelContent.filterText = searchInput.text;
        // Trigger update on all screen views
        for (var i = 0; i < screenRepeater.count; i++) {
          let item = screenRepeater.itemAt(i);
          if (item && item.updateFiltered) {
            item.updateFiltered();
          }
        }
      }
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: root.theme.marginL
      spacing: root.theme.marginM

      // Debounce timer for Wallhaven search
      Timer {
        id: wallhavenSearchDebounceTimer
        interval: 500
        onTriggered: {
          Settings.data.wallpaper.wallhavenQuery = searchInput.text;
          if (typeof WallhavenService !== "undefined") {
            wallhavenView.loading = true;
            WallhavenService.search(searchInput.text, 1);
          }
        }
      }

      // Header
      NBox {
        Layout.fillWidth: true
        Layout.preferredHeight: headerColumn.implicitHeight + root.theme.margin2L
        color: root.theme.mSurfaceVariant

        ColumnLayout {
          id: headerColumn
          anchors.fill: parent
          anchors.margins: root.theme.marginL
          spacing: root.theme.marginM

          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM

            AtmoIcon {
              icon: Icon.settingsWallpaperSelector
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mPrimary
            }

            NText {
              text: I18n.tr("wallpaper.panel.title")
              pointSize: root.theme.fontSizeL
              font.weight: root.theme.fontWeightBold
              color: root.theme.mOnSurface
              Layout.fillWidth: true
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              visible: Settings.data.wallpaper.enabled
              icon: Icon.darkMode
              tooltipText: Settings.data.wallpaper.linkLightAndDarkWallpapers ? I18n.tr("wallpaper.panel.header-separate-light-dark-tooltip") : I18n.tr("wallpaper.panel.header-link-light-dark-tooltip")
              baseSize: root.theme.baseWidgetSize * 0.8
              // Inactive uses AtmoIconButton's native translucent background.
              Binding on colorBg {
                when: !Settings.data.wallpaper.linkLightAndDarkWallpapers
                value: root.theme.mPrimary
                restoreMode: Binding.RestoreBindingOrValue
              }
              colorFg: !Settings.data.wallpaper.linkLightAndDarkWallpapers ? root.theme.mOnPrimary : root.theme.mPrimary
              onClicked: Settings.data.wallpaper.linkLightAndDarkWallpapers = !Settings.data.wallpaper.linkLightAndDarkWallpapers
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              visible: Settings.data.wallpaper.enabled && panelContent.headerDevicesButtonVisible
              icon: Icon.devices
              tooltipText: Settings.data.wallpaper.setWallpaperOnAllMonitors ? I18n.tr("wallpaper.panel.header-devices-apply-all-tooltip") : I18n.tr("wallpaper.panel.header-devices-per-monitor-tooltip")
              baseSize: root.theme.baseWidgetSize * 0.8
              Binding on colorBg {
                when: !Settings.data.wallpaper.setWallpaperOnAllMonitors
                value: root.theme.mPrimary
                restoreMode: Binding.RestoreBindingOrValue
              }
              colorFg: !Settings.data.wallpaper.setWallpaperOnAllMonitors ? root.theme.mOnPrimary : root.theme.mPrimary
              onClicked: Settings.data.wallpaper.setWallpaperOnAllMonitors = !Settings.data.wallpaper.setWallpaperOnAllMonitors
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: Icon.palette
              tooltipText: I18n.tr("wallpaper.panel.solid-color-tooltip")
              baseSize: root.theme.baseWidgetSize * 0.8
              colorBg: Settings.data.wallpaper.useSolidColor ? root.theme.mPrimary : root.theme.mSurfaceVariant
              colorFg: Settings.data.wallpaper.useSolidColor ? root.theme.mOnPrimary : root.theme.mPrimary
              onClicked: solidColorPicker.open()
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: Icon.close
              tooltipText: I18n.tr("common.close")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: root.close()
            }
          }

          NDivider {
            Layout.fillWidth: true
          }

          NTabBar {
            id: appearanceTabBar
            visible: Settings.data.wallpaper.enabled && !Settings.data.wallpaper.linkLightAndDarkWallpapers
            Layout.fillWidth: true
            currentIndex: panelContent.appearanceTabIndex
            spacing: root.theme.marginM
            distributeEvenly: true

            onCurrentIndexChanged: {
              if (currentIndex < 0) {
                return;
              }
              panelContent.appearanceTabIndex = currentIndex;
              WallpaperService.wallpaperSelectionAppearance = currentIndex === 1 ? "dark" : "light";
              Settings.data.colorSchemes.darkMode = currentIndex === 1;
            }

            NTabButton {
              text: I18n.tr("wallpaper.panel.appearance-light-tab")
              tabIndex: 0
              checked: appearanceTabBar.currentIndex === 0
            }
            NTabButton {
              text: I18n.tr("wallpaper.panel.appearance-dark-tab")
              tabIndex: 1
              checked: appearanceTabBar.currentIndex === 1
            }
          }

          NTabBar {
            id: screenTabBar
            visible: panelContent.headerScreensStripAvailable
            Layout.fillWidth: true
            currentIndex: panelContent.currentScreenIndex
            onCurrentIndexChanged: panelContent.currentScreenIndex = screenTabBar.currentIndex
            spacing: root.theme.marginM
            distributeEvenly: true

            Repeater {
              model: Quickshell.screens
              NTabButton {
                required property var modelData
                required property int index
                text: modelData.name || `Screen ${index + 1}`
                tabIndex: index
                checked: screenTabBar.currentIndex === index
              }
            }
          }

          // Unified search input and source
          RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.marginM

            NTextInput {
              id: searchInput
              tooltipApi: root.pluginApi
              placeholderText: Settings.data.wallpaper.useWallhaven ? I18n.tr("placeholders.search-wallhaven") : I18n.tr("placeholders.search-wallpapers")
              fontSize: root.theme.fontSizeM
              Layout.fillWidth: true

              property bool initializing: true
              Component.onCompleted: {
                // Initialize text based on current mode
                if (Settings.data.wallpaper.useWallhaven) {
                  searchInput.text = Settings.data.wallpaper.wallhavenQuery || "";
                } else {
                  searchInput.text = panelContent.filterText || "";
                }
                // Give focus to search input
                if (searchInput.inputItem && searchInput.inputItem.visible) {
                  searchInput.inputItem.forceActiveFocus();
                }
                // Mark initialization as complete after a short delay
                Qt.callLater(function () {
                  searchInput.initializing = false;
                });
              }

              Connections {
                target: Settings.data.wallpaper
                function onUseWallhavenChanged() {
                  // Update text when mode changes
                  if (Settings.data.wallpaper.useWallhaven) {
                    searchInput.text = Settings.data.wallpaper.wallhavenQuery || "";
                  } else {
                    searchInput.text = panelContent.filterText || "";
                  }
                }
              }

              onTextChanged: {
                // Don't trigger search during initialization - Component.onCompleted will handle initial search
                if (initializing) {
                  return;
                }
                if (Settings.data.wallpaper.useWallhaven) {
                  wallhavenSearchDebounceTimer.restart();
                } else {
                  searchDebounceTimer.restart();
                }
              }

              onEditingFinished: {
                if (Settings.data.wallpaper.useWallhaven) {
                  wallhavenSearchDebounceTimer.stop();
                  // Only search if the query actually changed
                  if (typeof WallhavenService !== "undefined" && text !== WallhavenService.currentQuery) {
                    Settings.data.wallpaper.wallhavenQuery = text;
                    wallhavenView.loading = true;
                    WallhavenService.search(text, 1);
                  }
                }
              }

              NInputGuard {
                target: searchInput
                focusTarget: searchInput.inputItem
              }
              Keys.onPressed: event => {
                if (Keybinds.checkKey(event, 'down', Settings)) {
                  if (Settings.data.wallpaper.useWallhaven) {
                    if (wallhavenView && wallhavenView.gridView) {
                      wallhavenView.gridView.forceActiveFocus();
                    }
                  } else {
                    let currentView = screenRepeater.itemAt(panelContent.currentScreenIndex);
                    if (currentView && currentView.gridView) {
                      currentView.gridView.forceActiveFocus();
                    }
                  }
                  event.accepted = true;
                }
              }
            }

            AtmoIconButton {
              tooltipApi: root.pluginApi
              icon: Icon.colorSwatch
              tooltipText: Settings.data.colorSchemes.useWallpaperColors ? I18n.tr("wallpaper.panel.color-extraction-enabled") : I18n.tr("wallpaper.panel.color-extraction-disabled")
              baseSize: root.theme.baseWidgetSize * 0.8
              onClicked: {
                Settings.data.colorSchemes.useWallpaperColors = !Settings.data.colorSchemes.useWallpaperColors;
                if (Settings.data.colorSchemes.useWallpaperColors) {
                  AppThemeService.generate();
                } else {
                  ColorSchemeService.setPredefinedScheme(Settings.data.colorSchemes.predefinedScheme);
                }
              }
            }

            NComboBox {
              id: colorSchemeComboBox
              tooltipApi: root.pluginApi
              Layout.fillWidth: false
              Layout.minimumWidth: 200
              minimumWidth: 200

              property bool _initialized: false
              property bool _userChanging: false
              Component.onCompleted: Qt.callLater(() => {
                _initialized = true;
              })

              model: Settings.data.colorSchemes.useWallpaperColors ? TemplateProcessor.schemeTypes : ColorSchemeService.schemes.map(s => ({
                "key": ColorSchemeService.getBasename(s),
                "name": ColorSchemeService.getBasename(s)
              }))
              currentKey: Settings.data.colorSchemes.useWallpaperColors ? Settings.data.colorSchemes.generationMethod : Settings.data.colorSchemes.predefinedScheme
              onCurrentKeyChanged: {
                if (!_initialized)
                  return;
                if (_userChanging) {
                  _userChanging = false;
                  return;
                }
                schemeGlowAnimation.restart();
              }
              onSelected: key => {
                _userChanging = true;
                if (Settings.data.colorSchemes.useWallpaperColors) {
                  Settings.data.colorSchemes.generationMethod = key;
                  AppThemeService.generate();
                } else {
                  ColorSchemeService.setPredefinedScheme(key);
                }
                Qt.callLater(() => {
                  _userChanging = false;
                });
              }

              SequentialAnimation {
                id: schemeGlowAnimation
                NumberAnimation {
                  target: colorSchemeComboBox
                  property: "opacity"
                  to: 0.3
                  duration: root.theme.animationSlow
                  easing.type: Easing.OutCubic
                }
                NumberAnimation {
                  target: colorSchemeComboBox
                  property: "opacity"
                  to: 1.0
                  duration: root.theme.animationSlow
                  easing.type: Easing.InCubic
                }
              }
            }

            NComboBox {
              id: sourceComboBox
              tooltipApi: root.pluginApi
              Layout.fillWidth: false

              // Build model: local + pools + wallhaven
              model: {
                var items = [];
                items.push({
                             "key": "local",
                             "name": I18n.tr("common.local")
                           });
                // Add wallpaper provider pools
                if (typeof WallpaperProviderRegistry !== "undefined") {
                  var pools = WallpaperProviderRegistry.availablePools();
                  for (var pi = 0; pi < pools.length; pi++) {
                    items.push({
                                 "key": "pool:" + pools[pi].id,
                                 "name": pools[pi].label || pools[pi].id
                               });
                  }
                }
                items.push({
                             "key": "wallhaven",
                             "name": I18n.tr("wallpaper.panel.source-wallhaven")
                           });
                return items;
              }
              currentKey: Settings.data.wallpaper.useWallhaven ? "wallhaven" : (panelContent.selectedPoolId ? "pool:" + panelContent.selectedPoolId : "local")
              property bool skipNextSelected: false
              Component.onCompleted: {
                skipNextSelected = true;
                Qt.callLater(function () {
                  skipNextSelected = false;
                });
              }
              onSelected: key => {
                if (skipNextSelected) {
                  return;
                }
                var useWallhaven = (key === "wallhaven");
                var isPool = key.startsWith("pool:");
                Settings.data.wallpaper.useWallhaven = useWallhaven;

                if (isPool) {
                  panelContent.selectedPoolId = key.substring(5);
                } else {
                  panelContent.selectedPoolId = "";
                }

                // Update search input text based on mode
                if (useWallhaven) {
                  searchInput.text = Settings.data.wallpaper.wallhavenQuery || "";
                } else {
                  searchInput.text = panelContent.filterText || "";
                }
                if (useWallhaven && typeof WallhavenService !== "undefined") {
                  WallhavenService.categories = Settings.data.wallpaper.wallhavenCategories;
                  WallhavenService.purity = Settings.data.wallpaper.wallhavenPurity;
                  WallhavenService.sorting = Settings.data.wallpaper.wallhavenSorting;
                  WallhavenService.order = Settings.data.wallpaper.wallhavenOrder;
                  panelContent.updateWallhavenResolution();
                  if (wallhavenView && wallhavenView.initialized && !WallhavenService.fetching) {
                    wallhavenView.loading = true;
                    WallhavenService.search(Settings.data.wallpaper.wallhavenQuery || "", WallhavenService.currentPage);
                  }
                }

                // Refresh wallpaper lists to reflect pool selection
                WallpaperLibrary.refresh();
              }
            }

            // Settings button (only visible for Wallhaven)
            AtmoIconButton {
              id: wallhavenSettingsButton
              tooltipApi: root.pluginApi
              icon: Icon.settings
              tooltipText: I18n.tr("wallpaper.panel.wallhaven-settings-title")
              baseSize: root.theme.baseWidgetSize * 0.8
              visible: Settings.data.wallpaper.useWallhaven
              onClicked: {
                if (searchInput.inputItem) {
                  searchInput.inputItem.focus = false;
                }
                if (wallhavenSettingsPopup.item) {
                  wallhavenSettingsPopup.item.showAt(wallhavenSettingsButton);
                }
              }
            }
          }
        }
      }

      // Content stack: Wallhaven or Local
      NBox {
        Layout.fillWidth: true
        Layout.fillHeight: true
        color: root.theme.mSurfaceVariant

        StackLayout {
          id: contentStack
          anchors.fill: parent
          anchors.margins: root.theme.marginL

          currentIndex: Settings.data.wallpaper.useWallhaven ? 1 : 0

          // Local wallpapers
          StackLayout {
            id: screenStack
            currentIndex: panelContent.currentScreenIndex

            Repeater {
              id: screenRepeater
              model: Quickshell.screens
              delegate: WallpaperScreenView {
                required property var modelData
                targetScreen: modelData
              }
            }
          }

          // Wallhaven wallpapers
          WallhavenView {
            id: wallhavenView
            targetScreenName: Settings.data.wallpaper.setWallpaperOnAllMonitors ? undefined : (panelContent.currentScreen ? panelContent.currentScreen.name : undefined)
          }
        }
      }
    }
  }

  // Component for each screen's wallpaper view
  component WallpaperScreenView: Item {
    id: wallpaperScreenView
    property var targetScreen
    property alias gridView: wallpaperGridView

    property string currentWallpaper: ""
    property var filteredItems: []
    readonly property string currentBrowsePath: WallpaperLibrary.getCurrentBrowsePath(targetScreen?.name ?? "")
    readonly property bool isBrowseMode: Settings.data.wallpaper.viewMode === "browse"

    // ListModel for the grid: enables animated favorite reordering via move().
    ListModel {
      id: wallpaperModel
    }

    // Favorited paths (any light/dark) first, then the rest.
    function sortFavoritesToTop(items) {
      var favs = [];
      var rest = [];
      for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (!it.isDirectory && WallpaperService.isFavorite(it.path)) {
          favs.push(it);
        } else {
          rest.push(it);
        }
      }
      return favs.concat(rest);
    }

    // When skipSync is true the caller will animate the model itself.
    function updateFiltered(skipSync) {
      const combinedItems = WallpaperLibrary.entries(targetScreen?.name ?? "", panelContent.selectedPoolId, true);

      // Apply filter if text is present
      if (!panelContent.filterText || panelContent.filterText.trim().length === 0) {
        filteredItems = combinedItems;
        if (!skipSync)
          syncModel();
        return;
      }

      const results = FuzzySort.go(panelContent.filterText.trim(), combinedItems, {
                                     "key": 'name',
                                     "limit": 200
                                   });
      var filtered = results.map(function fuzzyEntry(r) {
        return r.obj;
      });
      filteredItems = sortFavoritesToTop(filtered);
      if (!skipSync)
        syncModel();
    }

    // Copy filteredItems into the ListModel (full rebuild, no animation).
    function syncModel() {
      wallpaperModel.clear();
      for (var i = 0; i < filteredItems.length; i++) {
        wallpaperModel.append(filteredItems[i]);
      }
      wallpaperGridView.currentIndex = -1;
      wallpaperGridView.positionViewAtBeginning();
    }

    // Animate a single item moving to its new position after a favorite toggle.
    function handleFavoriteMove(path) {
      // Find where the item currently sits in the model
      var fromIndex = -1;
      for (var i = 0; i < wallpaperModel.count; i++) {
        if (wallpaperModel.get(i).path === path) {
          fromIndex = i;
          break;
        }
      }
      if (fromIndex === -1)
        return;

      // Find where it should be in the freshly-computed filteredItems
      var toIndex = -1;
      for (var j = 0; j < filteredItems.length; j++) {
        if (filteredItems[j].path === path) {
          toIndex = j;
          break;
        }
      }
      if (toIndex === -1 || fromIndex === toIndex)
        return;

      wallpaperGridView.animateMovement = true;
      wallpaperModel.move(fromIndex, toIndex, 1);
      animateMovementResetTimer.restart();
    }

    // Turn off move animations shortly after the move completes so that
    // non-favorite model rebuilds (sort, filter, navigation) don't animate.
    Timer {
      id: animateMovementResetTimer
      readonly property int settleDelay: 50
      interval: root.theme.animationNormal + settleDelay
      onTriggered: {
        wallpaperGridView.animateMovement = false;
        reconcileModel();
      }
    }

    // Reorder wallpaperModel to match filteredItems using in-place moves.
    // Avoids clear+rebuild which would destroy delegates and flash thumbnails.
    function reconcileModel() {
      for (var i = 0; i < filteredItems.length; i++) {
        var currentPos = -1;
        for (var j = i; j < wallpaperModel.count; j++) {
          if (wallpaperModel.get(j).path === filteredItems[i].path) {
            currentPos = j;
            break;
          }
        }
        if (currentPos !== -1 && currentPos !== i) {
          wallpaperModel.move(currentPos, i, 1);
        }
      }
    }

    Component.onCompleted: {
      refreshWallpaperScreenData();
    }

    Connections {
      target: WallpaperService
      function onWallpaperChanged(screenName, path) {
        if (targetScreen !== null && screenName === targetScreen.name) {
          currentWallpaper = WallpaperLibrary.currentPath(targetScreen.name, WallpaperService.wallpaperSelectionAppearance);
        }
      }
      function onWallpaperSelectionAppearanceChanged() {
        if (targetScreen !== null) {
          currentWallpaper = WallpaperLibrary.currentPath(targetScreen.name, WallpaperService.wallpaperSelectionAppearance);
          updateFiltered(false);
        }
      }
      function onFavoritesChanged(path) {
        updateFiltered(true);   // recompute filteredItems but skip full model rebuild
        handleFavoriteMove(path); // animate the item to its new position
      }
    }

    Connections {
      target: WallpaperLibrary
      function onEntriesChanged(screenName, count) {
        if (WallpaperSelection.isScreenPublication(screenName, targetScreen))
          refreshWallpaperScreenData();
      }
    }

    function refreshWallpaperScreenData() {
      if (!targetScreen)
        return;
      currentWallpaper = WallpaperLibrary.currentPath(targetScreen.name, WallpaperService.wallpaperSelectionAppearance);
      updateFiltered();
    }

    function selectItem(path, isDirectory) {
      WallpaperSelection.pickGalleryItem(WallpaperLibrary, path, isDirectory, targetScreen?.name, WallpaperService.wallpaperSelectionAppearance);
    }

    // Helper function to cycle view modes
    function cycleViewMode() {
      var mode = Settings.data.wallpaper.viewMode;
      if (mode === "single") {
        Settings.data.wallpaper.viewMode = "recursive";
      } else if (mode === "recursive") {
        Settings.data.wallpaper.viewMode = "browse";
      } else {
        Settings.data.wallpaper.viewMode = "single";
      }
    }

    // Helper function to get icon for current view mode
    function getViewModeIcon() {
      var mode = Settings.data.wallpaper.viewMode;
      if (mode === "single")
        return "folder";
      if (mode === "recursive")
        return "folders";
      return "folder-open";
    }

    // Helper function to get tooltip for current view mode
    function getViewModeTooltip() {
      var mode = Settings.data.wallpaper.viewMode;
      var modeName;
      if (mode === "single")
        modeName = I18n.tr("panels.wallpaper.view-mode-single");
      else if (mode === "recursive")
        modeName = I18n.tr("panels.wallpaper.view-mode-recursive");
      else
        modeName = I18n.tr("panels.wallpaper.view-mode-browse");
      return I18n.tr("panels.wallpaper.view-mode-cycle-tooltip").replace("{mode}", modeName);
    }

    ColumnLayout {
      anchors.fill: parent
      spacing: root.theme.marginM

      // Combined toolbar: navigation (left) + actions (right)
      RowLayout {
        Layout.fillWidth: true
        spacing: root.theme.marginS

        // Left side: navigation (back, home, path)
        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.navigateUp
          tooltipText: I18n.tr("wallpaper.browse.go-up")
          enabled: isBrowseMode && currentBrowsePath !== WallpaperService.getMonitorDirectory(targetScreen?.name ?? "")
          onClicked: WallpaperLibrary.navigateUp(targetScreen?.name ?? "")
          baseSize: root.theme.baseWidgetSize * 0.8
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.home
          tooltipText: I18n.tr("wallpaper.browse.go-root")
          enabled: isBrowseMode && currentBrowsePath !== WallpaperService.getMonitorDirectory(targetScreen?.name ?? "")
          onClicked: WallpaperLibrary.navigateToRoot(targetScreen?.name ?? "")
          baseSize: root.theme.baseWidgetSize * 0.8
        }

        NScrollText {
          text: isBrowseMode ? currentBrowsePath : WallpaperService.getMonitorDirectory(targetScreen?.name ?? "")
          Layout.fillWidth: true
          scrollMode: NScrollText.ScrollMode.Hover
          fadeCornerRadius: root.theme.radiusM

          NText {
            text: isBrowseMode ? currentBrowsePath : WallpaperService.getMonitorDirectory(targetScreen?.name ?? "")
            pointSize: root.theme.fontSizeS
            color: root.theme.mOnSurfaceVariant
          }
        }

        // Right side: actions (view mode, hide filenames, refresh)
        AtmoIconButton {
          tooltipApi: root.pluginApi
          property string sortOrder: Settings.data.wallpaper.sortOrder || "name"
          icon: {
            if (sortOrder === "date_desc")
              return "clock";
            if (sortOrder === "date_asc")
              return "history";
            if (sortOrder === "name_desc")
              return "sort-descending";
            if (sortOrder === "random")
              return "arrows-shuffle";
            return "sort-ascending";
          }
          tooltipText: {
            if (sortOrder === "date_desc")
              return I18n.tr("wallpaper.panel.sort-date-desc");
            if (sortOrder === "date_asc")
              return I18n.tr("wallpaper.panel.sort-date-asc");
            if (sortOrder === "name_desc")
              return I18n.tr("wallpaper.panel.sort-name-desc");
            if (sortOrder === "random")
              return I18n.tr("wallpaper.panel.sort-random");
            return I18n.tr("wallpaper.panel.sort-name-asc");
          }
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: {
            var next = "name";
            if (sortOrder === "name")
              next = "date_desc";
            else if (sortOrder === "date_desc")
              next = "name"; // Toggle simpler: Name -> Newest -> Name
            // Expanded cycle: Name -> Newest -> Oldest -> Z-A -> Random -> Name
            // User just asked for "newest first", so let's make it easy to reach.
            // Let's do: Name (A-Z) -> Newest -> Oldest -> Name (Z-A) -> ...

            if (sortOrder === "name")
              next = "date_desc";
            else if (sortOrder === "date_desc")
              next = "date_asc";
            else if (sortOrder === "date_asc")
              next = "name_desc";
            else if (sortOrder === "name_desc")
              next = "random";
            else
              next = "name";

            Settings.data.wallpaper.sortOrder = next;
          }
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: getViewModeIcon()
          tooltipText: getViewModeTooltip()
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: cycleViewMode()
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Settings.data.wallpaper.hideWallpaperFilenames ? "id-off" : "id"
          tooltipText: Settings.data.wallpaper.hideWallpaperFilenames ? I18n.tr("panels.wallpaper.settings-hide-wallpaper-filenames-tooltip-show") : I18n.tr("panels.wallpaper.settings-hide-wallpaper-filenames-tooltip-hide")
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: Settings.data.wallpaper.hideWallpaperFilenames = !Settings.data.wallpaper.hideWallpaperFilenames
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Settings.data.wallpaper.showHiddenFiles ? "eye" : "eye-closed"
          tooltipText: Settings.data.wallpaper.showHiddenFiles ? I18n.tr("panels.wallpaper.settings-show-hidden-files-tooltip-hide") : I18n.tr("panels.wallpaper.settings-show-hidden-files-tooltip-show")
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: Settings.data.wallpaper.showHiddenFiles = !Settings.data.wallpaper.showHiddenFiles
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.refresh
          tooltipText: I18n.tr("tooltips.refresh-wallpaper-list")
          baseSize: root.theme.baseWidgetSize * 0.8
          onClicked: WallpaperLibrary.refresh()
        }
      }

      NGridView {
        id: wallpaperGridView

        Layout.fillWidth: true
        Layout.fillHeight: true

        visible: !WallpaperLibrary.scanning
        interactive: true
        keyNavigationEnabled: true
        keyNavigationWraps: false
        highlightFollowsCurrentItem: false
        currentIndex: -1

        model: wallpaperModel

        Component.onCompleted: {
          positionViewAtBeginning();
        }

        property int columns: (screen.width > 1920) ? 5 : 4
        property int itemSize: cellWidth

        cellWidth: Math.floor((availableWidth - leftMargin - rightMargin) / columns)
        cellHeight: Math.floor(itemSize * 0.7) + root.theme.marginXS + root.theme.fontSizeXS + root.theme.marginM

        leftMargin: root.theme.marginS
        rightMargin: root.theme.marginS
        topMargin: root.theme.marginS
        bottomMargin: root.theme.marginS

        onCurrentIndexChanged: {
          if (currentIndex >= 0) {
            positionViewAtIndex(currentIndex, GridView.Contain);
          }
        }

        onKeyPressed: event => {
          if (Keybinds.checkKey(event, 'enter', Settings)) {
            if (currentIndex >= 0 && currentIndex < filteredItems.length) {
              selectItem(filteredItems[currentIndex]);
            }
            event.accepted = true;
          }
        }

        delegate: Item {
          id: wallpaperItemWrapper
          required property int index
          required property var model
          width: wallpaperGridView.cellWidth
          height: wallpaperGridView.cellHeight

          ColumnLayout {
            id: wallpaperItem
            anchors.fill: parent
            anchors.margins: root.theme.marginXS

            property string wallpaperPath: model.path ?? ""
            property bool isDirectory: model.isDirectory ?? false
            property bool isSelected: !isDirectory && (wallpaperPath === currentWallpaper)
            readonly property var favorite: isDirectory ? null : WallpaperService.favoriteEntryForPath(wallpaperPath)
            property bool isFavorited: favorite !== null
            property string filename: model.name ?? wallpaperPath.split('/').pop()

            spacing: root.theme.marginXS

            Item {
              id: imageContainer
              Layout.fillWidth: true
              Layout.fillHeight: true

              property real imageHeight: Math.round(wallpaperGridView.itemSize * 0.67)

              // Directory display
              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: imageContainer.imageHeight
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                visible: wallpaperItem.isDirectory
                border.color: wallpaperGridView.currentIndex === index ? root.theme.mHover : root.theme.mSurface
                border.width: Math.max(1, root.theme.borderL * 1.5)

                ColumnLayout {
                  anchors.centerIn: parent
                  spacing: root.theme.marginS

                  AtmoIcon {
                    icon: Icon.folder
                    pointSize: root.theme.fontSizeXXXL
                    color: root.theme.mPrimary
                    Layout.alignment: Qt.AlignHCenter
                  }
                }
              }

              // Image display (for non-directories)
              NImageRounded {
                id: img
                tooltipApi: root.pluginApi
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: imageContainer.imageHeight
                visible: !wallpaperItem.isDirectory
                imagePath: wallpaperItem.isDirectory ? "" : wallpaperItem.wallpaperPath
                active: root.isPanelOpen && !Settings.data.wallpaper.useWallhaven && !wallpaperItem.isDirectory
                normalize: true
                animationIntent: "still"
                fallbackIcon: "image"
                radius: root.theme.radiusM
                borderColor: {
                  if (wallpaperItem.isSelected) {
                    return root.theme.mSecondary;
                  }
                  if (wallpaperGridView.currentIndex === index) {
                    return root.theme.mHover;
                  }
                  return root.theme.mSurface;
                }
                borderWidth: Math.max(1, root.theme.borderL * 1.5)
                imageFillMode: Image.PreserveAspectCrop
              }

              // The shared image owns its error glyph/reason. Keep this backing
              // surface behind it so an ordinary placeholder cannot hide failure.
              Rectangle {
                z: -1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: imageContainer.imageHeight
                color: root.theme.mSurfaceVariant
                radius: root.theme.radiusM
                visible: !wallpaperItem.isDirectory && img.status !== Image.Ready

                AtmoIcon {
                  visible: img.status !== Image.Error
                  icon: Icon.image
                  pointSize: root.theme.fontSizeL
                  color: root.theme.mOnSurfaceVariant
                  anchors.centerIn: parent
                }
              }

              NBusyIndicator {
                anchors.centerIn: img
                visible: !wallpaperItem.isDirectory && img.status === Image.Loading
                running: visible
                size: 18
              }

              Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: root.theme.marginS
                width: 28
                height: 28
                radius: width / 2
                z: 6
                color: root.theme.mSecondary
                border.color: root.theme.mOutline
                border.width: root.theme.borderS
                visible: wallpaperItem.isSelected

                AtmoIcon {
                  icon: Icon.check
                  pointSize: root.theme.fontSizeM
                  color: root.theme.mOnSecondary
                  anchors.centerIn: parent
                }

                MouseArea {
                  anchors.fill: parent
                  onClicked: {}
                }
              }

              // Favorite star button (top-left)
              Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: root.theme.marginS
                width: 28
                height: 28
                radius: width / 2
                visible: !wallpaperItem.isDirectory && (wallpaperItem.isFavorited || hoverHandler.hovered || wallpaperGridView.currentIndex === index)
                color: {
                  if (wallpaperItem.isFavorited)
                    return starHoverHandler.hovered ? root.theme.mHover : root.theme.mPrimary;
                  return starHoverHandler.hovered ? root.theme.mSurfaceVariant : root.theme.mSurface;
                }
                opacity: wallpaperItem.isFavorited || starHoverHandler.hovered ? 1.0 : 0.7
                z: 11

                Behavior on color {
                  ColorAnimation {
                    duration: root.theme.animationFast
                  }
                }
                Behavior on opacity {
                  NumberAnimation {
                    duration: root.theme.animationFast
                  }
                }

                AtmoIcon {
                  icon: wallpaperItem.isFavorited ? "star-filled" : "star"
                  pointSize: root.theme.fontSizeM
                  color: {
                    if (wallpaperItem.isFavorited)
                      return starHoverHandler.hovered ? root.theme.mOnHover : root.theme.mOnPrimary;
                    return starHoverHandler.hovered ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant;
                  }
                  anchors.centerIn: parent
                }

                HoverHandler {
                  id: starHoverHandler
                }

                TapHandler {
                  onTapped: {
                    var mon = Settings.data.wallpaper.setWallpaperOnAllMonitors ? undefined : (wallpaperScreenView.targetScreen ? wallpaperScreenView.targetScreen.name : undefined);
                    WallpaperService.toggleFavorite(wallpaperItem.wallpaperPath, WallpaperService.wallpaperSelectionAppearance, mon);
                  }
                }
              }

              // Palette color dots (bottom-center, favorites only) — taps must not fall through to selectItem
              Item {
                id: paletteRow
                anchors.bottom: img.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: root.theme.marginS
                z: 10
                implicitWidth: paletteRowRow.implicitWidth
                implicitHeight: paletteRowRow.implicitHeight
                width: implicitWidth
                height: implicitHeight
                visible: wallpaperItem.isFavorited && paletteRow.colors.length > 0

                property int diameter: 25 * root.theme.uiScaleRatio
                readonly property var favData: wallpaperItem.favorite
                property var colors: favData && favData.paletteColors ? favData.paletteColors : []
                property bool isDark: {
                  if (!favData) {
                    return false;
                  }
                  if (favData.appearance === "dark") {
                    return true;
                  }
                  if (favData.appearance === "light") {
                    return false;
                  }
                  return favData.darkMode === true;
                }

                Row {
                  id: paletteRowRow
                  spacing: root.theme.marginXS

                  // Sun/moon only when light/dark share one wallpaper (which appearance the favorite targets)
                  Rectangle {
                    width: paletteRow.diameter
                    height: paletteRow.diameter
                    radius: width * 0.5
                    visible: Settings.data.wallpaper.linkLightAndDarkWallpapers
                    color: root.theme.mSurface
                    border.color: root.theme.mShadow
                    border.width: root.theme.borderS

                    AtmoIcon {
                      icon: paletteRow.isDark ? "dark-mode" : "sun"
                      pointSize: parent.width * 0.45
                      color: root.theme.mOnSurface
                      anchors.centerIn: parent
                    }
                  }

                  Repeater {
                    model: paletteRow.colors

                    Rectangle {
                      required property var modelData
                      width: paletteRow.diameter
                      height: paletteRow.diameter
                      radius: width * 0.5
                      color: modelData
                      border.color: root.theme.mShadow
                      border.width: root.theme.borderS
                    }
                  }
                }

                TapHandler {
                  onTapped: {}
                }
              }

              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: imageContainer.imageHeight
                color: root.theme.mSurface
                radius: root.theme.radiusM
                visible: wallpaperItem.isDirectory || img.status === Image.Ready
                opacity: (hoverHandler.hovered || wallpaperItem.isSelected || wallpaperGridView.currentIndex === index) ? 0 : 0.3
                Behavior on opacity {
                  NumberAnimation {
                    duration: root.theme.animationFast
                  }
                }
              }

              HoverHandler {
                id: hoverHandler
              }

              TapHandler {
                onTapped: {
                  wallpaperGridView.forceActiveFocus();
                  wallpaperGridView.currentIndex = index;
                  selectItem(wallpaperItem.wallpaperPath, wallpaperItem.isDirectory);
                }
              }
            }

            NText {
              text: wallpaperItem.filename
              visible: !Settings.data.wallpaper.hideWallpaperFilenames
              color: (hoverHandler.hovered || wallpaperItem.isSelected || wallpaperGridView.currentIndex === index) ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
              pointSize: root.theme.fontSizeXS
              Layout.fillWidth: true
              Layout.leftMargin: root.theme.marginS
              Layout.rightMargin: root.theme.marginS
              Layout.alignment: Qt.AlignHCenter
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }
          }
        }
      }

      // Empty / scanning state
      Rectangle {
        color: root.theme.mSurface
        radius: root.theme.radiusM
        border.color: root.theme.mOutline
        border.width: root.theme.borderS
        visible: (wallpaperModel.count === 0 && !WallpaperLibrary.scanning) || WallpaperLibrary.scanning
        Layout.fillWidth: true
        Layout.preferredHeight: 130

        ColumnLayout {
          anchors.fill: parent
          visible: WallpaperLibrary.scanning
          NBusyIndicator {
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
          }
        }

        ColumnLayout {
          anchors.fill: parent
          visible: wallpaperModel.count === 0 && !WallpaperLibrary.scanning
          Item {
            Layout.fillHeight: true
          }
          AtmoIcon {
            icon: Icon.folderOpen
            pointSize: root.theme.fontSizeXXL
            color: root.theme.mOnSurface
            Layout.alignment: Qt.AlignHCenter
          }
          NText {
            text: (panelContent.filterText && panelContent.filterText.length > 0) ? I18n.tr("wallpaper.no-match") : (isBrowseMode ? I18n.tr("wallpaper.browse.empty-directory") : I18n.tr("wallpaper.no-wallpaper"))
            color: root.theme.mOnSurface
            font.weight: root.theme.fontWeightBold
            Layout.alignment: Qt.AlignHCenter
          }
          NText {
            text: (panelContent.filterText && panelContent.filterText.length > 0) ? I18n.tr("wallpaper.try-different-search") : (isBrowseMode ? I18n.tr("wallpaper.browse.go-up-hint") : I18n.tr("wallpaper.configure-directory"))
            color: root.theme.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            Layout.alignment: Qt.AlignHCenter
          }
          Item {
            Layout.fillHeight: true
          }
        }
      }
    }
  }

  // Component for Wallhaven wallpapers view
  component WallhavenView: Item {
    id: wallhavenViewRoot
    property var targetScreenName
    property alias gridView: wallhavenGridView
    property alias pageInput: pageInput

    property var wallpapers: []
    property bool loading: false
    property string errorMessage: ""
    property bool initialized: false
    property bool searchScheduled: false

    Connections {
      target: typeof WallhavenService !== "undefined" ? WallhavenService : null
      function onSearchCompleted(results, meta) {
        wallhavenViewRoot.wallpapers = results || [];
        wallhavenViewRoot.loading = false;
        wallhavenViewRoot.errorMessage = "";
        wallhavenViewRoot.searchScheduled = false;
      }
      function onSearchFailed(error) {
        wallhavenViewRoot.loading = false;
        wallhavenViewRoot.errorMessage = error || "";
        wallhavenViewRoot.searchScheduled = false;
      }
    }

    Component.onCompleted: {
      // Initialize service properties and perform initial search if Wallhaven is active
      if (typeof WallhavenService !== "undefined" && Settings.data.wallpaper.useWallhaven && !initialized) {
        // Set flags immediately to prevent race conditions
        if (WallhavenService.initialSearchScheduled) {
          // Another instance already scheduled the search, just initialize properties
          initialized = true;
          return;
        }

        // We're the first one - claim the search
        initialized = true;
        WallhavenService.initialSearchScheduled = true;
        WallhavenService.categories = Settings.data.wallpaper.wallhavenCategories;
        WallhavenService.purity = Settings.data.wallpaper.wallhavenPurity;
        WallhavenService.sorting = Settings.data.wallpaper.wallhavenSorting;
        WallhavenService.order = Settings.data.wallpaper.wallhavenOrder;

        // Initialize resolution settings
        var width = Settings.data.wallpaper.wallhavenResolutionWidth || "";
        var height = Settings.data.wallpaper.wallhavenResolutionHeight || "";
        var mode = Settings.data.wallpaper.wallhavenResolutionMode || "atleast";
        if (width && height) {
          var resolution = width + "x" + height;
          if (mode === "atleast") {
            WallhavenService.minResolution = resolution;
            WallhavenService.resolutions = "";
          } else {
            WallhavenService.minResolution = "";
            WallhavenService.resolutions = resolution;
          }
        } else {
          WallhavenService.minResolution = "";
          WallhavenService.resolutions = "";
        }

        // Now check if we can actually search (fetching check is in WallhavenService.search)
        // Use persisted currentPage to maintain state across window reopening
        loading = true;
        WallhavenService.search(Settings.data.wallpaper.wallhavenQuery || "", WallhavenService.currentPage);
      }
    }

    ColumnLayout {
      anchors.fill: parent
      spacing: root.theme.marginM

      Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        NGridView {
          id: wallhavenGridView

          anchors.fill: parent

          visible: !loading && errorMessage === "" && (wallpapers && wallpapers.length > 0)
          interactive: true
          keyNavigationEnabled: true
          keyNavigationWraps: false
          highlightFollowsCurrentItem: false
          currentIndex: -1

          model: wallpapers || []

          onModelChanged: {
            // Reset selection and scroll position when model changes
            currentIndex = -1;
            positionViewAtBeginning();
          }

          Component.onCompleted: {
            positionViewAtBeginning();
          }

          property int columns: (screen.width > 1920) ? 5 : 4
          property int itemSize: cellWidth

          cellWidth: Math.floor((availableWidth - leftMargin - rightMargin) / columns)
          cellHeight: Math.floor(itemSize * 0.7) + root.theme.marginXS + root.theme.fontSizeXS + root.theme.marginM

          leftMargin: root.theme.marginS
          rightMargin: root.theme.marginS
          topMargin: root.theme.marginS
          bottomMargin: root.theme.marginS

          onCurrentIndexChanged: {
            if (currentIndex >= 0) {
              positionViewAtIndex(currentIndex, GridView.Contain);
            }
          }

          onKeyPressed: event => {
            if (Keybinds.checkKey(event, 'enter', Settings)) {
              if (currentIndex >= 0 && currentIndex < wallpapers.length) {
                let wallpaper = wallpapers[currentIndex];
                wallhavenDownloadAndApply(wallpaper);
              }
              event.accepted = true;
            }
          }

          delegate: Item {
            id: wallhavenItemWrapper
            required property int index
            required property var modelData
            width: wallhavenGridView.cellWidth
            height: wallhavenGridView.cellHeight

            ColumnLayout {
              id: wallhavenItem
              anchors.fill: parent
              anchors.margins: root.theme.marginXS

              property string thumbnailUrl: (modelData && typeof WallhavenService !== "undefined") ? WallhavenService.getThumbnailUrl(modelData, "large") : ""
              property string wallpaperId: (modelData && modelData.id) ? modelData.id : ""

              spacing: root.theme.marginXS

              Item {
                id: imageContainer
                Layout.fillWidth: true
                Layout.fillHeight: true

                property real imageHeight: Math.round(wallhavenGridView.itemSize * 0.67)

                NImageRounded {
                  id: img
                  tooltipApi: root.pluginApi
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  height: imageContainer.imageHeight
                  imagePath: wallhavenItem.thumbnailUrl
                  active: root.isPanelOpen && Settings.data.wallpaper.useWallhaven
                  normalize: true
                  animationIntent: "still"
                  fallbackIcon: "image"
                  radius: root.theme.radiusM
                  borderColor: {
                    if (wallhavenGridView.currentIndex === index) {
                      return root.theme.mHover;
                    }
                    return root.theme.mSurface;
                  }
                  borderWidth: Math.max(1, root.theme.borderL * 1.5)
                  imageFillMode: Image.PreserveAspectCrop
                }

                // The renderer's failure indication stays above this backing.
                Rectangle {
                  z: -1
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  height: imageContainer.imageHeight
                  color: root.theme.mSurfaceVariant
                  radius: root.theme.radiusM
                  visible: img.status === Image.Loading || img.status === Image.Error || wallhavenItem.thumbnailUrl === ""

                  AtmoIcon {
                    visible: img.status !== Image.Error
                    icon: Icon.image
                    pointSize: root.theme.fontSizeL
                    color: root.theme.mOnSurfaceVariant
                    anchors.centerIn: parent
                  }
                }

                NBusyIndicator {
                  anchors.centerIn: img
                  visible: img.status === Image.Loading
                  running: visible
                  size: 18
                }

                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.top: parent.top
                  height: imageContainer.imageHeight
                  color: root.theme.mSurface
                  radius: root.theme.radiusM
                  visible: img.status === Image.Ready
                  opacity: (hoverHandler.hovered || wallhavenGridView.currentIndex === index) ? 0 : 0.3
                  Behavior on opacity {
                    NumberAnimation {
                      duration: root.theme.animationFast
                    }
                  }
                }

                HoverHandler {
                  id: hoverHandler
                }

                TapHandler {
                  onTapped: {
                    wallhavenGridView.forceActiveFocus();
                    wallhavenGridView.currentIndex = index;
                    wallhavenDownloadAndApply(modelData);
                  }
                }
              }

              NText {
                text: wallhavenItem.wallpaperId || I18n.tr("common.unknown")
                visible: !Settings.data.wallpaper.hideWallpaperFilenames
                color: (hoverHandler.hovered || wallhavenGridView.currentIndex === index) ? root.theme.mOnSurface : root.theme.mOnSurfaceVariant
                pointSize: root.theme.fontSizeXS
                Layout.fillWidth: true
                Layout.leftMargin: root.theme.marginS
                Layout.rightMargin: root.theme.marginS
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }
            }
          }
        }

        // Loading overlay - fills same space as GridView to prevent jumping
        Rectangle {
          anchors.fill: parent
          color: root.theme.mSurface
          radius: root.theme.radiusM
          border.color: root.theme.mOutline
          border.width: root.theme.borderS
          visible: loading || (typeof WallhavenService !== "undefined" && WallhavenService.fetching)
          z: 10

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            NBusyIndicator {
              size: root.theme.baseWidgetSize * 1.5
              color: root.theme.mPrimary
              Layout.alignment: Qt.AlignHCenter
            }

            NText {
              text: I18n.tr("wallpaper.wallhaven.loading")
              color: root.theme.mOnSurfaceVariant
              pointSize: root.theme.fontSizeM
              Layout.alignment: Qt.AlignHCenter
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }

        // Error overlay
        Rectangle {
          anchors.fill: parent
          color: root.theme.mSurface
          radius: root.theme.radiusM
          border.color: root.theme.mOutline
          border.width: root.theme.borderS
          visible: errorMessage !== "" && !loading
          z: 10

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: "alert-circle"
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mError
              Layout.alignment: Qt.AlignHCenter
            }

            NText {
              text: errorMessage
              color: root.theme.mOnSurface
              wrapMode: Text.WordWrap
              Layout.alignment: Qt.AlignHCenter
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }

        // Empty state overlay
        Rectangle {
          anchors.fill: parent
          color: root.theme.mSurface
          radius: root.theme.radiusM
          border.color: root.theme.mOutline
          border.width: root.theme.borderS
          visible: (!wallpapers || wallpapers.length === 0) && !loading && errorMessage === ""
          z: 10

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.theme.marginL
            spacing: root.theme.marginM

            Item {
              Layout.fillHeight: true
            }

            AtmoIcon {
              icon: Icon.image
              pointSize: root.theme.fontSizeXXL
              color: root.theme.mOnSurfaceVariant
              Layout.alignment: Qt.AlignHCenter
            }

            NText {
              text: I18n.tr("wallpaper.wallhaven.no-results")
              color: root.theme.mOnSurface
              wrapMode: Text.WordWrap
              Layout.alignment: Qt.AlignHCenter
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
            }

            Item {
              Layout.fillHeight: true
            }
          }
        }
      }

      // Pagination
      RowLayout {
        Layout.fillWidth: true
        visible: errorMessage === "" && typeof WallhavenService !== "undefined"
        spacing: root.theme.marginS

        Item {
          Layout.fillWidth: true
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.chevronLeft
          enabled: !loading && WallhavenService.currentPage > 1 && !WallhavenService.fetching
          onClicked: WallhavenService.previousPage()
        }

        RowLayout {
          spacing: root.theme.marginXS

          NText {
            text: I18n.tr("wallpaper.wallhaven.page-prefix")
            color: root.theme.mOnSurface
          }

          NTextInput {
            id: pageInput
            tooltipApi: root.pluginApi
            text: "" + WallhavenService.currentPage
            Layout.preferredWidth: 50 * root.theme.uiScaleRatio
            Layout.maximumWidth: 50 * root.theme.uiScaleRatio
            Layout.fillWidth: false
            minimumInputWidth: 50 * root.theme.uiScaleRatio
            horizontalAlignment: Text.AlignHCenter
            inputMethodHints: Qt.ImhDigitsOnly
            enabled: !loading && !WallhavenService.fetching
            showClearButton: false

            Connections {
              target: WallhavenService
              function onCurrentPageChanged() {
                pageInput.text = "" + WallhavenService.currentPage;
              }
            }

            function submitPage() {
              var page = parseInt(text);
              if (!isNaN(page) && page >= 1 && page <= WallhavenService.lastPage) {
                if (page !== WallhavenService.currentPage) {
                  WallhavenService.search(Settings.data.wallpaper.wallhavenQuery || "", page);
                }
              } else {
                // Reset to current page if invalid
                text = "" + WallhavenService.currentPage;
              }
              // Force focus loss to ensure UI updates cleanly
              pageInput.inputItem.focus = false;
            }

            onEditingFinished: submitPage()
          }

          NText {
            text: I18n.tr("wallpaper.wallhaven.page-suffix").replace("{total}", WallhavenService.lastPage)
            color: root.theme.mOnSurface
          }
        }

        AtmoIconButton {
          tooltipApi: root.pluginApi
          icon: Icon.chevronRight
          enabled: WallhavenService.currentPage < WallhavenService.lastPage && !WallhavenService.fetching
          onClicked: WallhavenService.nextPage()
        }

        Item {
          Layout.fillWidth: true
        }
      }
    }

    // -------------------------------
    function wallhavenDownloadAndApply(wallpaper, targetScreen) {
      if (typeof WallhavenService !== "undefined") {
        var screenName = targetScreen === undefined ? targetScreenName : targetScreen;
        // Reserve captured targets/appearance before asynchronous download. New
        // local, remote or solid intent retires this same owner-held ticket.
        return WallhavenService.selectWallpaper(wallpaper, screenName, WallpaperService.wallpaperSelectionAppearance);
      }
      return null;
    }
  }
}

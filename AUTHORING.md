# Authoring Atmosphera plugins

## Palette and types

Use `AtmoColor.<member>` for Atmosphera's palette and helpers, with
`import qs.Commons`. Never use bare `Color` for the palette: on Qt 6.12+
it resolves to QtQuick's utility singleton. `AtmoColor` requires Atmosphera
0.8.0 or newer.

Use only members declared on the singleton in the shell checkout's
`Commons/AtmoColor.qml`. As of Atmosphera 0.8.0, its root members are:

| # | Kind | Members |
|---|---|---|
| 1 | Accent colours | `mPrimary`, `mOnPrimary`, `mSecondary`, `mOnSecondary`, `mTertiary`, `mOnTertiary` |
| 2 | Error colours | `mError`, `mOnError` |
| 3 | Surface colours | `mSurface`, `mOnSurface`, `mSurfaceVariant`, `mOnSurfaceVariant` |
| 4 | Outline, shadow and hover colours | `mOutline`, `mShadow`, `mHover`, `mOnHover` |
| 5 | Model and transition state | `colorKeyModel`, `reloadColors`, `skipTransition`, `isTransitioning` |
| 6 | Colour-key helpers | `resolveColorKey(key)`, `resolveOnColorKey(key)`, `resolveColorKeyOptional(key)` |
| 7 | Opacity helpers | `adaptiveOpacity(baseOpacity)`, `smartAlpha(baseColor, minAlpha = 0.4)` |
| 8 | Shell reload/transition functions | `scheduleExternalColorReload()`, `startTransition()` |

The presence of a Material Design name elsewhere does not make it a palette
member. Check the actual declaration before using it; nested implementation
objects are not the singleton's public members.

Atmosphera-specific widget and type names follow the `Atmo*` convention.
Current examples include `AtmoIcon`, `AtmoIconButton`, `AtmoIconButtonHot`,
`AtmoIconPicker`, `AtmoIconColorizeEffect`, `AtmoFilePicker`,
`AtmoWidgetAppearance`, `AtmoWallpaperBackground`, `AtmoAppIcon` and
`AtmoSingletonCheck`. Use the names provided by the target shell version.

## Versions and compatibility

Every behaviour change requires a version bump in **both** `manifest.json`
and the plugin's `registry.json` entry. The shell offers an update only when
the index version is higher than the installed version; CI requires the
manifest and index versions to match.

Set `minAtmospheraVersion` to the lowest shell version whose APIs you use,
in both the manifest and index. Plugins using `AtmoColor` must require at
least `"0.8.0"`. The shell uses the index for update discovery and checks the
selected payload for incoming install, update, or local development reload.
It does not recheck compatibility on startup or rollback. CI checks the
manifest/index agreement and audits declared Atmosphera minimums against
released shell tags. Use plain `x.y.z` version strings, without a `v` prefix
or prerelease suffix. The `minNoctaliaVersion` major cannot exceed 4.

## Settings and trust

In runtime components, persist `pluginApi.pluginSettings` changes with the
runtime `pluginApi.saveSettings()`. A generic `settings` page instead receives
an editor scoped to the plugin or a placed instance. Read and write declared
preferences with `pluginApi.field(key)` handles and let the shell own Apply,
dismissal and save receipts. Do not mutate the editor's presentation copies.
The dedicated `desktopWidgetSettings` route uses its own live fields, not the
generic page's buffered Apply contract. See the shell's
[plugin API guide](https://github.com/atmosphera-dev/atmosphera/blob/55d80a42309b89a704535f146c7eccf394f03b2b/docs/plugins/index.md#plugin-api).

Enabling plugin code runs it as the shell user. Only use trusted sources;
settings handles scope access through the editor, not through a sandbox.

## Host layout (Atmosphera 0.14.0+)

Bind to `pluginApi.layoutFor(root)` from the entry's root Item. It returns
the nearest bar widget or plugin panel host's live, read-only layout. Keep
the binding in the view, not in Main or instance settings: two views sharing
one `pluginApi` can have different layouts.

```qml
import QtQuick
import Quickshell
import qs.Modules.Bar.Extras

Item {
  id: root
  required property var pluginApi
  property ShellScreen screen
  readonly property var layout: pluginApi.layoutFor(root)

  implicitWidth: pill.implicitWidth
  implicitHeight: pill.implicitHeight

  BarPill {
    id: pill
    screen: root.screen
    barLayout: root.layout
    oppositeDirection: root.layout?.pillOppositeDirection ?? false
    icon: "settings"
  }
}
```

Bar hosts expose edge, orientation, density, sizes and tooltip/pill
direction. Panel hosts expose `workArea`, `barPosition`, `capsuleHeight`
and `tooltipDirection` for the panel's output, not the bar that opened it.
Pass the layout to child components that need it; do not feed panel layout
to `BarPill`. Outside a bar or panel host the lookup returns `null`, so use
an appropriate fallback. A real layout can report `barPosition: "none"`
and zero sizes when there is no bar; those are not null fallbacks.

## Host-owned context menus and Settings (Atmosphera 0.14.0+)

Pass an `Item` in the live bar, Control Center, panel, or desktop view. The
host resolves the view, renders and closes its menu, then calls your callback
with the selected ID. Dismissed menus and retired views do not dispatch.

```qml
onRightClicked: pluginApi.showContextMenu(root, () => [
  { id: "refresh", label: pluginApi.tr("refresh"), icon: "refresh" }
], action => {
  if (action === "refresh")
    root.refresh()
})

// Settings-only context menu: pluginApi.showContextMenu(root, [])
// Explicit Settings gear or shortcut: pluginApi.openSettings(root)
```

Use stable row IDs and capture the clicked target for row-specific actions.
The host appends Settings where available; do not add your own Settings row.
Use `{ kind: "content" }` for a targeted menu without standard entries.
`options.anchor` accepts an item in the same view or a point/rect in the
requesting item's coordinates, not a screen or window.

Explicit `openSettings(item)` requests plugin-wide Settings. A desktop
widget's composed context menu keeps its wrapper's placed Settings entry.
Let the host handle dirty-dialog refusal; do not close the source panel
yourself. If a panel gear should close the panel, use
`pluginApi.openSettings(root, { closeSource: true })`. The host closes the
panel only after the editor is presented. Main, settings pages and detached
windows cannot use a hosted view's menu API by guessing a screen.

## Host-owned feedback (Atmosphera 0.14.0+)

Request feedback from an item in the live view. The host decides where to
render it and retires it with the view. Do not substitute a global toast
or tooltip if a host declines or does not offer feedback.

```qml
AtmoIconButton {
  icon: "copy"
  tooltipApi: root.pluginApi
  tooltipText: root.pluginApi.tr("copy")
  onClicked: {
    root.copySelection()
    root.pluginApi?.showToast?.(root, {
      kind: "notice", title: root.pluginApi.tr("copied")
    })
  }
}
```

For custom hover handling, call `showTooltip(item, text, { anchor: target })`
and pair it with `hideTooltip(item, target)`. Use the same requester and
anchor for updates. Omit the anchor when the requesting item is the target.
Background jobs owned by Main use `showToast(request)` without an item;
they must not use this form to bypass a missing visual host.

## Shell panel and launcher requests (Atmosphera 0.14.0+)

Send a request with the visible item that initiated it. The host chooses the
output, panel placement, and launcher mode. Do not get a shell panel object
or fall back to shell singletons if the host refuses the request.

```qml
pluginApi?.requestShellPanel?.(root, "battery", { action: "toggle" })
pluginApi?.requestLauncher?.(root, { action: "toggle", query: ">run ", matchPrefix: ">run" })
```

Main IPC can omit the item from `requestLauncher`; the host resolves the
current eligible output. Use `action: "open"` with a query to seed the launcher
without toggling it off. If a capture needs shell UI dismissed, use
`prepareCapture(item, callback)` (or `prepareCapture(callback)` in Main) and
start only after `callback(true)`. For destinations, anchors, and close
callbacks see the shell's [plugin API guide](https://github.com/atmosphera-dev/atmosphera/blob/39db23bc43166548bff7003a6b2bc91c678882f8/docs/plugins/index.md#shell-panels-launcher-and-capture-since-014).

## Declaring actions

An optional manifest `actions` list exposes user-facing Main IPC operations to
the shell's action picker. Only loaded plugins contribute; commands remain
`atmosphera ipc plugin:<id> <function>`. The compatibility gate checks declared
actions against Main's actual handlers. See the shell's
[`docs/plugins/index.md`](https://github.com/atmosphera-dev/atmosphera/blob/6c003861dbc6d9714f52f8a255964b488a6bb310/docs/plugins/index.md#declaring-actions)
for the action and typed-argument contract. Importing `qs.Services.Actions`
requires Atmosphera 0.10.0.

## Checks and test environment

Run these checks against your plugin using the target Atmosphera checkout's
identifier tool:

```sh
python3 <atmosphera-checkout>/Scripts/dev/qml-identifiers.py shadowing \
  --root <atmosphera-checkout> <plugin-dir>
python3 <atmosphera-checkout>/Scripts/dev/qml-identifiers.py rename \
  --from Color --to AtmoColor --check <plugin-dir>
```

The shadowing check reports Atmosphera names hidden by imported Qt or
Quickshell modules; expect no `AtmoColor`/`Color` findings. The rename check
must report **0 pending** code references.

Test plugins and run these checks only in an isolated test environment, never
on a live desktop shell. Load each declared entry point on the target shell
version and inspect its logs and rendered surfaces before publishing.

For Niri Windows Map changes, run the
[geometry driver](niri-windows-map/README.md#geometry-regression) in the test VM.
It does not exercise compositor IPC. In a real Niri session, also verify tile
reordering, moves between workspaces and outputs, and that rejected drops leave
windows in place. These are manual checks, separate from the CI workflow.

### Commit-time compatibility gate

The tracked pre-commit hook checks the staged Git index with the Atmosphera
shell's checker, at the shell commit pinned in `.github/atmosphera-ref`. It
checks each changed plugin's QML compatibility and version bump, and audits every
plugin, including the registry contract. CI runs the same runner alongside
the release-tag checks, not a separate registry validator.

See [LINTING.md](LINTING.md) for hook setup, the pinned shell, full-audit
commands and the CI workflow. A code or asset change must increase the
plugin's version in both the manifest and catalog; retaining the old version
prevents existing installations receiving corrected code.

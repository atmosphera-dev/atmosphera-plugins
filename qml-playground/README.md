# QML Playground

After installing the plugin, add **QML Playground** under **Settings > Bar**.
Click its terminal icon to open or close the editor. You can also use the
**QML Playground** action in **Settings > Hot Corners**, or run
`atmosphera ipc plugin:qml-playground toggle`.

## Open a file from another program

```sh
atmosphera ipc plugin:qml-playground openFile "/home/me/widgets/Gauge.qml"
```

Pass one absolute path ending in `.qml`: not a URL, and without `.`, `..` or
empty parts. Characters such as spaces, `#` and `%` are taken literally, so
quote the path for the shell. The editor opens if needed, comes forward and
shows the file. Unlike `toggle`, a repeated call never closes the editor.

The reply is one of:

| Reply | Meaning |
|---|---|
| `accepted` | The request is queued. The file may still fail to open. |
| `invalid` | The path is not in the form above. Nothing changed. |
| `unavailable` | This shell is unsupported, or the Playground could not start. |

A missing or unreadable file, or one that belongs to an installed plugin, is
reported in a notification after `accepted`. Files open in the order requested.
Closing the editor drops requests that are still waiting. One that has already
started may still add its file to the workspace, but the editor does not reopen
or select that file, and no notification follows. **Reset workspace** also drops
waiting requests, and one that has already started does not add its file to the
workspace afterwards.

Opening a file again by the same absolute path selects it and keeps its draft
and versions. Files are identified by that exact path text: another path to the
same file, such as through a symbolic link, has its own draft and versions. The
file on disk changes only when you use **Apply to disk**.

The command may print shell or locale messages first, so read the last line.
An older Playground has no `openFile`; the command then fails with
`Function not found.`

## Workspace and previews

Use **Add a plugin** to find an installed plugin by name. Adding one does not
install, enable or fork it. Remove a pill or choose **Reset workspace** to clear
the workspace without changing the installed or edited versions. The saved panel
action opens Library in the same Playground editor, even if it is already open.

Live previews can read shell state and use regular QML imports and controls.
Playground checks the selected surface and its reachable local sources before
loading it. It declines surfaces that can change shell state or start a process
without user input, open their own windows, or load dynamic sources that
Playground cannot resolve and inspect (such as an opaque Loader URL).
You can still open those surfaces in the editor. This is a compatibility check
for trusted plugins, not a sandbox. A preview does not run the plugin's `Main`.

Previews do not deliver input to the surface. A dormant `Process` is allowed.
Writes and process starts confined to known input handlers and helpers called
only from those handlers do not prevent a preview.
For local signals, the checker follows the emitting object and linked handlers;
an input-shaped name does not make a signal an input event. Bindings, lifecycle
hooks, timers and non-input handlers can run on their own, including through
helpers and programmatic activation of input handlers.
The checker follows resolvable source references, not arbitrary JavaScript at
runtime; when it cannot tie an effect solely to input, it keeps the refusal.
Lifecycle hooks in consulted QML are treated as automatic, even when the code
that loads the QML runs only on input.

The preview checker recognizes shell singletons and their known write methods
using `service_effects.json`, generated from the Atmosphera commit in
`.github/atmosphera-ref`. When updating the pin, regenerate
the table in the project test VM with
`python3 qml-playground/generate_service_effects.py /path/to/atmosphera > qml-playground/service_effects.json`.
The shell repository needs full history and release tags. The generator reads
Git objects, not checked-out files. It includes Commons and Services singletons
from the pin and all release tags in its history starting at the plugin's
`minAtmospheraVersion`. Named service and returned-object writes are retained
across that range, even if a newer shell renames a method. The generator follows
resolvable QML calls and parameter writes in local JavaScript helpers when
the caller passes owned state. Opaque native writes use type-qualified entries.
Function receipts indexed by source location describe only the pinned tree.
This is not a general JavaScript side-effect analysis.

Regenerate the type hints in the project test VM when the Qt, Quickshell or
shell pin moves. Use clones holding the exact refs in `.github/qt-ref`,
`.github/quickshell-ref` and `.github/atmosphera-ref`:

```sh
python3 qml-playground/generate_type_hints.py --qtdeclarative /path/to/qtdeclarative \
  --quickshell /path/to/quickshell --shell /path/to/atmosphera
```

Use the same command with `--check` to verify the generated files.
Type hints for Qt's basic types quote the Qt documentation, (C) The Qt Company
Ltd., GFDL 1.3 (see GFDL-1.3.txt).

Use **Undo** and **Redo** in the editor toolbar. Each open file keeps its own
edit history when you switch tabs.

Built-in QML, JavaScript and JSON source colours follow the shell theme. Use the
toolbar's colour scheme menu to switch between **Rich** (default),
**Balanced** and **Simple**. The Playground remembers your choice. Other
files and the conflict editor display plain text.

Hover over an object in QML source to outline its visible instances in the
preview. When you use the keyboard, the text cursor chooses the object instead.

The Playground remembers which plugins are in the workspace and where you
dragged their previews, even after restarting the shell. Remove a plugin or
use **Reset workspace** to forget its placement.

Open **Library** to inspect edited versions, name them, or go back to one.
Use **Show more installed plugins**, then **Start version history**, to start
a history without editing.
**Clear completely** switches back to the installed version and discards the
edited versions and draft after confirmation.

Requires Git, Python 3 and an Atmosphera shell with plugin data directories,
ordered update retention and owner-aware working-copy completion. Older
shells show a compatibility message instead of starting the engine. Built-in
shell plugins, direct installs and the playground itself are excluded.

Shipped updates merge into the fork. The playground releases a retained update only
after Git records its capture. Owner reloads resume from that Git receipt
without rewriting shipped tags or duplicating an activation. A conflict leaves
the previous version running. Library identifies the waiting update and opens
the conflict editor.
Disabling the playground switches back to installed versions without dropping
the forks. Removing it also
deletes the data. The shell cancels either action if an active working copy
cannot be retired (for example, if you choose Keep Editing).

## Backend API

Call `pluginApi.mainInstance.backend` from a playground component. Use the
`pluginId` (full install key) returned by `forkablePlugins()`. Check `supported`
and `ready` before operating. `busyPlugins[pluginId]` indicates serialization.

- `forkablePlugins()` returns `[{pluginId, name, version, source}]`.
- `isForked(pluginId)` returns a boolean. `conflict(pluginId)` returns `null`
  or `{files, upstreamVersion}`. An empty conflict file list means all files
  are staged but the merge still needs to be completed.
- `fork`, `saveFile`, `revertTo`, and `completeMerge` return the served path.
- `files` lists relative paths and `readFile` reads UTF-8 text from the editor
  view: the selected revision (or installed version) with unapplied draft
  changes overlaid. `readMergeFile(pluginId, rel)` reads the unresolved file
  in the editable merge checkout, not the editor draft. `saveFile` and
  `resolveFile` take `(pluginId, rel, text)` with UTF-8 text; `resolveFile`
  updates the same merge checkout and returns the remaining conflict paths.
- `history` returns newest-first `{commit, short, date, subject, upstream}`
  records. `upstream` contains the shipped versions tagging that commit.
  Each row also has a `kind` (`original`, `edit`, `merge`, or `restore`), an
  optional custom `name`, a display `label`, and a `current` flag based on
  the selected revision. `setVersionName(pluginId, commit, name)` takes a
  full commit ID from that plugin's history. An empty name restores the
  automatic label. Naming does not change the selected version or history.
  `revertTo(pluginId, commit)` adds a restoration commit, not a history rewrite.
- `unfork` clears and discards the fork. `abortMerge` leaves the current
  revision serving. A newer queued update may subsequently require a merge.
- `retryUpdate(pluginId)` retries a paused capture or publication and returns
  the selected path. `updatePaused(pluginId)` indicates when an update needs
  retry. If `cleanupPending(pluginId)` is true, retry `unfork` to finish Git
  cleanup; the installed version is already selected.

Operations that touch Git or disk return a Promise of `{ok, value}` or
`{ok: false, error}`. Failed publication leaves the previous revision serving
and does not lose the committed edit. After a change, `historyChanged(pluginId)`
signals that consumers can refresh. See [the guest harness](tests/README.md).

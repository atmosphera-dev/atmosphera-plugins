# QML Playground guest integration

Use `atmosphera-plugin-overlay` on `ark.home` (`qemu:///session`) only,
after the current run releases the guest and the shell owner-teardown follow-up
is available. Verify the guest using the plan's pinned `guest-ssh` route.
Deliver the dirty plugin worktree and the exact matching shell source under
`/home/tester/Projects/plugin-overlay`. Check free disk first; the runner
temporarily copies the shell to install its QML probe without editing it.

From the verified guest as `tester`:

```sh
cd /home/tester/Projects/plugin-overlay
export TMPDIR="$PWD/tmp"
python3 plugins-core/qml-playground/tests/integration.py \
  --shell src-core --output runs/playground-first
```

The harness uses three fresh Quickshell processes with one disposable profile
and local catalog. It checks plan 6.3 cases 1-10 plus Keep Editing and busy
target cancellation (11-12). It compares the live fixture's sibling values,
revision paths, installed versions, Git refs/parents, and the final disk state.
The conflict case observes the real ToastService notification signal through
the repository-level `tests/qml-playground/probe.qml`, outside the plugin payload. Keep
Editing uses a real Settings popup; a held retirement supplies the busy case.
Logs are `prepare.log`, `exercise.log`, and `remove.log` in the output directory;
successful execution ends with `PASS: playground cases 1-12 ...`.

Cases 13-17 use fresh profiles and check capture, publication, cleanup and
replay receipts. The capture retry holds a real Git ref lock and checks that
the store retains the payload until Git records it. The replay case unloads
and reloads the real owner with stale UI state, delays reacquisition in the
fixture, and admits a rollback and re-update. It checks that the serving fork,
immutable tags, Git activation lineage and store acknowledgements agree.

Run the Qt Quick unit tests from the catalog root in the guest:

```sh
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
/usr/lib/qt6/bin/qmltestrunner -input qml-playground/tests
/usr/lib/qt6/bin/qmltestrunner -input tests/qml-playground/tst_example_calendar.qml
```

The calendar test imports the example clock's `Calendar.js`. It lives outside
both plugin payloads so the test does not create an installed cross-plugin import.

Also run both identifier checks from `AUTHORING.md`, the compatibility gate
from `LINTING.md`, QML lint and a cold load on the target shell. Inspect the
minimal panel and its conflict state in the guest; the harness loads the panel
entry but is not a visual review.

## openFile IPC case

`tests/open_file_ipc.py` runs in the Vostop Studio guest, not the
plugin-overlay one. It needs `/home/tester/work/studio` with this catalog in
`plugins`, the shell from `.github/atmosphera-ref` in `shell`, and a running
Niri session. Pass the product UUID of the guest you verified:

```sh
cd /home/tester/work/studio
export TMPDIR="$PWD/tmp"
timeout 300 python3 plugins/qml-playground/tests/open_file_ipc.py \
  --shell shell --output runs/open-file --guest-uuid "$GUEST_UUID"
```

It copies the shell, adds `open-file-probe.inc`, and starts it on a private
session bus with a disposable profile. Requests go through the shell's own
`Scripts/bash/atmosphera ipc`. The probe reads the opened documents, so an
`accepted` reply alone does not pass. The case covers malformed paths, cold,
visible and closed editors, a kept dirty draft, failed files between good ones,
and requests around a close, including an open that settles after the editor is
closed and reopened. It also holds the engine while **Reset workspace** runs, for
IPC requests, a file chosen in the picker and a failing open. If `timeout`
ends the run, the runner still stops its processes and removes the profile.
Success ends with `PASS: openFile IPC`; logs are `shell.log` and `ipc.log`
in the output folder.

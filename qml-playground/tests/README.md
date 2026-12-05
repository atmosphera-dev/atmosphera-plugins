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

Also run both identifier checks from `AUTHORING.md`, the compatibility gate
from `LINTING.md`, QML lint and a cold load on the target shell. Inspect the
minimal panel and its conflict state in the guest; the harness loads the panel
entry but is not a visual review.

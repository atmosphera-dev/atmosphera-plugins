# Changelog

Install **Changelog** from Settings -> Plugins. Open **Changelog panel**
through the plugin's panel action. In QML Playground, search for `changelog`
and edit `Panel.qml` or `ChangelogContent.qml`. The panel is editable but
does not render a live preview: closing it marks the release notes seen in
Atmosphera. Apply your edit, then open the installed panel to see it.

Shell services used where no plugin API exists:

| Service | Use |
|---|---|
| `qs.Services.Version` | Read the current and previous versions, release notes, and Markdown base path. Prepare the manual view with `loadChangelog()` and mark it seen with `dismissChangelog()` on native close, as the built-in does. |

Adapted from Atmosphera
[`6ce58cd`](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c):
`Modules/Panels/Changelog/{ChangelogPanel,ChangelogContent}.qml` and
`Helpers/PortalPaths.js`. Copyright Atmosphera and Noctalia contributors;
[GPL-3.0-only](../LICENSE).

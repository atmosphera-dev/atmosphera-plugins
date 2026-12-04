.pragma library

const roles = ["barWidget", "panel", "desktopWidget", "controlCenterWidget", "main", "launcherProvider", "lockScreen", "settings"];

function paths(applied, draft) {
  const files = new Set(applied);
  for (const [path, text] of Object.entries(draft?.changes || {})) {
    if (text === null)
      files.delete(path);
    else
      files.add(path);
  }
  return Array.from(files).sort();
}

function project(files, entries, shipped, forked) {
  const rows = files.map(path => ({path, roles: roles.filter(role => entries[role] === path),
    canDelete: forked && !shipped.has(path)}));
  const order = row => row.roles.length ? roles.indexOf(row.roles[0]) : roles.length;
  return rows.sort((left, right) => order(left) - order(right));
}

function chooseOwner(plugins, document) {
  return plugins.find(plugin => plugin.pluginId === document?.key) ?? plugins[plugins.length - 1] ?? null;
}

function owns(plugins, request) {
  return !!request && plugins.includes(request.owner);
}

function accepts(plugins, active, request) {
  return active === request && owns(plugins, request);
}

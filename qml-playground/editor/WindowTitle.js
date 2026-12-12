.pragma library

function versionLabel(manifest) {
  return manifest?.version ? "v" + manifest.version : "";
}

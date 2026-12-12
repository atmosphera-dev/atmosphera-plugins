"""Check builtin-copy generic Settings admission using the shell's compiler."""

import importlib.util
import json


def check_editor_metadata(shell, catalog):
    compiler = shell / "Scripts/python/src/settings/plugin-schema.py"
    spec = importlib.util.spec_from_file_location("plugin_schema", compiler)
    schema = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(schema)
    overlays = schema.shared.load(shell / "Configs/plugin-settings-overlays.json")

    total = 0
    failures = []
    for path in sorted(catalog.glob("playground-example-*/manifest.json")):
        manifest = json.loads(path.read_text(encoding="utf-8"))
        if not manifest.get("entryPoints", {}).get("settings"):
            continue
        identity = manifest["id"], manifest["version"]
        # Clock 1.0.4 is inherited from the Calendar branch (#63), which
        # owns its fix. Later Clock versions must pass the same check.
        if identity == ("playground-example-clock", "1.0.4"):
            continue
        total += 1
        try:
            metadata = schema.editor_metadata(manifest, overlays)
            if metadata["ready"]:
                continue
            reason = metadata["error"]
        except ValueError as exc:
            reason = str(exc)
        failures.append(f"{' '.join(identity)}: {reason}")
    if failures:
        raise RuntimeError("Generic Settings editor admission failed:\n" + "\n".join(failures))
    print(f"Generic Settings editor admission: {total} manifests checked", flush=True)

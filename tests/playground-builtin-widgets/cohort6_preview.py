"""Check that cohort 6's rendered preview islands reflect the expected outcomes."""

# Test policy, never inferred from the returned receipt. A None entry is a
# read-only or input-only surface. Blocked surfaces identify the first
# refused source: resident processes, panel timers, or automatic shell writes.
EXPECTED = {
    "control-center": {"barWidget": None, "panel": ("process", "ProfileCard.qml")},
    "custom-button": {"barWidget": ("process", "BarWidget.qml"),
                      "controlCenterWidget": ("process", "ControlCenterWidget.qml")},
    "desktop-app-shortcut": {"desktopWidget": None},
    "launcher": {"barWidget": None},
    "session-menu": {"barWidget": None, "panel": ("shell-write", "Panel.qml")},
    "settings": {"barWidget": None},
    "wallpaper-selector": {"barWidget": None, "controlCenterWidget": None,
                          "panel": ("shell-write", "WallhavenSettingsPopup.qml")},
}


def settled_preview(key, roles, admission, workspace, after=0):
    slug = key.partition(":")[2].removeprefix("playground-example-")
    verdicts = EXPECTED.get(slug)
    if verdicts is None or roles != set(verdicts):
        raise AssertionError(f"missing or stale expected preview roles for {key}: {roles}")
    if not admission or admission["generation"] <= after or set(admission["roles"]) != roles:
        return None

    rows = [row for row in (workspace or {}).get("islands", []) if row["key"] == key]
    expected = {(role, edge) for role in roles for edge in
                (("top", "right", "bottom", "left") if role == "barWidget" else ("",))}
    if len(rows) != len(expected) or {(r["role"], r["edge"]) for r in rows} != expected:
        return None
    for row in rows:
        result = admission["roles"][row["role"]]
        refusal = verdicts[row["role"]]
        admitted = refusal is None
        status = "loaded" if admitted else "static-refusal"
        if (result["admitted"] is not admitted or (result.get("reason"), result.get("file")) != (refusal or ("", ""))
                or row.get("loaded") is not admitted or row["attempt"]["generation"] != admission["generation"]
                or row["attempt"]["status"] != status):
            return None
    return {"admission": admission, "islands": rows}

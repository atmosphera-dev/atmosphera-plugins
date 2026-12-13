import unittest

from cohort6_preview import settled_preview


def fixture(slug, role, reason="", file="", *, generation=3):
    key = f"test:playground-example-{slug}"
    verdict = {"admitted": not reason, "reason": reason, "file": file}
    admission = {"generation": generation, "roles": {role: verdict}}
    rows = [{"key": key, "role": role, "edge": edge, "loaded": not reason,
             "attempt": {"generation": generation, "status": "static-refusal" if reason else "loaded"}}
            for edge in (("top", "right", "bottom", "left") if role == "barWidget" else ("",))]
    return key, {role}, admission, {"islands": rows}


class CohortPreviewContract(unittest.TestCase):
    def test_accepts_actual_launcher_load_at_every_edge(self):
        args = fixture("launcher", "barWidget")
        self.assertIsNotNone(settled_preview(*args))
        self.assertIsNone(settled_preview(*args, after=3))

    def test_waits_for_all_four_attempts_at_the_admission_generation(self):
        args = fixture("custom-button", "barWidget", "process", "BarWidget.qml")
        _, roles, admission, workspace = args
        _, extra_roles, extra_admission, extra_workspace = fixture(
            "custom-button", "controlCenterWidget", "process", "ControlCenterWidget.qml")
        roles.update(extra_roles)
        admission["roles"].update(extra_admission["roles"])
        workspace["islands"].extend(extra_workspace["islands"])
        last_edge = workspace["islands"][3]
        last_edge["attempt"] = {"status": "waiting", "serving": None, "errors": []}
        self.assertIsNone(settled_preview(*args))
        last_edge["attempt"] = {"status": "static-refusal", "generation": admission["generation"] - 1}
        self.assertIsNone(settled_preview(*args))
        last_edge["attempt"]["generation"] = admission["generation"]
        self.assertEqual(settled_preview(*args), {"admission": admission, "islands": workspace["islands"]})

    def test_rejects_self_consistent_but_unexpected_launcher_refusal(self):
        self.assertIsNone(settled_preview(*fixture("launcher", "barWidget", "unknown", "BarWidget.qml")))

    def test_rejects_duplicate_or_unloaded_launcher_island(self):
        key, roles, admission, workspace = fixture("launcher", "barWidget")
        workspace["islands"].append(workspace["islands"][0])
        self.assertIsNone(settled_preview(key, roles, admission, workspace))
        workspace["islands"].pop()
        workspace["islands"][0]["loaded"] = False
        self.assertIsNone(settled_preview(key, roles, admission, workspace))

    def test_rejects_missing_roles_and_the_wrong_refusal_for_a_refused_role(self):
        args = fixture("control-center", "barWidget")
        with self.assertRaisesRegex(AssertionError, "missing or stale"):
            settled_preview(*args)
        key, roles, admission, workspace = args
        _, panel_roles, panel_admission, panel_workspace = fixture("control-center", "panel", "process", "ProfileCard.qml")
        roles.update(panel_roles)
        admission["roles"].update(panel_admission["roles"])
        workspace["islands"].extend(panel_workspace["islands"])
        self.assertIsNotNone(settled_preview(key, roles, admission, workspace))
        admission["roles"]["panel"]["reason"] = "unknown"
        self.assertIsNone(settled_preview(key, roles, admission, workspace))

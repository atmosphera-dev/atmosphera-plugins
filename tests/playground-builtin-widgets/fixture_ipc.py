"""Read JSON receipts returned by the cohort's IPC probes."""

import json


def read(call, target, name, *args):
    return json.loads(call(target, name, *args) or "null")

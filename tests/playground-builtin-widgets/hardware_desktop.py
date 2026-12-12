"""Acceptance predicates for the mounted System Monitor desktop pairs."""
import re


DESKTOP_STATS = (("CPU", 220), ("Memory", 480))


def desktop_statistics_ready(rows, plugin_id):
    expected = {(identifier, stat) for identifier in ("SystemStat", plugin_id) for stat, _ in DESKTOP_STATS}
    if len(rows) != len(expected) or {(row["id"], row["stat"]) for row in rows} != expected:
        return False
    return all(row["width"] > 0 and row["height"] > 0 and row["historySamples"] > 0
               and any(re.fullmatch(r"(?:100|\d{1,2})%", label) for label in row["labels"]) for row in rows)

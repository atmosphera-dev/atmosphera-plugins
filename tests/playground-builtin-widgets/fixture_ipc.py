"""Read JSON receipts returned by the cohort's IPC probes."""

import json


def read(call, target, name, *args):
    return json.loads(call(target, name, *args) or "null")


def click_current(call, target, role, name, send, until, require, effect, what, **kwargs):
    """Use the probe's current center and refuse to press if the target moved."""
    point = read(call, target, "clickPoint", role, name)
    require(point, f"{role}: no visible click target for {name}")

    def aim(point):
        send("move", *point)
        actual = call(target, "clickTarget", role, name, *map(str, point))
        require(actual == name, f"{role}: expected {name} at {point}, found {actual}")

    return click_and_wait(send, until, point, effect, what, aim=aim, **kwargs)


def click_and_wait(send, until, point, effect, what, *, button="button", aim=None, pressed=None, receipt=None):
    """Complete a real click before allowing the next pointer move."""
    if effect is None and pressed is None and receipt is None:
        raise ValueError("click needs an effect, pressed state, or receiver receipt")
    if aim is not None:
        aim(point)
    elif point is not None:
        send("move", *point)
    before = receipt() if receipt is not None else None
    send(button, "down")
    try:
        if pressed is not None:
            until(pressed, f"press not observed before release: {what}")
    finally:
        send(button, "up")

    if receipt is not None:
        def received():
            row = receipt()
            return row if (row and row["sequence"] > (before["sequence"] if before else 0)
                           and tuple(row["point"]) == tuple(point)) else None

        return until(received, what)
    if effect is None:
        return until(lambda: pressed() is False, what)
    return until(effect, what)

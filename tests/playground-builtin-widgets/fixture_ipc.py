"""Read JSON receipts returned by the cohort's IPC probes."""

import json
import os
import subprocess
from pathlib import Path


def load_motion_probe(*, editor=True):
    probe = Path(__file__).with_name("motion-probe.inc").read_text()
    return probe if editor else probe.split('  IpcHandler {', 1)[0]


def parse_reply(target, name, output):
    try:
        return json.loads(output or "null")
    except json.JSONDecodeError as error:
        raise AssertionError(f"{target}.{name} returned non-JSON output: {output!r}") from error


def read(call, target, name, *args):
    return parse_reply(target, name, call(target, name, *args))


def preview_attempt_readiness(attempt, generation, expected_status):
    """Return None until current and settled; otherwise check the expected status."""
    observed = attempt.get("generation")
    status = attempt["status"]
    if observed is None or observed != generation or status in ("waiting", "loading"):
        return None
    return status == expected_status


def refocus_playground(win):
    socket, = Path("/run/user/1000").glob("niri.wayland-*.sock")
    subprocess.run(["niri", "msg", "action", "focus-window", "--id", str(win)], check=True,
                   env=dict(os.environ, NIRI_SOCKET=str(socket)), timeout=10)


def focus_source(call, exact, refocus, send, until, what):
    """Follow the real Tab chain, observing each transition before sending the next key."""
    refocus()

    def focus():
        return read(call, "cohortEditor", "sourceTabFocus")

    def advanced(previous):
        state = focus()
        return state if state and state["item"] != previous else None

    state = until(focus, f"Playground window did not regain focus: {what}")
    visited = set()
    while not state["sourceFocused"]:
        item = state["item"]
        if item in visited:
            raise AssertionError(f"Tab returned to {item} before focusing the source: {what}")
        visited.add(item)
        send("key", "tab")
        state = until(lambda: advanced(item), f"Tab did not advance focus from {item}: {what}")
    until(lambda: (source := exact()) and source["sourceFocused"], what)
    print(f"PASS QMP source focus ({len(visited)} Tab presses): {what}")


def bar_address(call, widget, section):
    address = call("m9Examples", "barAddress", widget, section)
    if not address:
        raise AssertionError(f"no unique configured bar placement for {widget} in {section}")
    return address


def click_current(call, target, role, name, send, until, require, effect, what, *, placement=None, **kwargs):
    """Read the live target and its receiver's motion together."""
    detail = kwargs.pop("detail", "")
    if role in ("bar", "sample"):
        if not placement:
            raise ValueError(f"{name}: {role} click needs a full bar placement address")
        name, detail = placement, name
    resolve = lambda: read(call, target, "clickState", role, name, detail)
    return click_and_wait(send, until, resolve, effect, what, name=name, **kwargs)


def layer_origin(screen, local, extent):
    # Undo the relay's 0..extent-1 -> 0..extent transform before subtraction.
    return tuple(round(px * size / (size - 1) - pos) for px, pos, size in zip(screen, local, extent))


def screen_point(origin, local, extent):
    return tuple(round((offset + pos) * (size - 1) / size) for offset, pos, size in zip(origin, local, extent))


def fresh_motion(send, until, resolve, pointer, name, what, confirm):
    """Aim at the latest live center and wait for dispatch before pressing."""
    armed = None
    origin = None
    calibrated = None
    last = None

    def move(identity, point, previous, phase):
        nonlocal armed
        armed = (identity, point, sequence(previous), phase)
        send("move", *point)

    def observe():
        nonlocal armed, last, origin, calibrated
        state = last = resolve()
        if not state or not state.get("point"):
            armed = None
            return None
        center = tuple(state["point"])
        identity = (center, state["geometry"])
        actual = state["hit"]
        if name is not None and actual != name:
            raise AssertionError(f"expected {name} at {center}, found {actual}")
        layer = state.get("layer")
        motion = state.get("motion")
        alternate = state.get("alternate")
        if armed is None or armed[0] != identity:
            origin = calibrated = None
            if layer:
                seed = tuple(layer["seed"] if pointer() != tuple(layer["seed"]) else layer["otherSeed"])
                move(identity, seed, layer["calibration"], "calibrate")
                return None

        if layer:
            if armed[3] == "calibrate":
                delivered = layer["calibration"]
                if sequence(delivered) <= armed[2]:
                    return None
                calibrated = armed[1]
                origin = layer_origin(calibrated, delivered["local"], layer["extent"])
            center = screen_point(origin, layer["center"], layer["extent"])
            alternate = layer.get("alternate")
            if alternate:
                alternate = screen_point(origin, alternate, layer["extent"])

        if armed is None or armed[0] != identity or armed[3] == "calibrate":
            if (calibrated if layer else pointer()) == center:
                if not alternate or tuple(alternate) == center:
                    raise AssertionError(f"{name}: no second point on the same receiver near {center}")
                move(identity, tuple(alternate), motion, "alternate")
            else:
                move(identity, center, motion, "center")
            return None

        _, point, before, phase = armed
        if sequence(motion) <= before:
            return None
        received = screen_point(origin, motion["local"], layer["extent"]) if layer else tuple(motion["point"])
        if received != point:
            return None
        if phase == "alternate":
            move(identity, center, motion, "center")
            return None
        if confirm is not None and not confirm():
            return None
        return center, origin, motion

    try:
        return until(observe, f"fresh motion not observed before press: {what}")
    except AssertionError as error:
        raise AssertionError(f"{error}; last live target: {last}") from error


def sequence(receipt):
    return receipt["sequence"] if receipt else 0


def click_and_wait(send, until, resolve, effect, what, *, name=None, pointer=None, button="button", pressed=None,
                   receipt=None, confirm=None):
    """Require delivered motion at a live target, then observe click completion."""
    if not callable(resolve):
        raise ValueError("click needs a live target resolver")
    if effect is None and pressed is None and receipt is None:
        raise ValueError("click needs an effect, pressed state, or receiver receipt")
    point, origin, motion = fresh_motion(send, until, resolve, pointer or (lambda: getattr(send, "last_point", None)),
                                         name, what, confirm)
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
            if sequence(row) <= sequence(before):
                return None
            if origin is not None:
                same_point = tuple(map(round, row["local"])) == tuple(map(round, motion["local"]))
            else:
                same_point = tuple(row["point"]) == point
            return row if same_point else None

        return until(received, what)
    if effect is None:
        return until(lambda: pressed() is False, what)
    return until(effect, what)

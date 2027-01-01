"""Expand a predeclared Mac plan and check its paired observations."""
from collections import Counter
import hashlib
import json
import math
import re
import subprocess


PIXELS = ("F", "V90", "V95")
BOUNDS = ((1440, 900), (1024, 768), (1920, 1080))
CHECKS = {"view", "identity", "commands", "semantics", "focus", "hitTargets",
          "interaction", "font", "effects"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def text(value):
    return isinstance(value, str) and value.strip().lower() not in ("", "-", "—", "todo", "placeholder", "tbd")


def artifact(folder, digest):
    require(isinstance(digest, str) and re.fullmatch("[a-f0-9]{64}", digest), "Expected artifact digest")
    path = folder / digest
    require(path.is_file() and path.stat().st_size, f"Missing evidence bundle or artifact {path}")
    actual = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            actual.update(block)
    require(actual.hexdigest() == digest, f"Changed evidence bundle or artifact {digest}")
    return path


def configuration(state):
    w, h = state["bounds"]
    suffix = f"-ref{state['referenceScale']}" if "referenceScale" in state else ""
    return (f"{state['key']}/{state['phase']}/{state['locale']}/{state['appearance']}/"
            f"{w}x{h}@{state['scale']}{suffix}")


def expand(plan):
    """Expand the common matrix independently of any submitted measurements."""
    locales = plan["locales"]
    require(isinstance(locales, list) and "en-US" in locales and
            (set(locales) >= {"en-US", "ru-RU"} or text(plan.get("localeReason"))),
            "Declare English and Russian or justify locale independence")
    require(all(text(plan.get(k)) for k in ("fixture", "expected", "handler", "macRoute", "owner")),
            "Missing fixture, expected result, handler, Mac route or owner")
    keys, states = set(), []
    for entry in plan["states"]:
        key = entry["key"]
        require(re.fullmatch("[a-z0-9-]+", key) and key not in keys, f"Invalid or duplicate state key {key}")
        keys.add(key)
        require(not set(entry) & {"runs", "locale", "bounds", "scale", "appearance", "masks", "referenceScale"},
                f"{key}: configurations belong in extras and results in the review")
        base = [dict(locale=locale, appearance="light", bounds=list(bounds), scale=scale)
                for locale in locales for bounds in BOUNDS for scale in (1, 2)]
        for cfg in base + entry.get("extra", []):
            require(set(cfg) - {"referenceScale"} == {"locale", "appearance", "bounds", "scale"},
                    f"{key}: invalid configuration")
            if "referenceScale" in cfg:
                require(type(cfg["referenceScale"]) is int and cfg["referenceScale"] in (1, 2)
                        and cfg["referenceScale"] != cfg["scale"], f"{key}: invalid reference scale")
            states.append(dict(entry, **cfg))
    by_id = {configuration(s): s for s in states}
    require(len(by_id) == len(states), "Duplicate planned configuration")
    for config, masks in plan.get("masks", {}).items():
        require(config in by_id and by_id[config]["class"] == "direct", f"Unknown mask target {config}")
        by_id[config]["masks"] = masks
    return states


def grid(state):
    backing = 1 if "referenceScale" in state else state["scale"]
    w, h = (n * backing for n in state["bounds"])
    masks = []
    for mask in state.get("masks", []):
        x, y, width, height = mask["rect"]
        require(mask["kind"] in ("clock", "caret", "system") and text(mask["reason"]) and
                all(type(n) is int for n in (x, y, width, height)) and
                x >= 0 and y >= 0 and width > 0 and height > 0 and x + width <= w and y + height <= h,
                "Invalid mask")
        masks.append(mask["rect"])
    # Sweep vertical strips so overlapping exclusions only subtract once.
    edges = sorted({edge for x, _, width, _ in masks for edge in (x, x + width)})
    area = w * h
    for left, right in zip(edges, edges[1:]):
        end = 0
        for top, bottom in sorted((y, y + height) for x, y, width, height in masks if x <= left < x + width):
            area -= (right - left) * max(0, bottom - max(top, end))
            end = max(end, bottom)
    require(area > 0, "Empty comparison grid")
    return w, h, masks, area


def number(n):
    return type(n) in (int, float) and math.isfinite(n)


def displacement(control):
    a, b = control["reference"], control["candidate"]
    require(text(control["name"]) and len(a) == len(b) == 4 and
            all(number(n) for n in a + b) and
            all(x1 < x2 and y1 < y2 for x1, y1, x2, y2 in (a, b)), "Invalid control edges")
    return max(abs(x - y) for x, y in zip(a, b))


def check_interaction(run):
    checks = run.get("checks", {})
    for key in sorted(CHECKS):
        require(checks.get(key) is True, f"Missing or failed {key} check")
    controls = run.get("controls")
    require(isinstance(controls, list) and controls and all(displacement(c) <= 2 for c in controls),
            "Missing geometry or control beyond 2 pt")
    if "timing" in run:
        ref, actual = run["timing"]
        require(number(ref) and number(actual) and min(ref, actual) >= 0 and
                abs(ref - actual) <= max(50, ref * 0.15), "Transition outside timing tolerance")
    else:
        require(text(run.get("staticReason")), "Missing timing or static reason")


def attach_runs(states, results, artifacts):
    """Join by frozen configuration ID. Return inputs for one batch of PNG comparisons."""
    expected = {configuration(s): s for s in states}
    require(isinstance(results, dict) and results.keys() <= expected.keys(), "Undeclared result configuration")
    pairs = []
    for config, runs in results.items():
        state = expected[config]
        require(state["class"] != "blocked" and isinstance(runs, list) and len(runs) == 2,
                f"{config}: expected two independent runs on an available state")
        require(all(text(r.get("run")) and text(r.get("reset")) for r in runs) and
                runs[0]["run"] != runs[1]["run"] and runs[0]["reset"] != runs[1]["reset"],
                f"{config}: distinct run IDs and reset traces required")
        for r in runs:
            artifact(artifacts, r["reset"])
        if state["class"] == "native":
            require(all(not set(r) & {"compared", "different"} for r in runs), "Native outcomes have no scores")
            state["runs"] = [r["outcome"] for r in runs]
            continue
        state["runs"] = runs
        w, h, masks, _ = grid(state)
        for run in runs:
            pairs.append(dict(reference=str(artifact(artifacts, run["reference"])),
                              candidate=str(artifact(artifacts, run["candidate"])),
                              width=w, height=h, masks=masks, compared=run["compared"],
                              referenceFactor=state.get("referenceScale", 1),
                              candidateFactor=state["scale"] if "referenceScale" in state else 1,
                              different=run["different"], label=f"{config}/{run['run']}"))
    return pairs


def replay(root, pairs):
    if not pairs:
        return
    result = subprocess.run(["swift", "-O", str(root / "scripts/compare-parity.swift"), "--batch"],
                            text=True, input=json.dumps(pairs), capture_output=True)
    require(result.returncode == 0 and result.stdout.strip() == str(len(pairs)),
            f"PNG verification failed: {result.stderr.strip()}")


def check_states(key, credit, cases, states):
    """Check evidence per configuration. The two independent runs are ordered by array index."""
    identities, mapped = set(), set()
    required = set()
    counts = Counter()
    scores, representatives = [], []
    require(isinstance(states, list), f"{key}: states must be an array")
    for state in states:
        case, kind = state["case"], state["class"]
        require(case in cases and kind in ("direct", "native", "blocked"), f"{key}: unknown case or class")
        require(text(state["state"]) and text(state["locale"]) and len(state["bounds"]) == 2 and
                all(type(n) is int and n > 0 for n in state["bounds"]) and
                type(state["scale"]) is int and state["scale"] in (1, 2),
                f"{key}: invalid state configuration")
        require(state.get("appearance") in ("light", "dark") and
                state.get("phase") in ("static", "start", "midpoint", "final", "cancel"),
                f"{key}: declare appearance and phase")
        prefix = (case, state["state"], state["phase"])
        identity = (*prefix, state["locale"], state["appearance"], tuple(state["bounds"]), state["scale"],
                    state.get("referenceScale"))
        if kind == "direct":
            required.update((*prefix, "en-US", "light", bounds, scale, None)
                            for bounds in BOUNDS for scale in (1, 2))
        require(identity not in identities, f"{key}: duplicate state {identity}")
        identities.add(identity)
        mapped.add(case)
        counts[kind] += 1
        runs = state.get("runs", [])
        require(isinstance(runs, list), f"{key}: runs must be an array")
        if kind == "blocked":
            require(text(state.get("reason")) and text(state.get("retry")) and
                    text(state.get("nextObservation")) and not runs,
                    f"{key}: blocked state needs reason and retry, no result")
        elif kind == "native":
            require(state.get("basis") in ("TaskovskyNet", "macOS") and
                    all(text(state.get(field)) for field in ("reason", "pattern", "criteria", "approvedBy")),
                    f"{key}: native classification needs prior approval and criteria")
            require(not runs or (len(runs) == 2 and all(run in ("pass", "fail") for run in runs)),
                    f"{key}: native review needs two outcomes without pixel scores")
            if "Q" in credit:
                require(runs == ["pass", "pass"], f"{key}: native checks incomplete")
        else:
            require(type(state.get("representative")) is bool, f"{key}: declare representative status")
            _, _, _, area = grid(state)
            if not runs:
                require("V95" not in credit and not ("V90" in credit and state["representative"]),
                        f"{key}: missing required direct measurement")
                continue
            require(len(runs) == 2, f"{key}: expected two independent pairs")
            for run in runs:
                n, d = run["compared"], run["different"]
                require(type(n) is int and type(d) is int and n == area and 0 <= d <= n,
                        f"{key}: impossible pixel counts")
                if "V95" in credit or "Q" in credit:
                    check_interaction(run)
                    require(state["phase"] != "midpoint" or "timing" in run, "Transition needs timing")
                scores.append(10000 * (n - d) // n)
                if state["representative"]:
                    representatives.append(scores[-1])

    if "B" in credit:
        require(credit.get("Code") == "x" and "Wire" in credit, f"{key}: behavior needs Code and Wire review")
    if "Q" in credit or any(g in credit for g in PIXELS):
        require(mapped == cases and states, f"{key}: map every case before visual credit")
        if not counts["direct"] and not counts["blocked"]:
            require(all(credit.get(g) == "na" for g in PIXELS), f"{key}: native-only workflow needs three na cells")
        else:
            require(all(credit.get(g) != "na" for g in PIXELS), f"{key}: only fully native workflows may use na")
            require(credit.get("F") == "x" and scores, f"{key}: F needs a repeated pair")
            if "V90" in credit:
                require(representatives and min(representatives) >= 9000, f"{key}: V90 evidence incomplete or below 90")
            if "V95" in credit:
                require(required <= identities, f"{key}: incomplete standard configuration matrix")
                require("B" in credit and "V90" in credit and not counts["blocked"] and min(scores) >= 9500,
                        f"{key}: V95 prerequisites or threshold")
            if "Q" in credit:
                require("V95" in credit and min(scores) >= 9800, f"{key}: Q requires V95 and every pair at 98")
        if "Q" in credit:
            require("B" in credit, f"{key}: Q requires B")
    return counts

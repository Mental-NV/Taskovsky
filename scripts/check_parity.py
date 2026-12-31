#!/usr/bin/env python3
"""Validate the Mac register against pinned TaskovskyNet and count reviewed evidence."""
import argparse
from collections import Counter
from functools import lru_cache
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PIN = "b4c6ce0533d97a83ac60b3f542e4bbab5270cf59"
TICKTICK = "8.2.20 (922)"
PIXELS = ("F", "V90", "V95")
COLUMNS = ("Code", "B", "Wire", *PIXELS, "Q")
EXITS = {f"EXIT-{n:02d}" for n in range(1, 7)}
PHONES = {f"I{n:02d}" for n in range(1, 13)}
HEADING = re.compile(r"^### ([A-Z0-9]+-\d+) · (.+)$", re.M)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", repo, *args], text=True).strip()


def check_group(group, text, original, index, titles, cases):
    page = Path("groups", group + ".md")
    sections = list(HEADING.finditer(text))
    require(HEADING.findall(text) == HEADING.findall(original), f"{group}: headings")
    for i, heading in enumerate(sections):
        key, title = heading.groups()
        require(key.startswith(group + "-") and key not in titles, f"{key}: duplicate or misplaced ID")
        titles[key] = f"[{key}]({page}#{key.lower()}) {title}"
        end = sections[i + 1].start() if i + 1 < len(sections) else len(text)
        body = text[heading.end():end]
        expected = [item["key"] for item in index[key]["cases"]]
        listed = [case for line in body.splitlines() if line.startswith(("Windows ·", "`"))
                  for case in re.findall(r"`([^`]+)`", line)]
        require(Counter(listed) == Counter(expected), f"{key}: wrong cases under this heading")
        require(body.count("**Capture needed.**") == int(not expected), f"{key}: missing setup marker")
        cases[key] = set(expected) or {"fresh"}


def inventory(docs, net):
    require(git(net, "rev-parse", "HEAD") == PIN, f"Expected TaskovskyNet {PIN}")
    source = net / "docs/parity"
    require(not git(net, "status", "--porcelain", "--untracked-files=no", "--", "docs/parity"),
            "TaskovskyNet register has local changes")
    index = json.loads((source / "current.json").read_text())["workflows"]
    groups = {p.stem for p in (source / "groups").glob("*.md")} - {"EXIT"}
    require(len(groups) == 44 and groups | {"EXIT"} == {p.stem for p in (docs / "groups").glob("*.md")},
            "Group file mismatch")
    titles, cases = {}, {}
    for group in sorted(groups):
        page = Path("groups", group + ".md")
        text = (docs / page).read_text()
        check_group(group, text, (source / page).read_text(), index, titles, cases)
    require(len(titles) == 173 and set(titles) | EXITS == set(index), "Workflow inventory mismatch")
    require(sum(len(index[k]["cases"]) for k in titles) == 835 and
            sum(not index[k]["cases"] for k in titles) == 9, "Case inventory mismatch")
    return titles, cases


def rows(docs, titles):
    result = {}
    for name, pattern, expected in [
        ("tracker.md", r"\| \[([A-Z0-9]+-\d+)\]", set(titles)),
        ("groups/EXIT.md", r"\| (EXIT-\d+) \|", EXITS),
        ("iphone.md", r"\| (I\d+) \|", PHONES),
    ]:
        found = set()
        for line in (docs / name).read_text().splitlines():
            match = re.match(pattern, line)
            if not match:
                continue
            key = match[1]
            require(key in expected and key not in found, f"{name}: duplicate or unexpected {key}")
            found.add(key)
            cells = [c.strip() for c in line.strip("|").split("|")]
            if key in titles:
                require(len(cells) == len(COLUMNS) + 2 and cells[0] == titles[key], f"{key}: row shape or title")
                flags = dict(zip(COLUMNS, cells[1:-1]))
            else:
                require(len(cells) == (3 if key in EXITS else 5), f"{key}: row shape")
                flags = {"E" if key in EXITS else "I": cells[-2]}
            for gate, mark in flags.items():
                require(mark in ("·", "~", "!", "f", "x") or
                        (mark == "na" and gate in (*PIXELS, "Wire")), f"{key}: invalid {gate} mark")
            if any(mark != "·" for mark in flags.values()):
                require(cells[-1] not in ("", "—"), f"{key}: missing evidence or next action")
            result[key] = flags
        require(found == expected, f"{name}: missing {sorted(expected - found)}")
    return result


@lru_cache(maxsize=None)
def check_candidate(root, sha):
    require(re.fullmatch("[a-f0-9]{40}", sha), "Full candidate SHA required")
    git(root, "merge-base", "--is-ancestor", sha, "HEAD")
    paths = ("--", ".", ":(exclude)docs", ":(exclude)README.md")
    require(not git(root, "diff", "--name-only", sha, "HEAD", *paths) and
            not git(root, "diff", "--name-only", "HEAD", *paths) and
            not git(root, "ls-files", "--others", "--exclude-standard", "--",
                    "Sources", "Tests", "scripts", "TaskovskyMobile.xcodeproj", ":(exclude)**/__pycache__/**"),
            f"Stale candidate {sha}: source, tests or tools changed")


def text(value):
    return isinstance(value, str) and value.strip().lower() not in ("", "-", "—", "todo", "placeholder", "tbd")


def verify_report(root, artifacts, key, record, credit):
    require(record.get("id") == key and record.get("taskovskyNet") == PIN, f"{key}: wrong identity or pin")
    require(record.get("gates") == credit and text(record.get("reviewer")), f"{key}: missing gate review")
    check_candidate(root, record.get("candidate", ""))
    digest = record.get("artifactSHA256", "")
    require(re.fullmatch("[a-f0-9]{64}", digest), f"{key}: expected report digest")
    report = artifacts / digest
    require(report.is_file() and report.stat().st_size, f"{key}: missing evidence bundle {report}")
    actual = hashlib.sha256()
    with report.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            actual.update(block)
    require(actual.hexdigest() == digest, f"{key}: changed evidence bundle")
    if credit.get("Wire") == "na":
        require(text(record.get("localReason")), f"{key}: missing local-only justification")
    if key in {"EXIT-01", "EXIT-02", "EXIT-03", "EXIT-04"} or record.get("states") or set(credit) & set(PIXELS):
        require(record.get("ticktick") == TICKTICK, f"{key}: wrong TickTick build")


def check_states(key, credit, cases, states):
    """Check evidence per configuration. The two independent runs are ordered by array index."""
    identities, mapped = set(), set()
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
        identity = (case, state["state"], state["locale"], tuple(state["bounds"]), state["scale"])
        require(identity not in identities, f"{key}: duplicate state {identity}")
        identities.add(identity)
        mapped.add(case)
        counts[kind] += 1
        runs = state.get("runs", [])
        require(isinstance(runs, list), f"{key}: runs must be an array")
        if kind == "blocked":
            require(text(state.get("reason")) and text(state.get("retry")) and not runs,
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
            if not runs:
                require("V95" not in credit and not ("V90" in credit and state["representative"]),
                        f"{key}: missing required direct measurement")
                continue
            require(len(runs) == 2, f"{key}: expected two independent pairs")
            for run in runs:
                n, d = run["compared"], run["different"]
                require(type(n) is int and type(d) is int and n > 0 and 0 <= d <= n,
                        f"{key}: impossible pixel counts")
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
                require("B" in credit and "V90" in credit and not counts["blocked"] and min(scores) >= 9500,
                        f"{key}: V95 prerequisites or threshold")
            if "Q" in credit:
                require("V95" in credit and min(scores) >= 9800, f"{key}: Q requires V95 and every pair at 98")
        if "Q" in credit:
            require("B" in credit, f"{key}: Q requires B")
    return counts


def audit(root, net, artifacts, release=False):
    check_candidate.cache_clear()
    docs = root / "docs/parity"
    titles, cases = inventory(docs, net)
    register = rows(docs, titles)
    states, progress = Counter(), Counter()
    unmapped = 0
    evidence = docs / "evidence"
    require(all(p.stem in register for p in evidence.glob("*.json")), "Unknown evidence ID")
    for key, flags in register.items():
        credit = {g: value for g, value in flags.items() if value in ("x", "na")}
        path = evidence / (key + ".json")
        record = json.loads(path.read_text()) if path.exists() else {}
        if credit:
            require(record, f"{key}: missing reviewed record {path}")
            verify_report(root, artifacts, key, record, credit)
        elif record:
            require(record.get("id") == key and record.get("taskovskyNet") == PIN and
                    not record.get("gates") and record.get("ticktick") == TICKTICK, f"{key}: invalid plan")
        if key in cases:
            planned = record.get("states", [])
            if not credit:
                require(not any(s.get("runs") for s in planned), f"{key}: unreviewed plan contains results")
            states.update(check_states(key, credit, cases[key], planned))
            unmapped += len(cases[key] - {s["case"] for s in planned})
        for gate, mark in flags.items():
            progress[gate, mark] += 1
    excluded = sum(progress[g, "na"] for g in PIXELS)
    passed = sum(progress[g, "x"] for g in ("B", *PIXELS, "Q", "E"))
    total = 5 * len(titles) + len(EXITS) - excluded
    print(f"Mac Q {progress['Q', 'x']}/{len(titles)} | applicable gates {passed}/{total} "
          f"({excluded} pixel gates inapplicable) | EXIT {progress['E', 'x']}/6 | iPhone {progress['I', 'x']}/12")
    print(f"Code {progress['Code', 'x']} reviewed, {progress['Code', '~']} in progress | "
          f"B {progress['B', 'x']} | Wire {progress['Wire', 'x']} verified, {progress['Wire', 'na']} local")
    print(f"Declared states: {states['direct']} direct, {states['native']} native, {states['blocked']} blocked "
          f"| {unmapped} setups unmapped (including fresh setups)")
    if release:
        require(passed == total and progress["I", "x"] == len(PHONES), "Final candidate is not fully qualified")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--net", type=Path, default=ROOT.parent / "TaskovskyNet")
    parser.add_argument("--artifacts", type=Path, default=os.environ.get("TASKOVSKY_PARITY_ARTIFACTS",
                                                                        ROOT / "build/parity/evidence"))
    parser.add_argument("--release", action="store_true", help="also fail on incomplete qualification")
    args = parser.parse_args()
    try:
        audit(ROOT, args.net.resolve(), args.artifacts.resolve(), args.release)
    except (ValueError, KeyError, TypeError, AttributeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Parity check failed: {error}")


if __name__ == "__main__":
    main()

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

from parity_visual import (PIXELS, artifact, attach_runs, check_states, configuration,
                           displacement, expand, replay, require, text)

PROTOCOL = 2
ROOT = Path(__file__).resolve().parents[1]
PIN = "b4c6ce0533d97a83ac60b3f542e4bbab5270cf59"
TICKTICK = "8.2.20 (922)"
COLUMNS = ("Code", "B", "Wire", *PIXELS, "Q")
EXITS = {f"EXIT-{n:02d}" for n in range(1, 7)}
PHONES = {f"I{n:02d}" for n in range(1, 13)}
HEADING = re.compile(r"^### ([A-Z0-9]+-\d+) · (.+)$", re.M)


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


class Historical(ValueError):
    """Valid candidate ancestry with inputs that no longer qualify for current credit."""


@lru_cache(maxsize=None)
def check_candidate(root, sha):
    require(re.fullmatch("[a-f0-9]{40}", sha), "Full candidate SHA required")
    git(root, "merge-base", "--is-ancestor", sha, "HEAD")
    paths = ("--", ".", ":(exclude)docs", ":(exclude)README.md")
    return not (git(root, "diff", "--name-only", sha, "HEAD", *paths) or
                git(root, "diff", "--name-only", "HEAD", *paths) or
                git(root, "ls-files", "--others", "--exclude-standard", "--",
                    "Sources", "Tests", "scripts", "TaskovskyMobile.xcodeproj", ":(exclude)**/__pycache__/**"))


def verify_report(root, artifacts, key, record, credit):
    require(record.get("id") == key and record.get("taskovskyNet") == PIN, f"{key}: wrong identity or pin")
    require(record.get("gates") == credit and text(record.get("reviewer")), f"{key}: missing gate review")
    sha = record.get("candidate", "")
    if not check_candidate(root, sha):
        raise Historical(f"Stale candidate {sha}: source, tests or tools changed")
    if record.get("protocol") != PROTOCOL:
        raise Historical("Evidence protocol changed")
    if credit.get("Wire") == "na":
        require(text(record.get("localReason")), f"{key}: missing local-only justification")
    if key in {"EXIT-01", "EXIT-02", "EXIT-03", "EXIT-04"} or set(credit) & {*PIXELS, "Q"}:
        if record.get("ticktick") != TICKTICK:
            raise Historical("TickTick build changed")
    manifest = json.loads(artifact(artifacts, record["artifactSHA256"]).read_bytes())
    require(all(manifest.get(k) == record.get(k) for k in
                ("id", "candidate", "protocol", "gates", "planSHA256", "taskovskyNet", "ticktick")),
            f"{key}: mismatched manifest")
    artifact(artifacts, manifest["report"])
    return manifest


def load_plan(docs, key):
    path = docs / "evidence" / (key + ".json")
    if not path.exists():
        return {}, [], None
    raw = path.read_bytes()
    plan = json.loads(raw)
    require(plan["id"] == key and plan["taskovskyNet"] == PIN and plan["ticktick"] == TICKTICK and
            not plan.get("gates") and not plan.get("runs"), f"{key}: invalid plan or reference")
    return plan, expand(plan), hashlib.sha256(raw).hexdigest()


def frozen_plan(root, key, record, plan, digest):
    require(plan and text(plan.get("reviewedBy")) and text(plan.get("applicability")),
            f"{key}: review the plan and its applicability before measurement")
    if record.get("planSHA256") != digest:
        raise Historical("Plan changed")
    filename = "docs/parity/evidence/" + plan["id"] + ".json"
    original = subprocess.check_output(["git", "-C", root, "show", record["candidate"] + ":" + filename])
    require(hashlib.sha256(original).hexdigest() == digest, f"{key}: plan was not frozen on the candidate")


def check_pilot(key, states, manifest, artifacts):
    # EXIT establishes the harness. There is no similarity threshold for this pilot.
    language = "en-US" if key == "EXIT-01" else "ru-RU"
    expected = {"before", "staged", "cancelled"}
    required = [s for s in states if s["key"] in expected and s["case"] == "task-date" and
                s["locale"] == language and s["appearance"] == "light" and "referenceScale" not in s and
                (key == "EXIT-01" or s["bounds"] == [1024, 768])]
    require({s["key"] for s in required} == expected and
            all(s["class"] == "direct" and s.get("runs") and not s.get("masks") for s in required),
            f"{key}: missing unmasked pilot configurations")
    if key == "EXIT-01":
        shift = manifest["shift"]
        require(displacement(shift) > 2 and shift["before"] != shift["after"], "Missing shifted control failure")
        require(type(shift["different"]) is int and shift["different"] > 0, "Control frames must differ")
        return [dict(reference=str(artifact(artifacts, shift["before"])),
                     candidate=str(artifact(artifacts, shift["after"])),
                     width=shift["width"], height=shift["height"], masks=[],
                     compared=shift["width"] * shift["height"], different=shift["different"], label="Shift")]
    return []


def audit(root, net, artifacts, release=False):
    check_candidate.cache_clear()
    docs = root / "docs/parity"
    titles, cases = inventory(docs, net)
    register = rows(docs, titles)
    states, progress = Counter(), Counter()
    candidates, history, pairs = set(), [], []
    unmapped = 0
    reviews = docs / "reviews"
    require(all(p.stem in cases for p in (docs / "evidence").glob("*.json")), "Unknown plan ID")
    require(all(p.stem in register for p in reviews.glob("*.json")), "Unknown review ID")
    for key, flags in register.items():
        credit = {g: value for g, value in flags.items() if value in ("x", "na")}
        pilot = key in {"EXIT-01", "EXIT-02"}
        plan_key = "TIME1-01" if pilot else key
        plan, planned, digest = load_plan(docs, plan_key)
        report = reviews / (key + ".json")
        if credit:
            require(report.exists(), f"{key}: missing reviewed record {report}")
            record = json.loads(report.read_bytes())
            try:
                manifest = verify_report(root, artifacts, key, record, credit)
                runs = manifest.get("runs", {})
                if pilot or runs or set(credit) & {*PIXELS, "Q"}:
                    require(plan_key in cases, f"{key}: unexpected visual results")
                    frozen_plan(root, key, record, plan, digest)
                    pairs.extend(attach_runs(planned, runs, artifacts))
                if pilot:
                    pairs.extend(check_pilot(key, planned, manifest, artifacts))
                    check_states(key, {}, cases[plan_key], planned)
                candidates.add(record["candidate"])
            except Historical as error:
                history.append(f"{key} ({error})")
                credit = {}
        if key in cases:
            states.update(check_states(key, credit, cases[key], planned))
            unmapped += len(cases[key] - {s["case"] for s in planned})
        for gate, mark in flags.items():
            if mark not in ("x", "na") or gate in credit:
                progress[gate, mark] += 1
    replay(root, pairs)
    if history:
        print("Historical reviews excluded from current totals: " + ", ".join(history))
    if candidates:
        print("Credited candidates: " + ", ".join(sorted(candidates)))
    excluded = sum(progress[g, "na"] for g in PIXELS)
    passed = sum(progress[g, "x"] for g in ("B", *PIXELS, "Q", "E"))
    total = 5 * len(titles) + len(EXITS) - excluded
    print(f"Mac Q {progress['Q', 'x']}/{len(titles)} | applicable gates {passed}/{total} "
          f"({excluded} pixel gates inapplicable) | EXIT {progress['E', 'x']}/6 | iPhone {progress['I', 'x']}/12")
    print(f"Code {progress['Code', 'x']} reviewed, {progress['Code', '~']} in progress | "
          f"B {progress['B', 'x']} | Wire {progress['Wire', 'x']} verified, {progress['Wire', 'na']} local")
    print(f"Planned configurations: {states['direct']} direct, {states['native']} native, {states['blocked']} blocked "
          f"| {unmapped} setups unmapped (including fresh setups)")
    if release:
        require(not history and len(candidates) <= 1, "Release needs one current candidate without stale reviews")
        require(passed == total and progress["I", "x"] == len(PHONES), "Final candidate is not fully qualified")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--net", type=Path, default=ROOT.parent / "TaskovskyNet")
    parser.add_argument("--artifacts", type=Path, default=os.environ.get("TASKOVSKY_PARITY_ARTIFACTS",
                                                                        ROOT / "build/parity/evidence"))
    parser.add_argument("--release", action="store_true", help="also fail on incomplete qualification")
    parser.add_argument("--plan", metavar="ID", help="print the expanded plan digest and configuration IDs")
    args = parser.parse_args()
    try:
        audit(ROOT, args.net.resolve(), args.artifacts.resolve(), args.release)
        if args.plan:
            require(re.fullmatch("[A-Z0-9]+-[0-9]+", args.plan), "Invalid plan ID")
            plan, states, digest = load_plan(ROOT / "docs/parity", args.plan)
            require(plan, "Missing plan")
            print(f"Plan SHA256 {digest}")
            for state in states:
                print(configuration(state), state["case"], state["class"])
    except (ValueError, KeyError, TypeError, AttributeError, OSError, subprocess.CalledProcessError) as error:
        sys.exit(f"Parity check failed: {error}")


if __name__ == "__main__":
    main()

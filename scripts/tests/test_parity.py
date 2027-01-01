"""Run from the repo root with python3 -B -m unittest discover -s scripts/tests."""
from contextlib import redirect_stdout
import hashlib
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_parity as check
import parity_visual as visual


def run(area, different):
    return dict(compared=area, different=area * different // 100,
                checks=dict.fromkeys(visual.CHECKS, True), staticReason="Still frame",
                controls=[dict(name="Date button", reference=[0, 0, 30, 30], candidate=[2, 0, 32, 30])])


def direct(different=2, representative=True, bounds=(1440, 900), scale=2):
    area = bounds[0] * bounds[1] * scale * scale
    return dict(key="open", case="sample", state="open", locale="en-US", bounds=list(bounds), scale=scale,
                appearance="light", phase="static",
                **{"class": "direct"}, representative=representative,
                runs=[run(area, n) for n in (0, different)])


def native():
    return dict(key="dialog", case="sample", state="dialog", locale="en-US", bounds=[1440, 900], scale=2,
                appearance="light", phase="static", **{"class": "native"}, basis="macOS", reason="system picker", pattern="owner",
                criteria="Cancel returns focus", approvedBy="reviewer", runs=["pass", "pass"])


def validate(states, **overrides):
    credit = dict.fromkeys(check.COLUMNS, "x")
    credit.update(overrides)
    if any(s["class"] == "direct" for s in states):
        states = states + [direct(bounds=b, scale=k, representative=False)
                           for b in visual.BOUNDS for k in (1, 2) if (b, k) != ((1440, 900), 2)]
    return check.check_states("TEST-01", credit, {"sample"}, states)


class GateTests(unittest.TestCase):
    def test_direct_and_mixed(self):
        self.assertEqual(validate([direct(), native()]), {"direct": 6, "native": 1})
        self.assertEqual(validate([direct()])["direct"], 6)

    def test_minimum_over_both_runs_and_all_cases(self):
        with self.assertRaisesRegex(ValueError, "98"):
            validate([direct(3)])
        with self.assertRaisesRegex(ValueError, "V95"):
            validate([direct(6)])
        with self.assertRaisesRegex(ValueError, "V90"):
            validate([direct(11)])
        with self.assertRaisesRegex(ValueError, "V90"):
            validate([direct(representative=False)])
        with self.assertRaisesRegex(ValueError, "repeat|independent"):
            validate([dict(direct(), runs=direct()["runs"][:1])])
        with self.assertRaisesRegex(ValueError, "counts"):
            validate([direct(-1)])

    def test_first_pair_can_precede_behavior(self):
        check.check_states("TEST-01", {"F": "x"}, {"sample"}, [direct(98)])
        with self.assertRaisesRegex(ValueError, "Code and Wire"):
            check.check_states("TEST-01", {"B": "x"}, set(), [])

    def test_native_only_uses_no_pixel_credit(self):
        skip = dict.fromkeys(check.PIXELS, "na")
        self.assertEqual(validate([native()], **skip), {"native": 1})
        for states in ([direct()], [native(), direct()], [dict(native(), approvedBy="")],
                       [dict(native(), runs=[])], [dict(native(), runs=direct()["runs"])]):
            with self.subTest(states=states), self.assertRaises(ValueError):
                validate(states, **skip)
        with self.assertRaisesRegex(ValueError, "native-only"):
            validate([native()])

    def test_missing_access_blocks_final_credit(self):
        blocked = dict(case="sample", state="loading", locale="en-US", bounds=[1440, 900],
                       scale=2, appearance="light", phase="static", nextObservation="Observe",
                       **{"class": "blocked"}, reason="offline", retry="reach the state")
        check.check_states("TEST-01", {"F": "x"}, {"sample"}, [direct(), blocked])
        with self.assertRaisesRegex(ValueError, "V95"):
            validate([direct(), blocked])
        with self.assertRaisesRegex(ValueError, "fully native"):
            validate([blocked], **dict.fromkeys(check.PIXELS, "na"))

    def test_duplicate_or_missing_configurations(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            validate([direct(), direct()])
        with self.assertRaisesRegex(ValueError, "map every"):
            check.check_states("TEST-01", {"F": "x"}, {"sample", "missing"}, [direct()])
        with self.assertRaisesRegex(ValueError, "missing required"):
            validate([direct(), dict(direct(), state="focus", runs=[])])

    def test_native_failure_cannot_qualify(self):
        state = dict(native(), runs=["pass", "fail"])
        skip = dict.fromkeys(check.PIXELS, "na")
        check.check_states("TEST-01", skip, {"sample"}, [state])
        with self.assertRaisesRegex(ValueError, "native checks incomplete"):
            validate([state], **skip)


class InventoryTests(unittest.TestCase):
    def test_cases_must_belong_to_their_workflow(self):
        page = "### LINE1-01 · Tray\nWindows · `a`\n### LINE1-02 · Date\nWindows · `b`\n"
        index = {"LINE1-01": {"cases": [{"key": "a"}]}, "LINE1-02": {"cases": [{"key": "b"}]}}
        check.check_group("LINE1", page, page, index, {}, {})
        moved = page.replace("Windows · `a`", "").replace("`b`", "`a` · `b`")
        with self.assertRaisesRegex(ValueError, "LINE1-01"):
            check.check_group("LINE1", moved, page, index, {}, {})

    def test_exact_mobile_and_exit_ids(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "groups").mkdir()
            (root / "tracker.md").write_text("")
            phone = root / "iphone.md"
            shared = root / "groups/EXIT.md"
            for file, ids, fields in [(phone, check.PHONES, " | app | test"), (shared, check.EXITS, "")]:
                file.write_text("".join(f"| {k}{fields} | · | — |\n" for k in sorted(ids)))
            check.rows(root, {})
            for file, old, new in [(phone, "I12", "I99"), (shared, "EXIT-06", "EXIT-99")]:
                original = file.read_text()
                file.write_text(original.replace(old, new))
                with self.assertRaisesRegex(ValueError, new):
                    check.rows(root, {})
                file.write_text(original)

    def test_placeholder_note_cannot_verify_workflow(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            docs = root / "docs/parity"
            (docs / "groups").mkdir(parents=True)
            title = "[LINE1-01](groups/LINE1.md#line1-01) Tray"
            (docs / "tracker.md").write_text(f"| {title} |" + " x |" * len(check.COLUMNS) + " placeholder |\n")
            (docs / "iphone.md").write_text("".join(f"| {k} | app | test | · | — |\n" for k in check.PHONES))
            (docs / "groups/EXIT.md").write_text("".join(f"| {k} | · | — |\n" for k in check.EXITS))
            with patch.object(check, "inventory", return_value=({"LINE1-01": title}, {"LINE1-01": {"sample"}})):
                with self.assertRaisesRegex(ValueError, "missing reviewed record"):
                    check.audit(root, root, root)

    def test_release_totals_exclude_only_approved_native_pixel_gates(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            reviews = root / "docs/parity/reviews"
            reviews.mkdir(parents=True)
            registered = {k: {"E": "x"} for k in check.EXITS}
            registered.update({k: {"I": "x"} for k in check.PHONES})
            flags = dict.fromkeys(check.COLUMNS, "x")
            registered["TEST-01"] = dict(flags, F="na", V90="na", V95="na")
            registered["TEST-02"] = flags
            for key in registered:
                (reviews / f"{key}.json").write_text(json.dumps({"candidate": "a" * 40}))
            cases = {key: {"sample"} for key in ("TEST-01", "TEST-02")}

            def load(_, key):
                states = [native()] if key in ("TEST-01", "TEST-02") else []
                if key == "TEST-02":
                    states.extend(direct(bounds=b, scale=k) for b in visual.BOUNDS for k in (1, 2))
                return {}, states, None

            output = StringIO()
            titles = dict.fromkeys(cases)
            cases["TIME1-01"] = {"sample"}
            with patch.object(check, "inventory", return_value=(titles, cases)), \
                 patch.object(check, "rows", return_value=registered), \
                 patch.object(check, "load_plan", side_effect=load), \
                 patch.object(check, "check_pilot"), patch.object(check, "frozen_plan"), \
                 patch.object(check, "verify_report", return_value={}) as verify, redirect_stdout(output):
                check.audit(root, root, root, release=True)
                self.assertIn("13/13 (3 pixel gates inapplicable)", output.getvalue())
                phone = reviews / "I12.json"
                phone.write_text(json.dumps({"candidate": "b" * 40}))
                with self.assertRaisesRegex(ValueError, "one current candidate"):
                    check.audit(root, root, root, release=True)
                verify.side_effect = check.Historical("superseded")
                check.audit(root, root, root)
                self.assertIn("0/2 | applicable gates 0/16", output.getvalue())
                with self.assertRaisesRegex(ValueError, "stale reviews"):
                    check.audit(root, root, root, release=True)
                verify.side_effect = None
                registered["I12"]["I"] = "!"
                phone.unlink()
                with self.assertRaisesRegex(ValueError, "not fully qualified"):
                    check.audit(root, root, root, release=True)


class EvidenceTests(unittest.TestCase):
    def test_missing_changed_and_stale_evidence(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)

            def git(*args):
                return subprocess.check_output(["git", "-C", folder, *args], text=True).strip()

            git("init", "-q")
            git("config", "user.name", "Synthetic QA")
            git("config", "user.email", "qa@example.invalid")
            code = root / "source"
            code.write_text("tested")
            plan = dict(id="TEST-01", applicability="Approved for this fixture", reviewedBy="QA")
            path = root / "docs/parity/evidence/TEST-01.json"
            path.parent.mkdir(parents=True)
            path.write_text(json.dumps(plan))
            git("add", "source", "docs")
            git("commit", "-qm", "Synthetic test source")
            report = hashlib.sha256(b"review").hexdigest()
            (root / report).write_bytes(b"review")
            record = dict(id="EXIT-01", gates={"E": "x"}, reviewer="QA", taskovskyNet=check.PIN,
                          candidate=git("rev-parse", "HEAD"), ticktick=check.TICKTICK, protocol=check.PROTOCOL)
            frozen = hashlib.sha256(path.read_bytes()).hexdigest()
            review = dict(record, planSHA256=frozen)
            check.frozen_plan(root, "TEST-01", review, plan, frozen)
            with self.assertRaisesRegex(check.Historical, "Plan changed"):
                check.frozen_plan(root, "TEST-01", review, plan, "0" * 64)
            with self.assertRaisesRegex(ValueError, "not frozen"):
                check.frozen_plan(root, "TEST-01", dict(review, planSHA256="0" * 64), plan, "0" * 64)
            content = json.dumps(dict(record, report=report)).encode()
            digest = hashlib.sha256(content).hexdigest()
            record["artifactSHA256"] = digest

            def verify(**changes):
                check.check_candidate.cache_clear()
                check.verify_report(root, root, "EXIT-01", dict(record, **changes), {"E": "x"})

            with self.assertRaisesRegex(ValueError, "Missing evidence"):
                verify()
            (root / digest).write_text("incorrect")
            with self.assertRaisesRegex(ValueError, "Changed evidence"):
                verify()
            (root / digest).write_bytes(content)
            verify()
            with self.assertRaisesRegex(check.Historical, "protocol"):
                verify(protocol=1)
            with self.assertRaisesRegex(ValueError, "TickTick"):
                verify(ticktick="old")
            with self.assertRaisesRegex(ValueError, "review"):
                verify(gates={})
            with self.assertRaisesRegex(ValueError, "pin"):
                verify(taskovskyNet="old")
            (root / "README.md").write_text("link to tested candidate")
            git("add", "README.md")
            git("commit", "-qm", "Record test result")
            verify()
            (root / "Sources").mkdir()
            extra = root / "Sources/New.swift"
            extra.write_text("unreviewed")
            with self.assertRaisesRegex(ValueError, "Stale candidate"):
                verify()
            extra.unlink()
            code.write_text("different")
            with self.assertRaisesRegex(ValueError, "Stale candidate"):
                verify()

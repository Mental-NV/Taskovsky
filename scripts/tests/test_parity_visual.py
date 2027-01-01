"""Synthetic Mac plan, artifact and gate regressions. No account or service."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_parity as check
import parity_visual as visual


def plan():
    entry = dict(key="editor", state="editor", case="sample", phase="static",
                 **{"class": "direct"}, representative=True)
    return dict(id="TEST-01", owner="Mac QA", fixture="Two tasks", expected="No write",
                handler="Cancel", macRoute="Editor", locales=["en-US", "ru-RU"], states=[entry])


def store(folder, data):
    digest = hashlib.sha256(data).hexdigest()
    (folder / digest).write_bytes(data)
    return digest


def observation(area, different=0):
    return dict(compared=area, different=different, checks=dict.fromkeys(visual.CHECKS, True),
                controls=[dict(name="button", reference=[1, 1, 10, 10], candidate=[1, 1, 10, 10])],
                staticReason="Editor at rest")


def measured():
    states = visual.expand(plan())
    for state in states:
        state["runs"] = [observation(visual.grid(state)[3]) for _ in range(2)]
    return states


def qualify(states):
    return visual.check_states("TEST-01", dict.fromkeys(check.COLUMNS, "x"), {"sample"}, states)


class PlanTests(unittest.TestCase):
    def test_configuration_appearance_phase_and_required_matrix(self):
        template = plan()
        entry = template["states"][0]
        entry["extra"] = [dict(locale="en-US", appearance="dark", bounds=[1440, 900], scale=2)]
        template["states"].append(dict(entry, phase="midpoint", key="opening"))
        states = visual.expand(template)
        self.assertEqual(len({visual.configuration(s) for s in states}), 26)
        visual.check_states("TEST-01", {}, {"sample"}, states)
        full = measured()
        self.assertEqual(qualify(full)["direct"], 12)
        with self.assertRaisesRegex(ValueError, "matrix"):
            qualify(full[:1])
        full[-1].pop("runs")
        with self.assertRaisesRegex(ValueError, "missing required"):
            qualify(full)
        entry["runs"] = []
        with self.assertRaisesRegex(ValueError, "results"):
            visual.expand(template)

    def test_cross_scale_uses_logical_grid_and_preserves_both_native_runs(self):
        template = plan()
        template["states"][0]["extra"] = [dict(locale="en-US", appearance="light",
                                                bounds=[1440, 900], scale=2, referenceScale=1)]
        states = visual.expand(template)
        self.assertEqual(len(states), 13)
        self.assertEqual(visual.grid(states[-1])[3], 1440 * 900)
        self.assertEqual(visual.grid(states[1])[3], 1440 * 900 * 4)
        self.assertNotEqual(visual.configuration(states[1]), visual.configuration(states[-1]))

    def test_one_pixel_and_mask_union(self):
        states = measured()
        states[0]["runs"][1]["compared"] = 1
        with self.assertRaisesRegex(ValueError, "counts"):
            qualify(states)
        masks = [dict(kind="caret", reason="Blink", rect=[0, 0, 2, 5]),
                 dict(kind="clock", reason="Minute", rect=[1, 2, 2, 5])]
        state = dict(states[0], bounds=[10, 10], scale=1, masks=masks)
        self.assertEqual(visual.grid(state)[3], 83)
        for bad in (dict(kind="premium"), dict(rect=[9, 9, 1, 2]), dict(rect=[0, 0, 10, 10])):
            with self.assertRaises(ValueError):
                visual.grid(dict(state, masks=[dict(masks[0], **bad)]))

    def test_high_similarity_cannot_override_wrong_view_or_missing_checks(self):
        states = measured()
        run = states[1]["runs"][1]
        # Historical Mac-only List vs Timeline negative control.
        self.assertEqual(run["compared"], 5184000)
        run["different"] = 80114
        for key in visual.CHECKS:
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                run["checks"][key] = False
                qualify(states)
            run["checks"][key] = True
        del run["controls"]
        with self.assertRaisesRegex(ValueError, "geometry"):
            qualify(states)

    def test_transition_and_interaction_limits(self):
        states = measured()
        states[0]["phase"] = "midpoint"
        for run in states[0]["runs"]:
            run["timing"] = [1000, 1150]
            visual.check_interaction(run)
        for timing in ([1000, 1151], [200, 251], [-1, 0], [100, float("nan")]):
            with self.assertRaisesRegex(ValueError, "timing"):
                visual.check_interaction(dict(run, timing=timing))
        del run["timing"]
        with self.assertRaisesRegex(ValueError, "timing"):
            qualify(states)

    def test_unavailable_state_requires_observation_and_retry(self):
        state = dict(measured()[0], **{"class": "blocked"}, reason="Not observed", retry="Open picker")
        state.pop("runs")
        with self.assertRaisesRegex(ValueError, "blocked"):
            visual.check_states("TEST-01", {}, {"sample"}, [state])

    def test_pilot_requires_real_frames_for_each_locale_and_shift(self):
        pilot = plan()
        pilot["states"] = [dict(pilot["states"][0], key=key, case="task-date", state=key)
                           for key in ("before", "staged", "cancelled")]
        states = visual.expand(pilot)
        for s in states:
            s["runs"] = [observation(visual.grid(s)[3]) for _ in range(2)]
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            with self.assertRaisesRegex(ValueError, "shifted"):
                check.check_pilot("EXIT-01", states, {"shift": states[0]["runs"][0]["controls"][0]}, folder)
            check.check_pilot("EXIT-02", states, {}, folder)
            with self.assertRaisesRegex(ValueError, "pilot"):
                check.check_pilot("EXIT-02", [s for s in states if s["locale"] == "en-US"], {}, folder)

    def test_undeclared_config_or_reused_reset(self):
        state = measured()[0]
        with self.assertRaisesRegex(ValueError, "Undeclared"):
            visual.attach_runs([state], {"other": []}, None)
        with self.assertRaisesRegex(ValueError, "reset"):
            visual.attach_runs([state], {visual.configuration(state):
                                        [dict(run=r, reset="same") for r in ("first", "second")]}, None)

    @unittest.skipUnless(sys.platform == "darwin", "AppKit test")
    def test_real_control_shift_and_png_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            script = Path(__file__).with_name("shifted-control.swift")
            before, after = json.loads(subprocess.check_output(["swift", script, folder]))
            first, second = folder/"before.png", folder/"after.png"
            counts = json.loads(subprocess.check_output(["swift", check.ROOT/"scripts/compare-parity.swift",
                                                        first, second]))
            self.assertGreater(counts["different"], 0)
            self.assertLess(counts["different"], counts["compared"] * 0.02)
            run = observation(counts["compared"], counts["different"])
            run["controls"] = [dict(name="Cancel", reference=before, candidate=after)]
            with self.assertRaisesRegex(ValueError, "geometry"):
                visual.check_interaction(run)
            run.update(reference=store(folder, first.read_bytes()), candidate=store(folder, second.read_bytes()))
            state = dict(visual.expand(plan())[0], bounds=[480, 240], scale=1)
            runs = [dict(run, run=r, reset=store(folder, r.encode())) for r in ("one", "two")]
            pairs = visual.attach_runs([state], {visual.configuration(state): runs}, folder)
            self.assertEqual(len(pairs), 2)
            visual.replay(check.ROOT, pairs + [dict(pairs[0], compared=counts["compared"] - 3,
                                                masks=[[0, 0, 2, 1], [1, 0, 2, 1]])])
            with self.assertRaisesRegex(ValueError, "differences"):
                visual.replay(check.ROOT, [dict(pairs[0], different=0)])
            with self.assertRaisesRegex(ValueError, "bounds"):
                visual.replay(check.ROOT, [dict(pairs[0], width=481)])

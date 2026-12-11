#!/usr/bin/env python3
"""Unit tests for dev/eval/route_pace.py.

testdata/sv-12.01-testing-24 is cut from a real console run (SV 12.01, testing-24): its
step_back event and ride_valley_road up to the first wild battle's resume (the run's
watch_log lines, without the camera-turn lines, and the wire's submit and cancel lines).
testdata/hand_tulip2_164-171s.tsv is 7 s of the user's padbridge recording of the same
road, with the dash (LStick) at 169.9 s.
"""
from __future__ import annotations

import contextlib
import gzip
import io
import json
import math
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import route_pace  # noqa: E402

RUN = HERE / "testdata" / "sv-12.01-testing-24"
TSV = HERE / "testdata" / "hand_tulip2_164-171s.tsv"

STEP_BACK = (1797017380958, 1797017384392)
RIDE = (1797017384392, 1797017441404)
BATTLE = (1797017426145, 1797017439307)
# road_01, road_02 and road_03's holds; road_03's is cut by the cancel when the battle
# starts (the run's log says 912 ms into the hold).
RIDE_HOLDS_MS = 1985 + 977 + (112638.1 - 111727.6)


class BattleSpansTest(unittest.TestCase):
    def test_real_lines(self):
        log = route_pace.read_jsonl(RUN / "watch_log.jsonl")
        self.assertEqual(route_pace.battle_spans(log), [BATTLE])

    def test_unfinished_battle_ends_at_last_line(self):
        log = [{"line": "SV x: wild battle interrupted the walk; fighting.", "unix_ms": 10},
               {"line": "SV x: something", "unix_ms": 25}]
        self.assertEqual(route_pace.battle_spans(log), [(10, 25)])


class RunReportTest(unittest.TestCase):
    def setUp(self):
        self.report = route_pace.build_report(RUN, None, None)

    def test_events_and_unfinished(self):
        self.assertEqual([p.name for p in self.report.events], ["step_back", "ride_valley_road"])
        self.assertFalse(self.report.complete)
        self.assertEqual(self.report.events[0].wall_ms, STEP_BACK[1] - STEP_BACK[0])
        self.assertEqual(self.report.events[1].wall_ms, RIDE[1] - RIDE[0])

    def test_ride_battle_holds_moving(self):
        ride = self.report.events[1]
        self.assertEqual(ride.battles, 1)
        self.assertEqual(ride.battle_ms, BATTLE[1] - BATTLE[0])
        self.assertEqual(ride.holds, 3)
        self.assertAlmostEqual(ride.moving_ms, RIDE_HOLDS_MS, places=1)
        self.assertEqual(ride.dashes, 0)
        self.assertAlmostEqual(
            ride.stopped_ms, ride.wall_ms - ride.battle_ms - RIDE_HOLDS_MS, places=1)

    def test_reference_from_event(self):
        report = route_pace.build_report(
            RUN, {"reference_s": 20.0, "from_event": "ride_valley_road"}, None)
        self.assertEqual(report.compared.name, "from ride_valley_road")
        self.assertEqual(report.compared.wall_ms, RIDE[1] - RIDE[0])
        text = route_pace.markdown(report)
        self.assertIn("SLOW from ride_valley_road: 57.0 s against the hand run's 20.0 s: x2.85", text)

    def test_no_wire_leaves_motion_empty(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp) / "run"
            shutil.copytree(RUN, run)
            (run / "wire.jsonl").unlink()
            ride = route_pace.build_report(run, None, None).events[1]
        self.assertEqual((ride.holds, ride.moving_ms), (0, 0.0))
        self.assertEqual(ride.battle_ms, BATTLE[1] - BATTLE[0])

    def test_failed_run_says_so(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp) / "run"
            shutil.copytree(RUN, run)
            (run / "run.json").write_text('{"result": "fail"}', encoding="utf-8")
            text = route_pace.markdown(route_pace.build_report(run, None, None))
        self.assertTrue(text.startswith("12.01-ride-towards-alfornada (fail)"))

    def test_gzipped_wire(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = Path(tmp) / "run"
            shutil.copytree(RUN, run)
            with gzip.open(run / "wire.jsonl.gz", "wt", encoding="utf-8") as fh:
                fh.write((run / "wire.jsonl").read_text(encoding="utf-8"))
            (run / "wire.jsonl").unlink()
            ride = route_pace.build_report(run, None, None).events[1]
        self.assertAlmostEqual(ride.moving_ms, RIDE_HOLDS_MS, places=1)


class RouteTest(unittest.TestCase):
    def test_real_lines(self):
        log = route_pace.read_jsonl(RUN / "watch_log.jsonl")
        want = (math.dist((601, 898), (622, 914)) + math.dist((622, 914), (622, 928))
                + math.dist((622, 928), (616, 943)))
        self.assertEqual(set(route_pace.route_px(log)), {"ride_valley_road"})
        self.assertAlmostEqual(route_pace.route_px(log)["ride_valley_road"], want)

    def test_rejoin_and_resumed_legs_count_once(self):
        lines = ["SV e: a walk from (0.0, 0.0) -> (10.0, 0.0), heading 90.0, hold 1 ms.",
                 "SV e: a (line) walk from (3.0, 4.0) -> (5.0, 0.0), heading 90.0, hold 1 ms.",
                 "SV e: a walk from (5.0, 0.0) -> (10.0, 0.0), heading 90.0, hold 1 ms.",
                 "SV e: b walk from (10.0, 0.0) -> (10.0, 5.0), heading 180.0, hold 1 ms."]
        self.assertEqual(route_pace.route_px([{"line": x} for x in lines]), {"e": 15.0})

    def test_ideal_walk_at_dash_speed_other_events_as_run(self):
        report = route_pace.build_report(RUN, None, None)
        step_back, ride = report.events
        self.assertEqual(step_back.ideal_ms, step_back.wall_ms)
        log = route_pace.read_jsonl(RUN / "watch_log.jsonl")
        self.assertAlmostEqual(
            ride.ideal_ms, route_pace.route_px(log)["ride_valley_road"] / 20.0 * 1000)
        self.assertAlmostEqual(report.total.ideal_ms, step_back.ideal_ms + ride.ideal_ms)


class VerdictTest(unittest.TestCase):
    def test_target_is_one_and_a_half(self):
        self.assertEqual(route_pace.verdict(1.5), "PASS")
        self.assertEqual(route_pace.verdict(1.51), "SLOW")


class WireMotionTest(unittest.TestCase):
    def submit(self, t_ms, commands):
        return json.dumps({"dir": "in", "t_ms": t_ms, "msg": {
            "method": "submit", "params": {"batch_id": "b", "commands": commands}}})

    def test_batch_runs_in_order_and_dash(self):
        lines = [self.submit(0, [
            {"hold_ms": 50, "cooldown_ms": 50, "press": ["LStick"]},
            {"hold_ms": 1000, "cooldown_ms": 0, "press": [], "left_stick": [0.0, 1.0]},
            {"hold_ms": 500, "cooldown_ms": 0, "press": [], "left_stick": [0.05, 0.0]},
        ])]
        holds, dashes = route_pace.wire_motion(lines, 1000)
        self.assertEqual(holds, [(1100, 2100)])  # the 0.05 nudge is under the deadzone
        self.assertEqual(dashes, [1000])

    def test_cancel_drops_queued_holds(self):
        lines = [self.submit(0, [
            {"hold_ms": 1000, "press": [], "left_stick": [0.0, 1.0]},
            {"hold_ms": 1000, "press": [], "left_stick": [0.0, 1.0]},
        ]), json.dumps({"dir": "in", "t_ms": 400, "msg": {"method": "cancel", "params": {}}})]
        holds, _ = route_pace.wire_motion(lines, 0)
        self.assertEqual(holds, [(0, 400)])

    def test_join_holds_under_gap(self):
        self.assertEqual(route_pace.join_holds([(0, 100), (200, 300), (900, 1000)]),
                         [(0, 300), (900, 1000)])


class HandTsvTest(unittest.TestCase):
    def test_real_recording(self):
        with TSV.open(encoding="utf-8") as fh:
            hand = route_pace.tsv_pace(fh, 164000, 170000)
        self.assertEqual(hand.wall_ms, 6000)
        # stick held 164.002-165.252, 166.227-166.421 and 168.914 on (the window cuts it)
        self.assertEqual(hand.holds, 3)
        self.assertAlmostEqual(hand.moving_ms, (165252 - 164002) + 194 + 1086)
        self.assertEqual(hand.dashes, 1)  # LStick held over four rows counts once


class MainTest(unittest.TestCase):
    def test_reference_file_and_tsv_window(self):
        with tempfile.TemporaryDirectory() as tmp:
            ref = Path(tmp) / "pace_reference.json"
            ref.write_text(json.dumps({"checkpoints": {"12.01-ride-towards-alfornada": {
                "reference_s": 30.0, "from_event": "ride_valley_road",
                "window_ms": [164000, 170000]}}}), encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = route_pace.main([str(RUN), "--reference", str(ref), "--tsv", str(TSV)])
        self.assertEqual(code, 0)
        text = out.getvalue()
        self.assertIn("12.01-ride-towards-alfornada (unfinished run)", text)
        self.assertIn("| hand | 6.0 | 0.0 (0) | 3 | 2.5 | 3.5 | yes |", text)
        self.assertIn("| ride_valley_road | 57.0 | 13.2 (1) | 3 | 3.9 | 40.0 | no |", text)
        self.assertIn("x1.90 (x1.46 without battles), target x1.5", text)
        self.assertIn("from ride_valley_road: x", text)


if __name__ == "__main__":
    unittest.main()

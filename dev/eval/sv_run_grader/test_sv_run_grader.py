#!/usr/bin/env python3
"""Unit tests for dev/eval/sv_run_grader/grade.py, on synthetic frames and a synthetic run folder.

  python3 -m unittest discover -s dev/eval/sv_run_grader
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import grade  # noqa: E402


def texture(seed: int, w: int = 1000, h: int = 500) -> np.ndarray:
    rng = np.random.default_rng(seed)
    small = rng.integers(0, 255, (h // 8, w // 8), dtype=np.uint8)
    return cv2.resize(small, (w, h), interpolation=cv2.INTER_CUBIC)


def scene(seed: int, dx: int = 0) -> np.ndarray:
    """A WORK_W x WORK_H BGR frame cut from a wide texture, shifted dx px."""
    big = texture(seed)
    g = big[50:50 + grade.WORK_H, 100 + dx:100 + dx + grade.WORK_W]
    return cv2.cvtColor(g, cv2.COLOR_GRAY2BGR)


class GroundMotion(unittest.TestCase):
    def test_shift_is_measured(self):
        a, b = grade.gray(scene(1)), grade.gray(scene(1, dx=20))
        self.assertAlmostEqual(grade.ground_motion(a, b), 20, delta=2)

    def test_still_is_near_zero(self):
        a = grade.gray(scene(1))
        self.assertLess(grade.ground_motion(a, a.copy()), 1)

    def test_flat_lawn_says_nothing(self):
        flat = np.full((grade.WORK_H, grade.WORK_W), 120, np.uint8)
        self.assertIsNone(grade.ground_motion(flat, flat))


class StillSpans(unittest.TestCase):
    def times(self, n):
        return [i * 100.0 for i in range(n)]

    def test_short_stall_mid_walk_is_not_a_wedge(self):
        motion = [30.0] * 10 + [2.0] * 10 + [30.0] * 20  # still 1 s windows for 1 s: 2 s
        self.assertEqual(grade.still_spans(self.times(40), motion), [])

    def test_long_stall_mid_walk_is_a_wedge(self):
        motion = [30.0] * 10 + [2.0] * 20 + [30.0] * 20
        spans = grade.still_spans(self.times(50), motion)
        self.assertEqual(len(spans), 1)
        self.assertGreaterEqual(spans[0][1] - spans[0][0], grade.WEDGE_MIN_S * 1000)

    def test_stall_at_the_end_needs_only_one_second(self):
        motion = [30.0] * 20 + [2.0] * 3
        self.assertEqual(len(grade.still_spans(self.times(23), motion)), 1)

    def test_unknown_window_breaks_a_span(self):
        motion = [2.0] * 12 + [None] + [2.0] * 12 + [30.0] * 20
        self.assertEqual(grade.still_spans(self.times(45), motion), [])


class LegEnd(unittest.TestCase):
    def test_yaw_sign_and_scale(self):
        # Content moving left 330 px at 640 wide: the camera turned about 35 degrees right.
        self.assertAlmostEqual(grade.px_to_deg(-330), 35.3, delta=0.2)
        self.assertAlmostEqual(grade.px_to_deg(0), 0.0)

    def test_same_place_matches_and_other_place_does_not(self):
        a = grade.gray(scene(3))
        n_same, pa, pb = grade.orb_match(a, grade.gray(scene(3, dx=30)))
        n_other, _, _ = grade.orb_match(a, grade.gray(scene(4)))
        self.assertGreaterEqual(n_same, grade.MIN_INLIERS)
        self.assertLess(n_other, grade.MIN_INLIERS)
        self.assertAlmostEqual(float(np.median(pb[:, 0] - pa[:, 0])), -30, delta=2)

    def test_fall_frame(self):
        black = np.zeros((grade.WORK_H, grade.WORK_W, 3), np.uint8)
        self.assertFalse(grade.is_fall_frame(black))
        text = black.copy()
        cv2.putText(text, "You fell", (60, 280), cv2.FONT_HERSHEY_SIMPLEX, 1.0, (255, 255, 255), 2)
        self.assertTrue(grade.is_fall_frame(text))
        self.assertFalse(grade.is_fall_frame(scene(5)))


class GradeRun(unittest.TestCase):
    """A run of one walk event: 3 s of running, then 2 s against a wall."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.run = root / "run"
        frames = self.run / "frames"
        frames.mkdir(parents=True)
        pad = root / "padbridge"
        (pad / "drive").mkdir(parents=True)
        t0 = 1_000_000
        rows = []
        for i in range(50):
            dx = min(i, 30) * 8  # moves 80 px a second, then stands still
            name = f"{i:06d}.jpg"
            cv2.imwrite(str(frames / name), cv2.resize(scene(7, dx=dx // 3), (1920, 1080)))
            rows.append({"file": name, "unix_ms": t0 + i * 100, "step": "walk_on"})
        cv2.imwrite(str(pad / "drive" / "ref.jpg"), cv2.resize(scene(7, dx=10), (1920, 1080)))
        (frames / "index.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rows))
        end = t0 + 49 * 100
        (self.run / "watch_plan.json").write_text(json.dumps(
            {"checkpoint": "t", "events": [{"id": "walk_on", "started_ms": t0, "ended_ms": end}]}))
        log = [{"line": "SV walk_on: Pokémon dodging: turning 20 deg (0.1 s off the line), 1 ms left.",
                "unix_ms": t0 + 500},
               {"line": "SV walk_on: Pokémon dodging: a Pokémon noticed us, running", "unix_ms": t0 + 900}]
        (self.run / "watch_log.jsonl").write_text("".join(json.dumps(r) + "\n" for r in log))
        self.plan = root / "t.plan.json"
        self.plan.write_text(json.dumps({"checkpoint": {"id": "t", "events": [
            {"id": "walk_on", "kind": "walk", "args": {"timed_sticks": [[0.0, 1.0, 0.0, 0.0, 5000]]}}]}}))
        self.old_env = os.environ.get("GAMEPILOT_PADBRIDGE_DIR")
        os.environ["GAMEPILOT_PADBRIDGE_DIR"] = str(pad)

    def tearDown(self):
        if self.old_env is None:
            os.environ.pop("GAMEPILOT_PADBRIDGE_DIR", None)
        else:
            os.environ["GAMEPILOT_PADBRIDGE_DIR"] = self.old_env
        self.tmp.cleanup()

    def test_counts_wedge_and_leg_end(self):
        waypoints = {"steps": {"walk_on": {"reference": "drive/ref.jpg", "yaw_offset_deg": 0}}}
        _, grades = grade.grade_run(self.run, self.plan, waypoints)
        g = grades[0]
        self.assertEqual((g.turns, g.noticed, g.battles), (1, 1, 0))
        self.assertEqual(len(g.wedges), 1)
        self.assertGreaterEqual(g.leg_end.inliers, grade.MIN_INLIERS)
        self.assertFalse(g.leg_end.passed)  # at the waypoint, but wedged
        self.assertIn("wedged", g.leg_end.why)
        self.assertEqual(grade.verdict(grades), "FAIL")
        sheet = Path(self.tmp.name) / "sheet.jpg"
        self.assertTrue(grade.write_sheet(sheet, grades))
        self.assertLessEqual(cv2.imread(str(sheet)).shape[1], grade.SHEET_WIDTH)


if __name__ == "__main__":
    unittest.main()

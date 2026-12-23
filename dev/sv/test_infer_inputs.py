#!/usr/bin/env python3
"""Tests for camera_motion.py, camera_response.py, infer_inputs.py and score_inputs.py on
synthetic scenes. Run: python3 dev/sv/test_infer_inputs.py"""

import math
import os
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import camera_motion as cm
import camera_response as cr
import frame_matches as fm
import infer_inputs as ii
import score_inputs as si
import video_odometry as vo


def scene(rng, n=1500):
    """Points on the ground and on far rocks around the player at the origin, y down."""
    ground = np.column_stack([rng.uniform(-12, 12, n), np.full(n, 0.35), rng.uniform(-4, 25, n)])
    a, far = rng.uniform(-math.pi, math.pi, n), rng.uniform(15, 60, n)
    rocks = np.column_stack([far * np.sin(a), rng.uniform(-12, 0.3, n), far * np.cos(a)])
    return np.vstack([ground, rocks])


def look(points, yaw, tilt, player):
    """Pixels of a camera one unit from the player it faces."""
    rot = cm.yaw_matrix(yaw) @ cm.tilt_matrix(tilt)
    eye = np.asarray(player, float) - rot @ np.array([0.0, 0.0, 1.0])
    p = (points - eye) @ rot
    ok = p[:, 2] > 0.2
    z = np.where(ok, p[:, 2], 1.0)
    uv = np.column_stack([vo.F_PX * p[:, 0] / z + vo.CX, vo.F_PX * p[:, 1] / z + vo.CY])
    ok &= (np.abs(uv[:, 0] - vo.CX) < 310) & (np.abs(uv[:, 1] - vo.CY) < 170)
    return uv, ok


def matches(rng, points, pose1, pose2, wrong=0.15, noise=0.2):
    (p1, ok1), (p2, ok2) = look(points, *pose1), look(points, *pose2)
    m = np.hstack([p1, p2])[ok1 & ok2] + rng.normal(0, noise, (int((ok1 & ok2).sum()), 4))
    bad = rng.random(len(m)) < wrong
    m[bad, 2:] = np.column_stack([rng.uniform(10, 630, bad.sum()), rng.uniform(10, 350, bad.sum())])
    return m.astype(np.float32)


class PairMotionTest(unittest.TestCase):
    def setUp(self):
        self.rng = np.random.default_rng(3)
        self.points = scene(self.rng, 9000)

    def test_turn_around_player_with_pitched_camera(self):
        for tilt in (10.0, 25.0, 40.0):
            for yaw in (-20.0, 8.0):
                m = matches(self.rng, self.points, (0, tilt, (0, 0, 0)), (yaw, tilt, (0, 0, 0)))
                got = cm.solve_pair(m, 20.0, 0.25)
                # Little ground is in view at 40 degrees down, so the fit is looser there.
                self.assertAlmostEqual(got.yaw, yaw, delta=1.0 if tilt > 30 else 0.6, msg=f"tilt {tilt}")
                self.assertAlmostEqual(got.tilt2 - got.tilt1, 0.0, delta=0.6)

    def test_pure_rotation_fit_reads_that_turn_short(self):
        m = matches(self.rng, self.points, (0, 25, (0, 0, 0)), (20, 25, (0, 0, 0)), wrong=0.0)
        a, b = vo.pixels_to_unit_rays(m[:, :2]), vo.pixels_to_unit_rays(m[:, 2:])
        yaw, _ = vo.rotation_to_yaw_pitch_deg(vo.kabsch_rotation(a, b))
        self.assertLess(abs(yaw), 18.0)
        self.assertAlmostEqual(cm.solve_pair(m, 20.0, 0.25).yaw, 20.0, delta=0.6)

    def test_yaw_and_tilt_while_running(self):
        m = matches(self.rng, self.points, (0, 20, (0, 0, 0)), (10, 14, (0.05, 0, 0.3)))
        got = cm.solve_pair(m, 20.0, 0.25)
        self.assertAlmostEqual(got.yaw, 10.0, delta=0.8)
        self.assertAlmostEqual(got.tilt2 - got.tilt1, -6.0, delta=0.8)

    def test_running_ahead_is_no_turn(self):
        m = matches(self.rng, self.points, (0, 20, (0, 0, 0)), (0, 20, (0, 0, 0.3)))
        got = cm.solve_pair(m, 20.0, 0.25)
        self.assertEqual(got.yaw, 0.0)
        self.assertGreater(got.travel[2], 0.95)

    def test_small_walk_to_the_side_is_not_pulled_ahead(self):
        for step in (0.1, 0.25):
            for heading in (30.0, -60.0, 150.0):
                h = math.radians(heading)
                to = (step * math.sin(h), 0, step * math.cos(h))
                m = matches(self.rng, self.points, (0, 20, (0, 0, 0)), (0, 20, to))
                t = cm.solve_pair(m, 20.0, 0.25).travel
                off = vo.wrap_deg(math.degrees(math.atan2(t[0], t[2])) - heading)
                self.assertLess(abs(off), 6.0, msg=f"step {step} heading {heading}")

    def test_too_few_matches(self):
        self.assertIsNone(cm.solve_pair(np.zeros((5, 4), np.float32), 20.0, 0.25))

    def test_near_ground_is_dropped_only_over_long_gaps(self):
        m = np.zeros((100, 4), np.float32)
        m[:60, 1], m[60:, 1] = 100, 300
        self.assertEqual(len(cm.steady_matches(m, 0.25)), 100)
        self.assertEqual(len(cm.steady_matches(m, 0.5)), 60)


class CameraResponseTest(unittest.TestCase):
    def test_rates_invert(self):
        for x in (-1.0, -0.4, 0.1, 0.75):
            self.assertAlmostEqual(float(cr.right_x_for(cr.yaw_rate(x))), x, places=6)
            self.assertAlmostEqual(float(cr.right_y_for(cr.tilt_rate(x, 30.0), 30.0)), x, places=6)

    def test_tilt_stops_near_its_limit(self):
        n = 400
        _, tilt = cr.camera_path(np.full(n, 0.01), np.zeros(n), np.full(n, -1.0), 20.0)
        self.assertEqual(tilt[-1], cr.MAX_TILT_DEG)


def drive(rng, points, poses, dt):
    """Match data as frame_matches.extract makes it, for camera poses one step apart."""
    pairs, pts = [], []
    long_gap = max(1, round(fm.LONG_GAP_S / dt))
    for j in range(len(poses)):
        for gap in sorted({1, long_gap}):
            if j - gap >= 0:
                pairs.append((j - gap, j))
                pts.append(matches(rng, points, poses[j - gap], poses[j]))
    n = [len(p) for p in pts]
    return {"t": np.arange(len(poses)) * dt, "play": np.ones(len(poses), bool), "pairs": np.array(pairs),
            "start": np.concatenate([[0], np.cumsum(n)]), "pts": np.vstack(pts)}


class InferTest(unittest.TestCase):
    def make(self):
        rng = np.random.default_rng(5)
        dt, yaw, player, poses = 0.2, 0.0, np.zeros(3), []
        for k in range(25):
            poses.append((yaw, 20.0, player.copy()))
            if 12 <= k < 15:
                yaw += 10.0
            if k >= 5:  # runs 30 degrees left of where the camera looks
                h = math.radians(yaw - 30.0)
                player += ii.RUN_SPEED * dt * np.array([math.sin(h), 0.0, math.cos(h)])
        return drive(rng, scene(rng, 6000), poses, dt)

    def test_sticks_of_a_run_with_a_turn(self):
        got = ii.infer(self.make())
        moving = np.hypot(got.left_x, got.left_y) > 0.3
        self.assertFalse(moving[:4].any())
        self.assertTrue(moving[6:].all())
        angle = np.degrees(np.arctan2(got.left_x, got.left_y))
        self.assertLess(float(np.median(np.abs(angle[6:11] + 30.0))), 4.0)
        self.assertAlmostEqual(float(got.yaw[-1] - got.yaw[0]), 30.0, delta=2.0)
        turning = got.right_x > 0.2
        self.assertEqual(list(np.flatnonzero(turning)), [12, 13, 14])

    def test_unreadable_steps_are_unknown_not_filled(self):
        data = self.make()
        bad = np.flatnonzero((data["pairs"][:, 0] < 13) & (data["pairs"][:, 1] >= 13))
        rng = np.random.default_rng(1)
        for k in bad:
            a, b = data["start"][k], data["start"][k + 1]
            data["pts"][a:b] = rng.uniform(10, 340, (b - a, 4))
        got = ii.infer(data)
        self.assertTrue(math.isnan(got.right_x[12]))
        self.assertLess(got.right_confidence[12], ii.LOW_CONFIDENCE)
        span = [s for s in ii.segments(got) if s["stick"] == "right" and s["state"] == "unknown"]
        self.assertEqual(len(span), 1)
        self.assertTrue(span[0]["low_confidence"])
        self.assertIsNone(span[0]["x"])

    def test_segments_cover_every_step_once(self):
        got = ii.infer(self.make())
        for stick in ("left", "right"):
            segs = [s for s in ii.segments(got) if s["stick"] == stick]
            self.assertAlmostEqual(segs[0]["start_s"], got.start[0], places=2)
            self.assertAlmostEqual(segs[-1]["end_s"], got.end[-1], places=2)
            for a, b in zip(segs, segs[1:]):
                self.assertEqual(a["end_s"], b["start_s"])


class ScoreTest(unittest.TestCase):
    def sticks(self, n=1000):
        s = np.zeros((n, 4))
        s[100:, 1] = 1.0
        s[300:350, 2] = 1.0
        return s

    def test_same_inputs_have_no_gap(self):
        a, b = si.Track(self.sticks()), si.Track(self.sticks())
        for x in si.batch_gap(a, b, 0, 900, 20.0):
            self.assertAlmostEqual(x, 0.0)

    def test_gap_axes_follow_the_true_heading(self):
        true, late = self.sticks(), self.sticks()
        late[800:, 1] = 0.0  # stops one second before the batch ends
        ahead, right, yaw, _ = si.batch_gap(si.Track(true), si.Track(late), 0, 900, 20.0)
        self.assertAlmostEqual(ahead, -1.0, places=2)
        self.assertAlmostEqual(right, 0.0, places=2)
        self.assertAlmostEqual(yaw, 0.0, places=6)

    def test_missed_turn_counts_against_recall(self):
        true = np.zeros(1000)
        true[300:350] = 0.8
        play = np.ones(1000, bool)
        self.assertEqual(si.score_turns(true, true, play, 5.0)["recall"], 1.0)
        missed = si.score_turns(true, np.zeros(1000), play, 5.0)
        self.assertEqual((missed["recall"], missed["error_deg"][0]), (0.0, 40.0))

    def test_batches_stop_at_gaps_in_gameplay(self):
        play = np.ones(1000, bool)
        play[500:550] = False
        for a, b in si.batches(si.Track(self.sticks()), play):
            self.assertTrue(play[a:b].all())


class RecordingFramesTest(unittest.TestCase):
    def test_leftover_frames_of_another_recording_are_dropped(self):
        with tempfile.TemporaryDirectory() as d:
            for ms in range(0, 10000, 500):
                open(os.path.join(d, f"{ms}.jpg"), "w").close()
            now = os.stat(os.path.join(d, "0.jpg"))
            born = getattr(now, "st_birthtime", now.st_mtime)
            tsv = os.path.join(d, "x.tsv")
            with open(tsv, "w", encoding="utf-8") as fh:
                fh.write(f"# t_ms\tleft_x (unix start {int(born * 1000)})\n")
            kept, dropped = fm.recording_frames(d, tsv)
            # Every file was made now, so only the first two seconds fit: too few to judge by.
            self.assertEqual((len(kept), dropped), (20, 0))
            for ms in range(100, 1900, 100):
                open(os.path.join(d, f"{ms}.jpg"), "w").close()
            kept, dropped = fm.recording_frames(d, tsv)
            self.assertTrue(all(t < 2.1 for t, _ in kept))
            self.assertGreater(dropped, 0)


if __name__ == "__main__":
    unittest.main()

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
import console_run_inputs as cri
import frame_matches as fm
import infer_inputs as ii
import scene_points as sp
import scene_track as st
import score_inputs as si
import video_odometry as vo


def scene(rng, n=1500):
    """Points on the ground and on far rocks around the player at the origin, y down."""
    ground = np.column_stack([rng.uniform(-12, 12, n), np.full(n, 0.35), rng.uniform(-4, 25, n)])
    a, far = rng.uniform(-math.pi, math.pi, n), rng.uniform(15, 60, n)
    rocks = np.column_stack([far * np.sin(a), rng.uniform(-12, 0.3, n), far * np.cos(a)])
    return np.vstack([ground, rocks])


def far_rocks(rng, n=6000):
    """Only the far part of a scene, as where dark grass gives no matches near the player."""
    a, far = rng.uniform(-math.pi, math.pi, n), rng.uniform(8, 60, n)
    return np.column_stack([far * np.sin(a), rng.uniform(-12, 0.3, n), far * np.cos(a)])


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
        self.assertAlmostEqual(got.yaw, 0.0, delta=0.05)
        self.assertGreater(got.travel[2], 0.95)

    def test_slow_turn_while_running_ahead_is_not_a_side_run(self):
        for yaw in (2.0, -2.0):
            m = matches(self.rng, far_rocks(self.rng), (0, 10, (0, 0, 0)), (yaw, 10, (0, 0, 0.25)))
            got = cm.solve_pair(m, 10.0, 0.2)
            self.assertAlmostEqual(got.yaw, yaw, delta=0.3)
            self.assertLess(abs(math.degrees(math.atan2(got.travel[0], got.travel[2]))), 25.0)

    def test_side_run_without_a_turn_is_not_a_slow_turn(self):
        for side in (0.25, -0.25):
            m = matches(self.rng, far_rocks(self.rng), (0, 10, (0, 0, 0)), (0, 10, (side, 0, 0)))
            got = cm.solve_pair(m, 10.0, 0.2)
            self.assertAlmostEqual(got.yaw, 0.0, delta=0.5)
            self.assertGreater(got.travel[0] * math.copysign(1.0, side), 0.8)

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

    def test_diagonal_push_shares_one_full_push(self):
        n = 100
        dt, one, none = np.full(n, 0.01), np.ones(n), np.zeros(n)
        aside, _ = cr.camera_path(dt, one, none, 0.0)
        left, _ = cr.camera_path(dt, -one, none, 0.0)
        corner, _ = cr.camera_path(dt, one, one, 0.0)
        # Full circles timed on the console, with no focal length involved: 88 degrees per second.
        self.assertAlmostEqual(aside[-1], 88.0, delta=2.0)
        self.assertAlmostEqual(left[-1], -aside[-1])
        self.assertAlmostEqual(corner[-1], aside[-1] / math.sqrt(2.0))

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


# The camera of these scenes is one unit from the player; a run covers this many in a second.
UNITS_PER_S = 1.0 / sp.rig(20.0)[0]


class InferTest(unittest.TestCase):
    def make(self, off_ahead=-30.0, turn=(12, 15, 10.0), points=None, speed=UNITS_PER_S):
        rng = np.random.default_rng(5)
        dt, yaw, player, poses = 0.2, 0.0, np.zeros(3), []
        for k in range(25):
            poses.append((yaw, 20.0, player.copy()))
            if turn[0] <= k < turn[1]:
                yaw += turn[2]
            if k >= 5:
                h = math.radians(yaw + off_ahead)
                player += speed * dt * np.array([math.sin(h), 0.0, math.cos(h)])
        return drive(rng, scene(rng, 6000) if points is None else points, poses, dt)

    def test_sticks_of_a_run_with_a_turn(self):
        for off_ahead in (-30.0, 30.0):  # away from the turn, and to the turn's own side
            got = ii.infer(self.make(off_ahead))
            moving = np.hypot(got.left_x, got.left_y) > 0.3
            self.assertFalse(moving[:4].any())
            self.assertTrue(moving[6:].all())
            angle = np.degrees(np.arctan2(got.left_x, got.left_y))
            self.assertLess(float(np.median(np.abs(angle[6:11] - off_ahead))), 4.0)
            self.assertLess(float(np.median(np.abs(angle[12:] - off_ahead))), 8.0)
            self.assertAlmostEqual(float(got.yaw[-1] - got.yaw[0]), 30.0, delta=2.0)
            turning = got.right_x > 0.2
            self.assertEqual(list(np.flatnonzero(turning)), [12, 13, 14])

    def test_no_confident_side_run_in_a_slow_turn(self):
        got = ii.infer(self.make(0.0, (8, 20, 2.0), far_rocks(np.random.default_rng(2))))
        angle = np.abs(np.degrees(np.arctan2(got.left_x, got.left_y)))
        sure = got.left_confidence >= ii.LOW_CONFIDENCE
        self.assertGreater(int(sure[8:20].sum()), 6)
        self.assertLess(float(angle[8:20][sure[8:20]].max()), 40.0)

    def test_side_run_over_far_ground_still_reads_as_one(self):
        # Slower than a run in these units. At UNITS_PER_S one half-sure step of this scene reads
        # 72 degrees off: far ground alone does not always tell a side run.
        got = ii.infer(self.make(90.0, (0, 0, 0.0), far_rocks(np.random.default_rng(2)), speed=1.28))
        angle = np.degrees(np.arctan2(got.left_x, got.left_y))[7:]
        sure = got.left_confidence[7:] >= ii.LOW_CONFIDENCE
        self.assertGreater(float(sure.mean()), 0.5)  # far ground alone leaves some doubt
        self.assertLess(float(np.abs(angle[sure] - 90.0).max()), 25.0)

    def test_rocking_against_a_wall_is_no_confident_walk(self):
        rng, dt, player, poses = np.random.default_rng(5), 0.2, np.zeros(3), []
        for k in range(30):
            rock = 0.05 * (-1) ** k if k >= 12 else 0.0
            poses.append((0.0, 20.0, player + np.array([0.0, 0.0, rock])))
            if k < 12:
                player = player + np.array([0.0, 0.0, UNITS_PER_S * dt])
        got = ii.infer(drive(rng, scene(rng, 6000), poses, dt))
        moving = np.hypot(got.left_x, got.left_y) > 0.3
        sure = got.left_confidence >= ii.LOW_CONFIDENCE
        self.assertTrue((moving & sure)[2:9].all())
        self.assertFalse((moving & sure)[15:27].any())

    def test_maps_replace_the_pairs_only_where_known(self):
        data = self.make(0.0, (0, 0, 0.0))
        t, n = data["t"], len(data["t"]) - 1
        known = np.arange(n) >= 14
        side = math.radians(20.0)
        track = st.MapTrack(t[:-1], t[1:], np.zeros(n), np.full(n, 20.0), np.full(n, 20.0),
                            np.full(n, math.sin(side)), np.full(n, math.cos(side)), known)
        got = ii.infer(data, track)
        angle = np.degrees(np.arctan2(got.left_x, got.left_y))
        self.assertLess(float(np.abs(angle[7:11]).max()), 4.0)
        self.assertLess(float(np.abs(angle[15:] - 20.0).max()), 0.1)
        half = track._replace(right=np.zeros(n), ahead=np.full(n, 0.5))  # no speed a full stick gives
        got = ii.infer(data, half)
        self.assertTrue((np.hypot(got.left_x, got.left_y)[7:] > 0.9).all())

    def test_a_tilt_never_slows_the_turn(self):
        rng, dt, poses = np.random.default_rng(5), 0.2, []
        for k in range(8):
            on = min(max(k - 2, 0), 3)
            poses.append((16.0 * on, 14.0 + 9.0 * on, np.zeros(3)))
        got = ii.infer(drive(rng, scene(rng, 6000), poses, dt))
        self.assertLessEqual(float(np.hypot(got.right_x, got.right_y).max()), 1.0 + 1e-9)
        x, _ = cr.counted_push(got.right_x, got.right_y)
        self.assertAlmostEqual(float(cr.yaw_rate(x).sum() * dt), 48.0, delta=2.0)

    def test_directions_the_game_cannot_walk_in(self):
        a = np.radians([0.0, 2.0, 5.0, -5.0, 10.0, 88.0, 178.0])
        x, y = ii.pushable(np.sin(a), np.cos(a))
        got = np.degrees(np.arctan2(x, y))
        for have, want in zip(got[[0, 1, 4, 5, 6]], (0.0, 0.0, 10.0, 90.0, 180.0)):
            self.assertAlmostEqual(float(have), want, places=5)
        for have, sign in zip(got[2:4], (1, -1)):
            self.assertTrue(6.0 < sign * have < 7.0)
        self.assertTrue((ii.pushable(np.zeros(2), np.zeros(2))[0] == 0).all())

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


def straight_map(times, speed=1.0, tilt=14.0):
    back, up = sp.rig(tilt)
    cams = np.array([[0.0, math.radians(tilt), 0.0, -up, speed * t - back] for t in times])
    none = np.zeros((0, 3))
    return sp.Scene(times, cams, none, none, none, none, none, 0, 0.0, 0.0, 0.1)


class SceneTrackTest(unittest.TestCase):
    times = np.arange(11) * 0.2

    def test_agreeing_maps_are_known(self):
        got = st.join_maps(self.times, [straight_map(self.times), straight_map(self.times[3:])])
        self.assertEqual(list(got.known), [False] * 3 + [True] * 7)
        np.testing.assert_allclose(got.ahead[got.known], 1.0, atol=1e-9)
        np.testing.assert_allclose(got.right[got.known], 0.0, atol=1e-9)

    def test_disagreeing_maps_are_not(self):
        for other in (straight_map(self.times, speed=0.5), straight_map(self.times, tilt=24.0)):
            self.assertFalse(st.join_maps(self.times, [straight_map(self.times), other]).known.any())


class ScoreTest(unittest.TestCase):
    def test_small_side_push_is_none(self):
        x, y = cr.counted_walk([0.09, 0.14, -0.10], [1.0, 1.0, 1.0])
        self.assertEqual(list(x), [0.0, 0.14, 0.0])
        self.assertEqual(list(y), [1.0, 1.0, 1.0])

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


    def test_corner_of_a_square_stick_runs_no_faster(self):
        sticks = np.zeros((100, 4))
        sticks[:, :2] = 1.0
        x, y, _, _ = si.Track(sticks).walk(0, 100, 0.0)
        self.assertAlmostEqual(math.hypot(x, y), 1.0)

    def test_square_and_round_corner_turn_the_camera_alike(self):
        square, circle = np.zeros((100, 4)), np.zeros((100, 4))
        square[:, 2:], circle[:, 2:] = 1.0, math.sqrt(0.5)
        for a, b in zip(si.Track(square).walk(0, 100, 0.0), si.Track(circle).walk(0, 100, 0.0)):
            self.assertAlmostEqual(a, b)
        self.assertAlmostEqual(si.Track(square).rx[0], math.sqrt(0.5))

    def test_drift_windows_never_cross_a_gap_in_gameplay(self):
        n = 12000
        sticks = np.zeros((n, 4))
        sticks[:, 1] = 1.0
        sticks[1000:1500, 1] = 0.0
        play = np.ones(n, bool)
        play[8000:8010] = False
        true = si.Track(sticks)
        spans = si.walk_windows(true, play, 30.0)
        self.assertTrue(spans)
        for a, b in spans:
            self.assertTrue(play[a:b].all())
            self.assertEqual(int(true.moving[a:b].sum()), 3000)
        self.assertEqual(len(si.walk_windows(true, play, 80.0)), 0)

    def test_drift_grows_with_a_steady_error_and_keeps_its_sign(self):
        true = np.zeros((7000, 4))
        true[:, 1] = 1.0
        read = true.copy()
        read[::10, 1] = 0.0  # a tenth of the walking is missed
        play = np.ones(7000, bool)
        got = si.score_drift(si.Track(true), si.Track(read), play, np.zeros(7000))
        self.assertAlmostEqual(got["30s"]["signed"]["ahead_s"][1], -3.0, places=1)
        self.assertAlmostEqual(got["60s"]["signed"]["ahead_s"][1], -6.0, places=1)
        self.assertEqual(got["30s"]["without_overlap"], 2)

    def test_side_runs_count_only_steps_where_the_player_moved(self):
        n = 10
        start = np.arange(n, dtype=float)
        left_x, left_y = np.zeros(n), np.ones(n)
        left_x[5:7], left_y[5:7] = 1.0, 0.0  # two false side runs, one of them not confident
        sure = np.ones(n)
        sure[6] = 0.1
        zero = np.zeros(n)
        inputs = ii.Inputs(start, start + 1, left_x, left_y, zero, zero, sure, np.ones(n), np.ones(n, bool), zero, zero)
        got = si.score_side_runs(inputs, si.Track(self.sticks()), 0.0)
        self.assertEqual((got["confident_moving"], got["confident_wrong"]), (8, 1))
        self.assertEqual((got["moving"], got["wrong"], got["flagged"]), (9, 2, 1))


class ConsoleRunTest(unittest.TestCase):
    ahead = {"left_stick": [0.0, 1.0], "hold_ms": 500, "cooldown_ms": 100}

    def spans(self, *messages):
        return [(h.start, h.end, h.sticks[1]) for h in cri.holds(messages)]

    def test_batches_queue_and_let_go(self):
        got = self.spans((1000, "submit", {"commands": [self.ahead, {"wait_ms": 200}, self.ahead]}),
                         (1100, "submit", {"commands": [self.ahead]}))
        self.assertEqual(got, [(1000, 1500, 1.0), (1800, 2300, 1.0), (2400, 2900, 1.0)])

    def test_cancel_cuts_and_starts_the_next(self):
        back = {"left_stick": [0.0, -1.0], "hold_ms": 300}
        got = self.spans((1000, "submit", {"commands": [self.ahead, self.ahead]}),
                         (1200, "cancel", {"then": {"commands": [back]}}))
        self.assertEqual(got, [(1000, 1200, 1.0), (1200, 1500, -1.0)])

    def test_rows_rest_between_holds(self):
        table = cri.rows(cri.holds([(0, "submit", {"commands": [self.ahead, self.ahead]})]))
        self.assertEqual([(t, s[1]) for t, s, _ in table], [(0, 1.0), (500, 0.0), (600, 1.0), (1100, 0.0)])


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

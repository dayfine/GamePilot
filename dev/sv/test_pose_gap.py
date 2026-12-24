#!/usr/bin/env python3
"""Tests for scene_points.py, recordings.py and pose_gap.py on synthetic scenes.
Run: python3 dev/sv/test_pose_gap.py"""

import json
import math
import os
import sys
import tempfile
import unittest

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pose_gap as pg
import recordings as rc
import scene_points as sp
import video_odometry as vo

EYE_ABOVE_GROUND = 0.72  # at 14 degrees down


class World:
    """Ground and rocks whose points each have a look of their own."""

    def __init__(self, seed=5, n=1200):
        self.rng = rng = np.random.default_rng(seed)
        ground = np.column_stack([rng.uniform(-7, 7, n), np.full(n, EYE_ABOVE_GROUND), rng.uniform(-1, 16, n)])
        rocks = np.column_stack([rng.uniform(-14, 14, n), rng.uniform(-5, 0.7, n), rng.uniform(5, 30, n)])
        self.points = np.vstack([ground, rocks])
        self.des = self.looks(2 * n)

    def looks(self, n):
        d = np.abs(self.rng.normal(0, 1, (n, 128)))
        return (512 * d / np.linalg.norm(d, axis=1, keepdims=True)).astype(np.float32)

    def frame(self, cam, wrong=0.2, noise=0.4, points=None):
        points = self.points if points is None else points
        uv, z = sp.project(cam, points)
        k = np.flatnonzero((z > 0.4) & (np.abs(uv[:, 0] - vo.CX) < 315) & (np.abs(uv[:, 1] - vo.CY) < 175))
        k = self.rng.permutation(k)[:450]
        des = self.des[k] + self.rng.normal(0, 8, (len(k), 128)).astype(np.float32)
        bad = self.rng.random(len(k)) < wrong
        des[bad] = self.looks(int(bad.sum()))
        return sp.Features(uv[k] + self.rng.normal(0, noise, (len(k), 2)), des)


def camera(ahead=0.0, right=0.0, up=0.0, turn=0.0, tilt=14.0):
    """The camera of a player at a place, seen from the player at the origin."""
    back, high = sp.rig(tilt)
    a = math.radians(turn)
    eye = np.array([right - back * math.sin(a), -up - high, ahead - back * math.cos(a)])
    return np.concatenate([[a, math.radians(tilt)], eye])


class FakeVideo:
    """A recording of one scene, whatever window is asked for."""

    def __init__(self, scene):
        self._scene = scene

    def scene(self, frame, before_s=2.0, after_s=2.0):
        return self._scene


def run_past(world, tilt, turn_rate=8.0, speed=lambda t: 1.0):
    """Twenty frames at 5 a second of a player running through the origin at frame 10."""
    times = np.arange(20) * 0.2
    at, places = np.zeros(2), []
    for t in times:
        places.append(at)
        a = math.radians(turn_rate * (t - 2.0))
        at = at + 0.2 * speed(t) * np.array([math.sin(a), math.cos(a)])
    places = np.array(places) - places[10]
    feats = [world.frame(camera(p[1], p[0], 0, turn_rate * (t - 2.0), tilt)) for t, p in zip(times, places)]
    return sp.build_scene(times, feats, 10)


class KnownOffsetTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.world = World()
        cls.scenes = {t: run_past(cls.world, t) for t in (14.0, 32.0)}

    def gap(self, video_tilt, **place):
        return pg.pose_gap(self.world.frame(camera(**place)), FakeVideo(self.scenes[video_tilt]), 10)

    def check(self, video_tilt, **place):
        got = self.gap(video_tilt, **place)
        self.assertTrue(got.ok, (video_tilt, place, got.reason))
        want = [-place.get(k, 0.0) for k in ("ahead", "right", "up", "turn")] + [video_tilt - place.get("tilt", 14.0)]
        err = np.array([got.ahead, got.right, got.up, got.turn, got.tilt]) - want
        self.assertLess(np.abs(err[:3]).max(), 0.12, (video_tilt, place, err))
        self.assertLess(np.abs(err[3:]).max(), 1.0, (video_tilt, place, err))

    def test_each_axis_alone(self):
        for tilt in (14.0, 32.0):
            for place in (
                {},
                {"ahead": 1.0},
                {"ahead": -1.0},
                {"right": 0.8},
                {"right": -0.8},
                {"up": 0.3},
                {"turn": 15.0},
                {"turn": -25.0},
            ):
                with self.subTest(tilt=tilt, place=place):
                    self.check(tilt, **{"tilt": tilt, **place})

    def test_camera_tilts_differ(self):
        self.check(14.0, tilt=26.0)
        self.check(32.0, tilt=20.0, ahead=-0.5)

    def test_turn_and_sideways_together(self):
        # A turn to the right and a step to the right move the picture alike.
        for tilt in (14.0, 32.0):
            self.check(tilt, tilt=tilt, right=0.7, turn=12.0)
            self.check(tilt, tilt=tilt, right=0.7, turn=-12.0, ahead=-0.6)

    def test_scale_survives_a_stop(self):
        scene = run_past(self.world, 20.0, speed=lambda t: 0.0 if t < 1.5 else 1.0)
        got = pg.pose_gap(self.world.frame(camera(ahead=-1.0, tilt=20.0)), FakeVideo(scene), 10)
        self.assertTrue(got.ok, got.reason)
        self.assertAlmostEqual(got.ahead, 1.0, delta=0.12)


class ErrorBarTest(unittest.TestCase):
    def test_error_bar_grows_with_far_scenery_and_covers_the_error(self):
        def told(farther):
            world = World()
            world.points[:, 2] += farther
            view = world.frame(camera(right=0.6, ahead=-0.4))
            got = pg.pose_gap(view, FakeVideo(run_past(world, 14.0)), 10)
            self.assertTrue(got.ok, got.reason)
            return got

        near, far = told(0.0), told(22.0)
        self.assertTrue((far.position_sd[:2] > 3 * near.position_sd[:2]).all(), (near.position_sd, far.position_sd))
        off = np.abs([far.ahead - 0.4, far.right + 0.6])
        self.assertTrue((off < 3 * far.position_sd[:2] + 0.05).all(), (off, far.position_sd))

    def test_player_is_kept_on_the_ground(self):
        index = pg.PointIndex(run_past(World(), 14.0))
        self.assertLess(abs(index.off_ground(index.scene.cams[index.scene.ref])), 0.01)
        above = index.scene.cams[index.scene.ref] + np.array([0, 0, 0, -0.5, 0])
        self.assertLess(index.off_ground(above), -5.0)


class BothWaysTest(unittest.TestCase):
    """A pair and its reverse, each in its own map."""

    def told(self, ahead, right, turn):
        return pg.Gap(True, "", ahead, right, 0.0, turn, 0.0, np.full(3, 0.05), 0.2, 0.2, 0.9, 80, None)

    def test_agreeing_maps_are_averaged(self):
        # Turned 90 deg right, the way back of "1 ahead" is "1 to the left".
        got = pg.both_ways(self.told(1.0, 0.0, 90.0), self.told(0.0, -1.1, -90.0))
        self.assertTrue(got.ok, got.reason)
        self.assertAlmostEqual(got.ahead, 1.05, places=6)
        self.assertAlmostEqual(got.right, 0.0, places=6)
        self.assertGreater(got.position_sd[0], 0.05)

    def test_disagreeing_maps_cannot_tell(self):
        self.assertFalse(pg.both_ways(self.told(1.0, 0.0, 0.0), self.told(-0.2, 0.0, 0.0)).ok)

    def test_one_map_is_less_sure(self):
        got = pg.both_ways(self.told(1.0, 0.0, 0.0), None)
        self.assertAlmostEqual(got.position_sd[0], 0.1)
        self.assertLess(got.confidence, 0.5)


class CannotTellTest(unittest.TestCase):
    def test_another_place(self):
        scene = run_past(World(), 14.0)
        got = pg.pose_gap(World(seed=9).frame(camera()), FakeVideo(scene), 10)
        self.assertFalse(got.ok)
        self.assertTrue(math.isnan(got.ahead))
        self.assertTrue(pg.describe(got).startswith("cannot tell"))

    def test_no_scene_and_no_features(self):
        self.assertFalse(pg.pose_gap(World().frame(camera()), FakeVideo(None), 10).ok)
        empty = sp.Features(np.zeros((0, 2)), np.zeros((0, 128), np.float32))
        self.assertFalse(pg.pose_gap(empty, FakeVideo(run_past(World(), 14.0)), 10).ok)

    def test_player_standing_gives_no_scale(self):
        self.assertIsNone(run_past(World(), 14.0, turn_rate=0.0, speed=lambda t: 0.0))


class ConsoleSticksTest(unittest.TestCase):
    def test_batches_waits_and_cancel(self):
        def line(t_ms, method, commands=()):
            msg = {"method": method, "params": {"commands": list(commands)}}
            return json.dumps({"t_ms": t_ms, "msg": msg}, separators=(",", ":")) + "\n"

        with tempfile.TemporaryDirectory() as run_dir:
            with open(os.path.join(run_dir, "wire.jsonl"), "w", encoding="utf-8") as fh:
                fh.write(line(1000, "submit", [{"left_stick": [0, 1], "hold_ms": 500}, {"wait_ms": 200}, {"right_stick": [1, 0], "hold_ms": 9000}]))
                fh.write('{"t_ms":1100,"msg":{"method":"frame"}}\n')
                fh.write(line(3000, "cancel"))
            sticks = rc.console_sticks(run_dir)
        got = sticks.at(np.array([0.5, 1.2, 1.6, 2.0, 3.5]))
        want = [[0, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 0], [0, 0, 1, 0], [0, 0, 0, 0]]
        np.testing.assert_array_equal(got, want)


if __name__ == "__main__":
    unittest.main()

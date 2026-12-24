#!/usr/bin/env python3
"""Tests for place_map.py on synthetic scenes. Run: python3 dev/sv/test_place_map.py"""

import math
import os
import sys
import unittest

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import place_map as pm
import pose_gap as pg
import scene_points as sp
from test_pose_gap import World, camera, run_past

PLACES = (
    {},
    {"ahead": 1.0},
    {"ahead": -1.0, "right": 0.5},
    {"right": -0.8, "turn": 12.0},
    {"turn": -25.0},
    {"tilt": 26.0},
)


class CompactMapTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.world = World()
        cls.scene = run_past(cls.world, 14.0)
        cls.map = pm.compact(cls.scene, 0.0, 0.0, 0.0)

    def test_reads_like_the_full_map(self):
        full = pg.PointIndex(self.scene)
        for place in PLACES:
            with self.subTest(place=place):
                view = self.world.frame(camera(**place))
                want, got = pg.find_camera(full, view), pm.find_camera(self.map, view)
                self.assertLess(np.linalg.norm(got.cam[2:] - want.cam[2:]), 0.03)
                self.assertLess(np.degrees(np.abs(got.cam[:2] - want.cam[:2])).max(), 0.2)
                self.assertGreater(got.inliers, 0.9 * want.inliers)

    def test_finds_the_player(self):
        for place in PLACES:
            with self.subTest(place=place):
                got = pm.stand_of(self.map, pm.find_camera(self.map, self.world.frame(camera(**place))).cam)
                self.assertAlmostEqual(got.right, place.get("right", 0.0), delta=0.12)
                self.assertAlmostEqual(got.ahead, place.get("ahead", 0.0), delta=0.12)
                self.assertAlmostEqual(got.turn, place.get("turn", 0.0), delta=1.0)

    def test_place_is_in_the_axes_of_the_route(self):
        # The map's picture looks to the right (90 deg): its "ahead" is the route's "right".
        turned = pm.compact(self.scene, 3.0, 7.0, 90.0)
        got = pm.stand_of(turned, pm.find_camera(turned, self.world.frame(camera(ahead=1.0, turn=10.0))).cam)
        self.assertAlmostEqual(got.right, 4.0, delta=0.12)
        self.assertAlmostEqual(got.ahead, 7.0, delta=0.12)
        self.assertAlmostEqual(got.turn, 100.0, delta=1.0)

    def test_another_place_has_few_inliers(self):
        got = pm.find_camera(self.map, World(seed=9).frame(camera()))
        self.assertTrue(got is None or got.inliers < 15, got)

    def test_two_places_in_one_picture_are_told(self):
        here = self.world.frame(camera())
        there = self.world.frame(camera(ahead=2.0, turn=20.0))
        both = sp.Features(np.vstack([here.xy, there.xy]), np.vstack([here.des, there.des]))
        self.assertGreater(pm.find_camera(self.map, both).rival, 60)
        self.assertLess(pm.find_camera(self.map, here).rival, 15)

    def test_first_camera_has_the_points_in_front(self):
        # With a few points at the horizon, a camera with every point behind it fits as well.
        true = camera(turn=5.0)
        for seed in range(10):
            rng = np.random.default_rng(seed)
            near = rng.uniform((-14, -5, 5), (14, 0.7, 30), (300, 3))
            points = np.vstack([near, rng.uniform((-800, -200, 1000), (800, 50, 6000), (3, 3))])
            uv, z = sp.project(true, points)
            seen = (z > 0) & (uv > 5).all(1) & (uv < (635, 355)).all(1)
            xy = uv[seen] + rng.normal(0, 0.4, (seen.sum(), 2))
            cam, _, _ = pm._camera_by_ransac(points[seen], xy)
            with self.subTest(seed=seed):
                self.assertLess(np.linalg.norm(cam[2:] - true[2:]), 0.3)

    def test_error_bar_grows_with_fewer_points(self):
        view = self.world.frame(camera(right=0.5))
        few = self.map._replace(points=self.map.points[:120], des=self.map.des[:120])
        sd = [math.sqrt(pm.find_camera(m, view).cov[2, 2]) for m in (self.map, few)]
        self.assertLess(sd[0], sd[1])


class FileTest(unittest.TestCase):
    def setUp(self):
        rng = np.random.default_rng(1)
        self.map = pm.PlaceMap(
            pm.Stand(1.5, -2.25, 90.0, 14.5),
            rng.normal(0, 5, (7, 3)).astype(np.float32),
            rng.integers(0, 256, (7, 128)).astype(np.uint8),
        )

    def test_reads_back_what_was_written(self):
        got = pm.from_bytes(pm.to_bytes(self.map))
        self.assertEqual(got.stand, self.map.stand)
        np.testing.assert_array_equal(got.points, self.map.points)
        np.testing.assert_array_equal(got.des, self.map.des)

    def test_size(self):
        self.assertEqual(len(pm.to_bytes(self.map)), 28 + 7 * 140)

    def test_cut_or_foreign_bytes_are_refused(self):
        data = pm.to_bytes(self.map)
        for bad in (b"", b"PNG" + data, data[:-1], data + b"\0"):
            with self.subTest(length=len(bad)), self.assertRaises(ValueError):
                pm.from_bytes(bad)


if __name__ == "__main__":
    unittest.main()

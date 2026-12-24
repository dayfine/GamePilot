#!/usr/bin/env python3
"""Tests for eval_inputs.py and shared_places.py. Run: python3 dev/sv/test_eval_inputs.py"""

import json
import math
import os
import sys
import unittest

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import eval_inputs as ei
import infer_inputs as ii
import scene_track as st
import score_inputs as si
import shared_places as pl


class KeptTest(unittest.TestCase):
    def test_most_confident_first(self):
        sure, wrong = np.array([0.9, 0.1, 0.8, 0.2]), np.array([0.0, 1.0, 0.0, 1.0])
        self.assertEqual(ei.kept_mean(sure, wrong, 1.0), 0.5)
        self.assertEqual(ei.kept_mean(sure, wrong, 0.5), 0.0)

    def test_same_confidence_is_kept_in_equal_parts(self):
        sure = np.array([1.0, 1.0, 1.0, 1.0])
        for wrong in ([1.0, 0, 0, 0], [0, 0, 0, 1.0]):
            self.assertAlmostEqual(ei.kept_mean(sure, np.array(wrong), 0.5), 0.25)

    def test_flagging_more_steps_changes_nothing(self):
        rng = np.random.default_rng(1)
        sure, wrong = rng.random(200), (rng.random(200) < 0.2).astype(float)
        self.assertAlmostEqual(ei.kept_mean(sure, wrong, 0.75), ei.kept_mean(0.4 * sure, wrong, 0.75))


class MapCheckTest(unittest.TestCase):
    def test_speaks_up_where_the_maps_run_another_way(self):
        n = 6
        t = 0.2 * np.arange(n)
        zero, one = np.zeros(n), np.ones(n)
        seen = ii.Seen(zero, 20 * one, one, zero, one, one)
        right = np.array([0, 0, 1.0, 0, 0])
        known = np.array([True, True, True, True, False])
        track = st.MapTrack(t[:-1], t[1:], zero[1:], 20 * one[1:], 20 * one[1:], right, 1 - right, known)
        found = ei.against_maps(seen, track, t, np.ones(n, bool))
        self.assertEqual(found["told"].tolist(), known.tolist())
        self.assertEqual(found["walk"].tolist(), [False, False, True, False, False])
        self.assertFalse(found["turn"].any())


class LandingTest(unittest.TestCase):
    def test_two_routes_between_two_places(self):
        # The other player starts at the origin looking along y, runs 4 ahead, turned 90 right.
        theirs = (0.0, 4.0, 90.0)
        # Ours starts 1 to the right of that, looking 30 left, and ends at (3, 5) looking 60 right.
        def seen_from(turn, dx, dy):
            a = math.radians(turn)
            return dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)

        r1, a1 = seen_from(-30.0, 1.0, 0.0)
        r2, a2 = seen_from(60.0, 3.0, 1.0)
        p1 = pl.Place(0, 0, a1, r1, -30.0, 0.1)
        p2 = pl.Place(9, 9, a2, r2, -30.0, 0.1)
        right, ahead = seen_from(-30.0, 2.0, 5.0)
        for off, want in (((0.0, 0.0, 0.0), 0.0), ((0.3, 0.4, 0.0), 0.5)):
            got = pl.landing(p1, p2, theirs, (right + off[0], ahead + off[1], 90.0 + off[2]))
            self.assertAlmostEqual(math.hypot(got[0], got[1]), want, places=6)
            self.assertAlmostEqual(got[2], 0.0, places=6)


class BreakTest(unittest.TestCase):
    def test_no_landing_across_a_break(self):
        times = np.arange(0, 8.0, 0.5)
        track = si.Track(np.tile([0.0, 1.0, 0.0, 0.0], (1000, 1)))
        found = [pl.Place(i, i, 0.0, 0.0, 0.0, 0.1) for i in (2, 6, 14)]

        def ends(*breaks):
            return [(r["start"], r["end"]) for r in pl.landings(found, times, times, track, 0.0, track, 0.0, 1, 7, breaks)]

        none = np.zeros(0)
        self.assertEqual(ends(none, none), [(1.0, 3.0), (1.0, 7.0), (3.0, 7.0)])
        self.assertEqual(ends(np.array([2.0]), none), [(3.0, 7.0)])
        self.assertEqual(ends(none, np.array([5.0])), [(1.0, 3.0)])


class ListTest(unittest.TestCase):
    def test_unopened_runs_are_not_listed(self):
        with open(os.path.join(HERE, "input_recordings.json"), encoding="utf-8") as fh:
            rows = json.load(fh)["recordings"]
        self.assertEqual(len({r["name"] for r in rows}), len(rows))
        for r in rows:
            self.assertNotIn(r.get("console", "").rsplit("-", 1)[-1], ("12", "13", "16", "17"))


if __name__ == "__main__":
    unittest.main()

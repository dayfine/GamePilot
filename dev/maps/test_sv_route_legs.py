"""sv_route_legs.py: Douglas-Peucker keeps a straight run's ends and a bend's
corner, drops points within the tolerance, and keeps every dropped point within
it; the route object names a point's own radius only where it differs from the
route's; expanding it gives back the kept waypoints; the paths' deviation is
both ways. The CLI rewrites a plan's walk in place.

  python3 -m unittest dev/maps/test_sv_route_legs.py
"""

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import sv_route_legs  # noqa: E402


def waypoints(points, radii=None):
    radii = radii or [8] * len(points)
    return [{"name": f"road_{k + 1:02d}", "to": list(p), "radius": r} for k, (p, r) in enumerate(zip(points, radii))]


# East 100 px in 25 px steps, one point 1 px off the line, then north 50 px.
BEND = [(0, 100), (25, 100), (50, 101), (75, 100), (100, 100), (100, 75), (100, 50)]


class SimplifyTest(unittest.TestCase):
    def test_keeps_the_ends_and_the_corner(self):
        self.assertEqual(sv_route_legs.simplify(BEND, 2), [0, 4, 6])

    def test_a_point_beyond_the_tolerance_stays(self):
        self.assertEqual(sv_route_legs.simplify(BEND, 0.5), [0, 2, 4, 6])

    def test_every_dropped_point_is_within_the_tolerance(self):
        kept = [BEND[i] for i in sv_route_legs.simplify(BEND, 2)]
        self.assertLessEqual(sv_route_legs.deviation(BEND, kept), 2)

    def test_deviation_is_both_ways(self):
        self.assertAlmostEqual(sv_route_legs.deviation([(0, 0), (10, 0)], [(0, 0), (5, 3), (10, 0)]), 3)


class CompactTest(unittest.TestCase):
    def test_offsets_and_radii(self):
        route = sv_route_legs.compact(waypoints(BEND, [6, 8, 8, 8, 8, 8, 8]), [0, 4, 6])
        self.assertEqual(route, {"name": "road", "radius": 8, "from": [0, 100, 6], "offsets": [[100, 0], [0, -50]]})

    def test_expand_gives_back_the_kept_points(self):
        route = sv_route_legs.compact(waypoints(BEND), [0, 4, 6], name="bend")
        self.assertEqual(
            sv_route_legs.expand(route),
            [
                {"name": "bend_01", "to": [0, 100], "radius": 8},
                {"name": "bend_02", "to": [100, 100], "radius": 8},
                {"name": "bend_03", "to": [100, 50], "radius": 8},
            ],
        )


class CliTest(unittest.TestCase):
    def test_rewrites_the_walk(self):
        plan = {"checkpoint": {"events": [{"id": "ride", "kind": "walk", "args": {"map": "m", "route": waypoints(BEND)}}]}}
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "p.plan.json")
            with open(path, "w") as f:
                json.dump(plan, f)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(sv_route_legs.main([path, "ride", "--write"]), 0)
            self.assertIn("7 points -> 3", out.getvalue())
            with open(path) as f:
                (event,) = json.load(f)["checkpoint"]["events"]
            self.assertEqual(event["args"]["route"]["offsets"], [[100, 0], [0, -50]])
            self.assertEqual(event["args"]["map"], "m")


if __name__ == "__main__":
    unittest.main()

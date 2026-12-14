"""sv_route_plan.py on a synthetic colour map: a road west of a river with a
fenced field beside it, a bridge over the river, and a cliff east of it that
one road crosses. The ride must keep off the field, the water (but for the
bridge) and the cliff (but for its road), split into parts within the time
limit at road points, and keep its points at most 25 px apart. On a town of
one street turning round a block, every leg keeps to the street. A tan bridge
wider than a road is no field. With swim, an island across a lake is reached
by swimming, timed at the swim's speed, and by its bridge where it has one.
On a crop of the Mesagoza east to Artazon map, the ride keeps to the pale road
the console rode (issue 903). An --avoid circle across a straight road makes
the ride go round it, and a start inside one is an error. With --route-name
the plans name their routes and the routes table holds the points they listed.

  python3 -m unittest dev/maps/test_sv_route_plan.py   (needs numpy and cv2)
"""

import contextlib
import io
import json
import math
import os
import sys
import tempfile
import unittest

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import sv_route_plan  # noqa: E402

W, H = 420, 300
START = (40, 260)
GOAL = (380, 260)
RIVER = (200, 216)  # x range
BRIDGE = (192, 224, 49, 59)  # x0, x1, y0, y1
FIELD = (46, 180, 60, 250)  # x0, x1, y0, y1: tan, between the roads at x 40 and y 54
CLIFF = (240, 370, 90, 230)  # x0, x1, y0, y1: brown, crossed by the road at x 300
ROAD_X_THROUGH_CLIFF = 300


def bgr(name):
    r, g, b = sv_route_plan.PALETTE[name]
    return (b, g, r)


def synthetic_map(seed=3):
    img = np.zeros((H, W, 3), np.uint8)
    img[:] = bgr("grass")
    x0, x1, y0, y1 = CLIFF
    img[y0:y1, x0:x1] = bgr("brown")
    x0, x1, y0, y1 = FIELD
    img[y0:y1, x0:x1] = bgr("tan")
    road = bgr("tan")
    # West road up past the field, a spur into the field, east over the bridge,
    # then down through the cliff (and the long way round it) to the goal.
    for a, b in [
        (START, (40, 54)),
        ((40, 180), (FIELD[0], 180)),
        ((40, 54), (410, 54)),
        ((410, 54), (410, 260)),
        ((410, 260), GOAL),
        ((ROAD_X_THROUGH_CLIFF, 54), (ROAD_X_THROUGH_CLIFF, 260)),
        ((ROAD_X_THROUGH_CLIFF, 260), GOAL),
    ]:
        cv2.line(img, a, b, road, 5)
    img[:, RIVER[0] : RIVER[1]] = bgr("river")
    x0, x1, y0, y1 = BRIDGE
    img[y0:y1, x0:x1] = bgr("grey")
    noise = np.random.default_rng(seed).normal(0, 4, img.shape)
    return np.clip(img + noise, 0, 255).astype(np.uint8)


def inside(point, box):
    x0, x1, y0, y1 = box
    return x0 <= point[0] < x1 and y0 <= point[1] < y1


class RoutePlanTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.terrain = sv_route_plan.Terrain(synthetic_map())

    def plan(self, max_ride_s):
        planned = sv_route_plan.plan_route(self.terrain, START, GOAL, "synthetic", "02.18", max_ride_s=max_ride_s)
        self.assertIsNotNone(planned)
        return planned

    def test_field_is_blocked_and_road_kept(self):
        self.assertTrue(self.terrain.fields[180, 100])
        self.assertFalse(self.terrain.fields[150, 40])
        self.assertTrue(self.terrain.on_road((40, 150)))
        self.assertTrue(self.terrain.on_road((ROAD_X_THROUGH_CLIFF, 150)))

    def test_route_keeps_off_field_water_and_cliff(self):
        _, path = self.plan(80)
        for p in path:
            self.assertFalse(inside(p, FIELD), p)
            if RIVER[0] <= p[0] < RIVER[1]:
                self.assertTrue(inside(p, BRIDGE), p)
            if inside(p, CLIFF):
                self.assertLessEqual(abs(p[0] - ROAD_X_THROUGH_CLIFF), 2, p)
        self.assertTrue(any(inside(p, BRIDGE) for p in path))
        self.assertTrue(any(inside(p, CLIFF) for p in path))

    def test_points_at_most_25_px_apart(self):
        results, path = self.plan(80)
        points = [path[0]] + [p for _, _, part, _, _ in results for p in part]
        legs = [math.dist(a, b) for a, b in zip(points, points[1:])]
        self.assertLessEqual(max(legs), 25.0)
        self.assertEqual(points[-1], GOAL)

    def test_splits_by_ride_time_at_road_points(self):
        results, _ = self.plan(80)
        self.assertEqual(len(results), 1)
        total = results[0][3]
        max_ride_s = 20
        results, _ = self.plan(max_ride_s)
        self.assertEqual(len(results), math.ceil(total / sv_route_plan.RIDE_PX_PER_S / max_ride_s))
        self.assertAlmostEqual(sum(r[3] for r in results), total, delta=1.0)
        for plan, begin, part, px, seconds in results[:-1]:
            self.assertLessEqual(seconds, max_ride_s)
            self.assertTrue(self.terrain.on_road(part[-1]))
        for (_, _, part, _, _), (_, begin, _, _, _) in zip(results, results[1:]):
            self.assertEqual(part[-1], begin)
        ids = [plan["checkpoint"]["id"] for plan, *_ in results]
        self.assertEqual(ids[:2], ["02.18-ride-1", "02.19-ride-2"])

    def test_plan_shape(self):
        results, _ = self.plan(80)
        plan = results[0][0]
        self.assertEqual(plan["format"], "gamepilot-checkpoint/1")
        (event,) = plan["checkpoint"]["events"]
        self.assertEqual(event["kind"], "walk")
        self.assertEqual(event["args"]["by"], "ride")
        self.assertEqual(event["args"]["map"], "synthetic")
        route = event["args"]["route"]
        self.assertEqual(route[-1], {"name": "goal", "to": list(GOAL), "radius": 8})
        self.assertTrue(any(w["name"].startswith("bridge_") and w["radius"] == 6 for w in route))

    def test_cli_writes_plans_preview_and_table(self):
        with tempfile.TemporaryDirectory() as folder:
            colour = os.path.join(folder, "map.png")
            cv2.imwrite(colour, synthetic_map())
            out_dir = os.path.join(folder, "plans")
            preview = os.path.join(folder, "preview.png")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = sv_route_plan.main(
                    [colour, "--from", "40,260", "--to", "380,260", "--map", "synthetic", "--id-prefix", "02.18"]
                    + ["--max-ride-s", "20", "--out-dir", out_dir, "--preview", preview]
                )
            self.assertEqual(code, 0)
            names = sorted(os.listdir(out_dir))
            self.assertEqual(names[0], "02.18-ride-1.plan.json")
            self.assertEqual(len(out.getvalue().splitlines()), len(names))
            self.assertIsNotNone(cv2.imread(preview))
            places = os.path.join(folder, "places.json")
            with open(places, "w") as f:
                json.dump({"start": list(START), "goal": list(GOAL), "bridge": [208, 54]}, f)
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertEqual(sv_route_plan.main([colour, "--table", places]), 0)
            rows = [line.split() for line in out.getvalue().splitlines()[1:]]
            table = {row[0]: [float(v) for v in row[1:]] for row in rows}
            self.assertEqual(table["start"][0], 0.0)
            self.assertAlmostEqual(table["start"][1], table["goal"][0], delta=0.2)
            self.assertLess(table["start"][2], table["start"][1])

    def test_cli_names_the_route_in_the_routes_table(self):
        with tempfile.TemporaryDirectory() as folder:
            colour = os.path.join(folder, "map.png")
            cv2.imwrite(colour, synthetic_map())
            routes = os.path.join(folder, "routes.json")
            argv = [colour, "--from", "40,260", "--to", "380,260", "--map", "synthetic", "--id-prefix", "02.18"]
            argv += ["--max-ride-s", "20"]
            listed, named = (os.path.join(folder, d) for d in ("listed", "named"))
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(sv_route_plan.main(argv + ["--out-dir", listed]), 0)
                named_argv = argv + ["--out-dir", named, "--route-name", "synthetic_ride", "--routes-table", routes]
                self.assertEqual(sv_route_plan.main(named_argv), 0)
            with open(routes) as f:
                table = json.load(f)
            self.assertEqual(table["format"], "gamepilot-sv-routes/1")
            plans = sorted(os.listdir(named))
            self.assertEqual(sorted(table["routes"]), [f"synthetic_ride_{k + 1}" for k in range(len(plans))])
            for k, name in enumerate(plans):
                with open(os.path.join(listed, name)) as f:
                    (listed_event,) = json.load(f)["checkpoint"]["events"]
                with open(os.path.join(named, name)) as f:
                    (named_event,) = json.load(f)["checkpoint"]["events"]
                route_name = f"synthetic_ride_{k + 1}"
                self.assertEqual(named_event["args"], {"by": "ride", "route": route_name})
                entry = table["routes"][route_name]
                self.assertEqual(entry["map"], "synthetic")
                rows = [[w["name"], w["to"][0], w["to"][1], w["radius"]] for w in listed_event["args"]["route"]]
                self.assertEqual(entry["points"], rows)
                self.assertEqual(entry["to"], rows[-1][1:3])
            self.assertEqual(table["routes"]["synthetic_ride_1"]["from"], list(START))
            planner = table["routes"]["synthetic_ride_1"]["planner"]
            self.assertTrue(planner.startswith("python3 dev/maps/sv_route_plan.py map.png --from 40,260"))
            self.assertNotIn(folder, planner)


# A town: an L of street (Porto Marinada's teal) round a block of roofs, a
# canal beside it, and a tree in the yard.
STREET_W = 10
TOWN_START = (30, 45)
TOWN_GOAL = (195, 190)
CORNER = (195, 45)


def town_map(seed=5):
    img = np.zeros((220, 240, 3), np.uint8)
    img[:] = bgr("grass")
    img[40:50, 20:200] = bgr("street")
    img[40:200, 190:200] = bgr("street")
    img[56:200, 20:184] = bgr("roof")
    img[20:34, 20:180] = bgr("canal")
    img[5:15, 210:220] = bgr("tree")
    noise = np.random.default_rng(seed).normal(0, 3, img.shape)
    return np.clip(img + noise, 0, 255).astype(np.uint8)


class TownRouteTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.terrain = sv_route_plan.Terrain(town_map())

    def test_town_classes(self):
        t = self.terrain
        self.assertTrue(t.on_road((100, 45)))
        self.assertTrue(math.isinf(t.cost[27, 100]))
        self.assertTrue(math.isinf(t.cost[100, 100]))
        self.assertFalse(t.bridge[10, 215])
        self.assertGreater(t.cost[10, 215], t.cost[10, 230])

    def test_legs_stay_on_the_street_and_turn_at_its_centre(self):
        planned = sv_route_plan.plan_route(self.terrain, TOWN_START, TOWN_GOAL, "town", "01.01")
        self.assertIsNotNone(planned)
        results, path = planned
        points = [path[0]] + [p for _, _, part, _, _ in results for p in part]
        for a, b in zip(points, points[1:]):
            for x, y in sv_route_plan.segment_pixels(a, b):
                self.assertTrue(self.terrain.on_road((x, y)), (a, b, (x, y)))
                self.assertGreaterEqual(self.terrain.depth[y, x], 2.0, (a, b, (x, y)))
        self.assertLessEqual(min(math.dist(p, CORNER) for p in points), 4.0)

    def test_leg_across_the_block_does_not_stay(self):
        path = sv_route_plan.find_paths(self.terrain, TOWN_START, [TOWN_GOAL])[TOWN_GOAL]
        piece = np.array(path)
        self.assertFalse(self.terrain.leg_stays(TOWN_START, TOWN_GOAL, piece))
        self.assertTrue(self.terrain.leg_stays(TOWN_START, CORNER, piece[: len(piece) // 2]))

    def test_leg_across_the_block_is_split_at_the_corner(self):
        path = sv_route_plan.find_paths(self.terrain, TOWN_START, [TOWN_GOAL])[TOWN_GOAL]
        points = sv_route_plan.keep_legs_on_road(self.terrain, path, [TOWN_GOAL])
        self.assertEqual(points[-1], TOWN_GOAL)
        self.assertLessEqual(len(points), 3)
        legs = zip([TOWN_START] + points, points)
        for a, b in legs:
            self.assertTrue(all(self.terrain.on_road(tuple(p)) for p in sv_route_plan.segment_pixels(a, b)), (a, b))
        self.assertLessEqual(min(math.dist(p, CORNER) for p in points), 4.0)


class WideBridgeTest(unittest.TestCase):
    def test_a_wide_tan_bridge_is_road_and_a_field_still_blocks(self):
        img = np.zeros((120, 200, 3), np.uint8)
        img[:] = bgr("river")
        img[:, :40] = bgr("grass")
        img[:, 160:] = bgr("grass")
        img[52:67, 30:170] = bgr("tan")  # 15 px wide, wider than a road
        img[10:40, 165:195] = bgr("tan")  # a field on the far shore
        terrain = sv_route_plan.Terrain(img)
        self.assertFalse(terrain.fields[59, 100])
        self.assertFalse(terrain.fields[59, 35])
        self.assertTrue(terrain.on_road((100, 59)))
        self.assertTrue(terrain.fields[25, 180])
        self.assertIsNotNone(sv_route_plan.plan_route(terrain, (20, 59), (180, 59), "bridge", "01.01"))


# A crop of the stitched Mesagoza east to Artazon colour map (x 780.., y 640..),
# where the main road is paler than the tan open ground around it, and the
# road the console rode from Mesagoza's east bridge to South Province (Area
# Three)'s Pokecenter (02.32), traced by hand in the crop's pixels.
ARTAZON_CROP = os.path.join(HERE, "testdata", "sv_artazon_road.png")
ARTAZON_ROAD = [
    (33, 150), (61, 165), (85, 188), (103, 208), (143, 217), (167, 203), (180, 189),
    (192, 158), (208, 116), (230, 83), (241, 51), (271, 36), (305, 38),
]  # fmt: skip
ARTAZON_POKECENTER = (330, 62)


def distance_to_polyline(point, line):
    q = np.array(point, float)
    best = math.inf
    for a, b in zip(line, line[1:]):
        a, b = np.array(a, float), np.array(b, float)
        u = np.clip(np.dot(q - a, b - a) / np.dot(b - a, b - a), 0.0, 1.0)
        best = min(best, float(np.linalg.norm(q - a - u * (b - a))))
    return best


class PaleRoadTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.terrain = sv_route_plan.Terrain(cv2.imread(ARTAZON_CROP, cv2.IMREAD_COLOR))

    def test_the_pale_road_is_road(self):
        for point in ARTAZON_ROAD:
            self.assertTrue(self.terrain.on_road(point), point)

    def test_ride_follows_the_road(self):
        planned = sv_route_plan.plan_route(self.terrain, ARTAZON_ROAD[0], ARTAZON_POKECENTER, "artazon", "02.32")
        self.assertIsNotNone(planned)
        results, path = planned
        on_road = path[: next(i for i, p in enumerate(path) if math.dist(p, ARTAZON_ROAD[-1]) <= 5) + 1]
        for p in on_road:
            self.assertLessEqual(distance_to_polyline(p, ARTAZON_ROAD), 10.0, p)
        for p in path:
            self.assertLessEqual(distance_to_polyline(p, ARTAZON_ROAD + [ARTAZON_POKECENTER]), 25.0, p)
        for p in ARTAZON_ROAD:
            self.assertLessEqual(min(math.dist(p, q) for q in path), 8.0, p)
        points = [p for _, _, part, _, _ in results for p in part]
        self.assertEqual(points[-1], ARTAZON_POKECENTER)


# A lake from the shore (x < SHORE_X) to an island, wider than two shore bands,
# so its middle is open water.
SHORE_X = 40
ISLAND = (150, 190, 80, 120)  # x0, x1, y0, y1
LAKE_START = (20, 100)
LAKE_GOAL = (170, 100)
LAKE_BRIDGE = (SHORE_X, ISLAND[0], 72, 80)  # x0, x1, y0, y1


def lake_map(bridge=False, seed=7):
    img = np.zeros((200, 200, 3), np.uint8)
    img[:] = bgr("river")
    img[:, :SHORE_X] = bgr("grass")
    cv2.line(img, (20, 0), (20, 199), bgr("tan"), 7)
    x0, x1, y0, y1 = ISLAND
    img[y0:y1, x0:x1] = bgr("grass")
    if bridge:
        x0, x1, y0, y1 = LAKE_BRIDGE
        img[y0:y1, x0:x1] = bgr("grey")
    noise = np.random.default_rng(seed).normal(0, 3, img.shape)
    return np.clip(img + noise, 0, 255).astype(np.uint8)


class SwimTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dry = sv_route_plan.Terrain(lake_map())
        cls.wet = sv_route_plan.Terrain(lake_map(), swim=True)

    def test_water_blocks_until_swim(self):
        self.assertIsNone(sv_route_plan.plan_route(self.dry, LAKE_START, LAKE_GOAL, "lake", "02.25"))
        self.assertFalse(self.dry.water.any())
        self.assertTrue(math.isinf(self.dry.cost[100, 60]))

    def test_open_water_costs_more_than_the_shore(self):
        cost = self.wet.cost
        self.assertEqual(cost[100, 60], sv_route_plan.SWIM_COST)
        self.assertEqual(cost[100, 95], sv_route_plan.OPEN_WATER_COST)
        self.assertGreater(sv_route_plan.SWIM_COST, sv_route_plan.COST["grass"])

    def test_island_is_reached_by_swimming_at_swim_speed(self):
        planned = sv_route_plan.plan_route(self.wet, LAKE_START, LAKE_GOAL, "lake", "02.25", max_ride_s=5)
        self.assertIsNotNone(planned)
        results, path = planned
        route = [w for plan, *_ in results for w in plan["checkpoint"]["events"][0]["args"]["route"]]
        self.assertTrue(any(w["name"].startswith("water_") for w in route))
        self.assertEqual(route[-1]["to"], list(LAKE_GOAL))
        self.assertGreater(len(results), 1)
        for plan, begin, part, px, seconds in results:
            if plan is not results[-1][0]:
                self.assertLessEqual(seconds, 5.0 + 1e-9)
            self.assertGreaterEqual(seconds, px / sv_route_plan.RIDE_PX_PER_S - 1e-9)
        swum = sv_route_plan.water_px(self.wet, path)
        self.assertGreaterEqual(swum, ISLAND[0] - SHORE_X - 2)
        self.assertIn("swum", results[0][0]["metadata"]["notes"])
        total = sum(r[4] for r in results)
        dry_s = (sv_route_plan.path_length(path) - swum) / sv_route_plan.RIDE_PX_PER_S
        self.assertAlmostEqual(total, dry_s + swum / sv_route_plan.SWIM_PX_PER_S, delta=1.0)

    def test_a_near_bridge_beats_swimming(self):
        terrain = sv_route_plan.Terrain(lake_map(bridge=True), swim=True)
        _, path = sv_route_plan.plan_route(terrain, LAKE_START, LAKE_GOAL, "lake", "02.25")
        self.assertEqual(sv_route_plan.water_px(terrain, path), 0.0)
        self.assertTrue(any(inside(p, LAKE_BRIDGE) for p in path))


# A straight road across grass, and a circle to avoid across its middle.
AVOID_START = (20, 100)
AVOID_GOAL = (180, 100)
AVOID = (100, 100, 30, 30)


def straight_road_map(seed=11):
    img = np.zeros((200, 200, 3), np.uint8)
    img[:] = bgr("grass")
    cv2.line(img, AVOID_START, AVOID_GOAL, bgr("tan"), 7)
    noise = np.random.default_rng(seed).normal(0, 3, img.shape)
    return np.clip(img + noise, 0, 255).astype(np.uint8)


class AvoidTest(unittest.TestCase):
    def test_parse_avoid(self):
        self.assertEqual(sv_route_plan.parse_avoid("100,100,30"), AVOID)
        self.assertEqual(sv_route_plan.parse_avoid("1,2,3,4"), (1, 2, 3, 4))
        self.assertEqual(sv_route_plan.avoid_text((1.0, 2.0, 3.0, 4.0)), "1,2,3,4")
        self.assertEqual(sv_route_plan.avoid_text(AVOID), "100,100,30")

    def test_the_ride_goes_round_an_avoided_circle(self):
        plain = sv_route_plan.Terrain(straight_road_map())
        straight = sv_route_plan.plan_route(plain, AVOID_START, AVOID_GOAL, "road", "01.01")
        self.assertTrue(any(sv_route_plan.in_avoid(p, AVOID) for p in straight[1]))
        terrain = sv_route_plan.Terrain(straight_road_map(), avoid=[AVOID])
        planned = sv_route_plan.plan_route(terrain, AVOID_START, AVOID_GOAL, "road", "01.01")
        self.assertIsNotNone(planned)
        results, path = planned
        self.assertEqual(tuple(path[-1]), AVOID_GOAL)
        for p in path:
            self.assertFalse(sv_route_plan.in_avoid(p, AVOID), p)
        points = [path[0]] + [p for _, _, part, _, _ in results for p in part]
        # A leg shorter than two radii is never split, so it may graze the edge.
        for a, b in zip(points, points[1:]):
            for p in sv_route_plan.segment_pixels(a, b):
                self.assertGreaterEqual(math.dist(p, AVOID[:2]), AVOID[2] - 2, (a, b, p))
        self.assertEqual(results[0][0]["metadata"]["source"], "dev/maps/sv_route_plan.py --avoid 100,100,30")

    def test_cli_rejects_a_start_inside_an_avoided_area(self):
        with tempfile.TemporaryDirectory() as folder:
            colour = os.path.join(folder, "map.png")
            cv2.imwrite(colour, straight_road_map())
            err = io.StringIO()
            with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as stop:
                sv_route_plan.main(
                    [colour, "--from", "100,110", "--to", "180,100", "--map", "road", "--id-prefix", "01.01"]
                    + ["--avoid", "100,100,30,20"]
                )
            self.assertEqual(stop.exception.code, 2)
            self.assertIn("--from (100, 110) lies inside --avoid 100,100,30,20", err.getvalue())
            preview = os.path.join(folder, "preview.png")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = sv_route_plan.main(
                    [colour, "--from", "20,100", "--to", "180,100", "--map", "road", "--id-prefix", "01.01"]
                    + ["--avoid", "100,100,30", "--preview", preview]
                )
            self.assertEqual(code, 0)
            self.assertIsNotNone(cv2.imread(preview))


if __name__ == "__main__":
    unittest.main()

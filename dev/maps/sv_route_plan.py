#!/usr/bin/env python3
"""Plans an SV ride over a stitched colour map and writes its checkpoints.

  python3 dev/maps/sv_route_plan.py COLOUR_PNG --from X,Y --to X,Y --map NAME
      --id-prefix 02.18 [--slug ride] [--max-ride-s 50] [--step 25]
      [--out-dir DIR] [--preview PREVIEW.png] [--swim] [--avoid X,Y,RX[,RY] ...]
      [--route-name NAME [--routes-table ROUTES.json]]
  python3 dev/maps/sv_route_plan.py COLOUR_PNG --table PLACES.json [--swim]
      [--avoid X,Y,RX[,RY] ...]

COLOUR_PNG is a colour mosaic of the map tiles, on the same pixel grid as the
gray reference map (one pixel = one minimap pixel). Each pixel is classed by its
nearest palette colour (PALETTE) and given a ride cost (COST): the road (tan)
is cheapest, and cheaper still on its centreline; open ground costs several
times more, brown (cliffs and steep slopes) far more, and water and black
(off the map) block. Bridges are grey over water and stay passable.

Farm fields are tan too, but fenced: tan pixels deeper than FIELD_CORE px
inside the tan (roads are at most about 12 px wide) are a field's core, and the
tan that a disc of that radius sweeps from the cores (a morphological opening)
is the whole field, which blocks. Thin roads that touch a field stay. A wide
tan that spans water (water on both sides within BRIDGE_SPAN px, across or
along) is a bridge, and the tan blob it belongs to (with the plazas at its
ends) is road, not a field.

South Province's main road (Mesagoza east to Artazon) is paler than the tan
there, which is open ground and often wide enough to class as a field: that
pale road (pale_road, only within TOLERANCE of its colour, so greyer beaches
stay tan) is road and never a field. A pale blob wider than a road rides as
open ground, but for one that spans water.

In towns the streets (Porto Marinada's light teal, the lavender paving of
plazas and Cascarrafa) ride like the road; roofs, buildings and canals block.

--swim (once a Titan's win has unlocked it: Bombirdier's, 02.24) makes water
passable: the ride swims where it meets water, with no button, at
SWIM_PX_PER_S. A water pixel costs SWIM_COST, open ground's cost scaled by how
much slower the swim is; one farther than SHORE_PX from land costs
OPEN_WATER_COST, since there the minimap's ring sees little but water and its
reads may miss or go wrong. So the route swims only where the way round by
land is much longer, and keeps near the shore. Its points on water are named
water_NN, and every time counts swum px at the swim's speed.

--avoid X,Y,RX[,RY] (repeatable) blocks an ellipse centred on (X, Y) with
radii RX and RY in the map's px (a circle of radius RX without RY): a town
whose levels, walls, terraces and stairs the colour map cannot show, which
the ride goes round. The start and the goal must lie outside every one. The
preview hatches them dark grey, and each plan's metadata.source lists them.

The route is the least-cost 8-connected path (A*). It is cut into points along
the path at most --step px apart, each nudged to the road's centre where it is
on road (the middle of a crossing at a corner); a straight leg that leaves the
ground of its piece of path (off the road, or within LEG_MARGIN px of its edge
where the road is wider) is split there. The points are split into
parts of at most --max-ride-s of ride at RIDE_PX_PER_S, each ending on a road
point. Each part is a checkpoint plan (gamepilot-checkpoint/1, one walk event
by ride, as 02.18 to 02.20), numbered from --id-prefix up: 02.18, 02.19, ...
With --out-dir they are written as <id>.plan.json, else printed. One summary
line per part: points, px and seconds. --preview draws the route on the map,
fields tinted red, avoided areas hatched dark grey and, with --swim, open
water dark blue.

--route-name NAME keeps the points out of the plans: each part's points go
into SV's routes table (src/games/pokemon/sv/routes/routes.json, or
--routes-table), as the route NAME (NAME_1, NAME_2, ... for several parts),
with its map, from and to points, avoided areas and the command that made it,
and each plan's walk names its route ("route": NAME) instead of listing them.
An entry of the same name is replaced. Rename from or to to a fly place's
name by hand where the route starts or ends at one.

--table PLACES.json ({"name": [x, y], ...}) prints the road ride time in
seconds between every pair of places, to choose which flypoints to unlock in
what order.

Needs numpy and OpenCV (cv2).
"""

import argparse
import heapq
import json
import math
import os
import sys

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lint"))
ROUTES_TABLE = os.path.join(HERE, "..", "..", "src", "games", "pokemon", "sv", "routes", "routes.json")
ROUTES_FORMAT = "gamepilot-sv-routes/1"

import fmt_json  # noqa: E402

# Map palette (RGB), measured on West Province (Area One)'s stitched map; the
# town colours (street to roof) on Porto Marinada's and Cascarrafa's.
PALETTE = {
    "grass": (163, 210, 109),
    "brown": (193, 155, 112),
    "olive": (172, 159, 100),
    "tan": (219, 180, 114),
    # South Province's main road (Mesagoza east to Artazon): paler than the
    # tan open ground it crosses there, which is West Province's road colour.
    "pale_road": (224, 202, 146),
    "river": (85, 161, 173),
    "black": (0, 0, 0),
    "grey": (103, 119, 113),
    "light": (178, 209, 209),
    "tree": (104, 152, 80),
    # Desert and town yards: yellower than the road.
    "sand": (226, 176, 94),
    # Porto Marinada's streets: lighter and greener than any water.
    "street": (112, 210, 193),
    # Plazas, docks and Cascarrafa's streets.
    "paving": (152, 160, 184),
    # Walls and railings along town streets, and raised blocks.
    "slate": (128, 144, 160),
    # Cascarrafa's canals and West Province's rivers.
    "canal": (104, 168, 176),
    "roof": (240, 168, 72),
    "building": (72, 144, 240),
}

# A pixel takes these classes only this near their colour (RGB distance): the
# pale road is a narrow band of colour, and beaches and the blends round white
# icons sit near it.
TOLERANCE = {"pale_road": 15.0}

BLOCKED = math.inf

# Cost per px of ride. The road is the unit; COST["tan"] is its centreline's,
# and its edge pixels cost up to ROAD_EDGE_COST more.
COST = {
    "grass": 15.0,
    "brown": 100.0,
    "olive": 15.0,
    "tan": 1.0,
    "pale_road": 1.0,
    "river": BLOCKED,
    "black": BLOCKED,
    "grey": 1.5,
    "light": 15.0,
    "tree": 100.0,
    "sand": 15.0,
    "street": 1.0,
    "paving": 1.0,
    "slate": 100.0,
    "canal": BLOCKED,
    "roof": BLOCKED,
    "building": BLOCKED,
}
ROAD_EDGE_COST = 2.0
# Pale road wider than a road (beaches, sandbanks, docks): open ground.
PALE_GROUND_COST = COST["grass"]
ROAD_CLASSES = ("tan", "pale_road", "grey", "street", "paving")

# A tan pixel deeper than this inside the tan is a field's core.
FIELD_CORE = 6
# Fields' fences and borders: the field mask grows by this much.
FIELD_FENCE = 2
# Tan with water on both sides within this many px is a bridge: Mesagoza's
# east bridge is about 15 px wide.
BRIDGE_SPAN = 13
WATER_CLASSES = ("river", "canal")

RIDE_PX_PER_S = 13.3
# Not measured: a guess, about 0.7 times the ride's. Measure it as the ride
# was (one-hold legs, read before and after) and replace it.
SWIM_PX_PER_S = 9.3
# Open ground's cost, scaled by how much slower the swim is than the ride.
SWIM_COST = COST["grass"] * RIDE_PX_PER_S / SWIM_PX_PER_S
# Water farther than SHORE_PX from land: the minimap's ring (about 115 px in
# radius) is then mostly water, with little for its match to hold on to.
SHORE_PX = 40
OPEN_WATER_COST = 3 * SWIM_COST

DEFAULT_STEP = 25
DEFAULT_MAX_RIDE_S = 50.0
RADIUS = 8
BRIDGE_RADIUS = 6
# A road point moves at most this far to the road's centre.
SNAP_RADIUS = 3
# A leg on road keeps this far inside it, where the road is that wide.
LEG_MARGIN = 3
# A leg may run this much nearer the road's edge than its path piece does.
LEG_SLACK = 1.0
# A leg leaving its road is split at most this many times.
MAX_SPLITS = 200
# Search window around start and goal; the whole map if no path in it.
SEARCH_MARGIN = 200

STEPS = [(1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0)] + [
    (dx, dy, math.sqrt(2)) for dx in (1, -1) for dy in (1, -1)
]


def parse_point(text):
    x, y = (int(round(float(v))) for v in text.split(","))
    return (x, y)


def parse_avoid(text):
    """An --avoid area X,Y,RX[,RY]: (x, y, rx, ry), a circle when RY is
    omitted."""
    values = [float(v) for v in text.split(",")]
    if len(values) not in (3, 4):
        raise argparse.ArgumentTypeError(f"--avoid wants X,Y,RX[,RY], got {text!r}")
    x, y, rx = values[:3]
    ry = values[3] if len(values) == 4 else rx
    if rx <= 0 or ry <= 0:
        raise argparse.ArgumentTypeError(f"--avoid radii must be positive, got {text!r}")
    return (x, y, rx, ry)


def in_avoid(point, area):
    x, y, rx, ry = area
    return ((point[0] - x) / rx) ** 2 + ((point[1] - y) / ry) ** 2 <= 1.0


def avoid_text(area):
    """An --avoid area as the flag's own text: X,Y,RX, then RY if not a circle."""
    values = area if area[3] != area[2] else area[:3]
    return ",".join(f"{v:g}" for v in values)


def avoid_mask(shape, avoid):
    """The pixels inside any of the avoided ellipses."""
    h, w = shape
    ys, xs = np.mgrid[0:h, 0:w]
    mask = np.zeros(shape, bool)
    for area in avoid:
        mask |= in_avoid((xs, ys), area)
    return mask


def classify(bgr):
    """Each pixel's palette class: an index into list(PALETTE), the nearest
    colour among the classes whose TOLERANCE it is within."""
    rgb = bgr[:, :, ::-1].astype(np.float32)
    best = np.zeros(rgb.shape[:2], np.int32)
    best_d = np.full(rgb.shape[:2], np.inf, np.float32)
    for index, (name, centre) in enumerate(PALETTE.items()):
        d = ((rgb - np.array(centre, np.float32)) ** 2).sum(-1)
        closer = d < best_d
        if name in TOLERANCE:
            closer &= d <= TOLERANCE[name] ** 2
        best[closer] = index
        best_d[closer] = d[closer]
    return best


def class_mask(labels, *names):
    keys = list(PALETTE)
    return np.isin(labels, [keys.index(n) for n in names])


def spans_water(water):
    """The pixels with water on both sides within BRIDGE_SPAN px, north and
    south or east and west: what a bridge crosses."""
    wet = water.astype(np.uint8)
    out = np.zeros(water.shape, bool)
    for shape in ((1, 2 * BRIDGE_SPAN + 1), (2 * BRIDGE_SPAN + 1, 1)):
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, shape)
        out |= cv2.morphologyEx(wet, cv2.MORPH_CLOSE, kernel).astype(bool)
    return out & ~water


def field_mask(tan, water=None):
    """The fenced fields: tan blobs wider than a road, but for any that spans
    water (a bridge, with its plazas)."""
    size = 2 * FIELD_CORE + 1
    disc = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size))
    fields = cv2.morphologyEx(tan.astype(np.uint8), cv2.MORPH_OPEN, disc)
    if FIELD_FENCE:
        grow = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * FIELD_FENCE + 1,) * 2)
        fields = cv2.dilate(fields, grow)
    fields = fields.astype(bool)
    if water is not None:
        _, blobs = cv2.connectedComponents(fields.astype(np.uint8), connectivity=8)
        bridges = np.unique(blobs[fields & tan & spans_water(water)])
        fields &= ~np.isin(blobs, bridges[bridges > 0])
    return fields


class Terrain:
    """A colour map's classes, road, fields and per-pixel ride cost; with swim,
    water is passable (SWIM_COST, OPEN_WATER_COST off the shore); the avoid
    ellipses (x, y, rx, ry) block."""

    def __init__(self, bgr, swim=False, avoid=()):
        self.bgr = bgr
        self.avoid = list(avoid)
        self.avoided = avoid_mask(bgr.shape[:2], self.avoid)
        self.labels = classify(bgr)
        rivers = class_mask(self.labels, *WATER_CLASSES)
        pale = class_mask(self.labels, "pale_road")
        self.fields = field_mask(class_mask(self.labels, "tan"), rivers) & ~pale
        self.pale_ground = field_mask(pale, rivers) & pale
        self.road = class_mask(self.labels, *ROAD_CLASSES) & ~self.fields & ~self.pale_ground & ~self.avoided
        self.bridge = class_mask(self.labels, "grey")
        self.water = class_mask(self.labels, *WATER_CLASSES) if swim else np.zeros(self.labels.shape, bool)
        cost = np.array([COST[n] for n in PALETTE], np.float64)[self.labels]
        cost[self.fields] = BLOCKED
        cost[self.pale_ground] = PALE_GROUND_COST
        shore = cv2.distanceTransform(self.water.astype(np.uint8), cv2.DIST_L2, 3)
        self.open_water = shore > SHORE_PX
        cost[self.water] = SWIM_COST
        cost[self.open_water] = OPEN_WATER_COST
        cost[self.avoided] = BLOCKED
        self.ground = cost.copy()
        self.depth = cv2.distanceTransform(self.road.astype(np.uint8), cv2.DIST_L2, 3)
        edge = ROAD_EDGE_COST / np.maximum(self.depth, 1.0)
        cost[self.road] += edge[self.road]
        self.cost = cost

    def passable(self, x, y):
        h, w = self.cost.shape
        return 0 <= x < w and 0 <= y < h and math.isfinite(self.cost[y, x])

    def nearest_passable(self, point, limit=30):
        x0, y0 = point
        if self.passable(x0, y0):
            return point
        for r in range(1, limit + 1):
            square = [(dx, dy) for dx in range(-r, r + 1) for dy in range(-r, r + 1)]
            ring = [(x0 + dx, y0 + dy) for dx, dy in square if max(abs(dx), abs(dy)) == r]
            ring = [p for p in ring if self.passable(*p)]
            if ring:
                return min(ring, key=lambda p: math.dist(p, point))
        return None

    def seconds(self, a, b):
        """The ride's time from a to b in a straight line, swum where it
        crosses water."""
        samples = segment_pixels(a, b)
        wet = float(self.water[samples[:, 1], samples[:, 0]].mean())
        return math.dist(a, b) * ((1 - wet) / RIDE_PX_PER_S + wet / SWIM_PX_PER_S)

    def on_road(self, point):
        x, y = point
        h, w = self.road.shape
        return 0 <= x < w and 0 <= y < h and bool(self.road[y, x])

    def snap(self, point):
        """A road point moved to the road's centre: the deepest road pixel
        around it (the middle of a crossing at a corner), the nearest of ties."""
        if not self.on_road(point):
            return point
        x, y = point
        r = SNAP_RADIUS
        y0, x0 = max(0, y - r), max(0, x - r)
        window = np.round(self.depth[y0 : y + r + 1, x0 : x + r + 1] * 2)
        ys, xs = np.nonzero(window == window.max())
        near = np.argmin(np.hypot(x0 + xs - x, y0 + ys - y))
        return (int(x0 + xs[near]), int(y0 + ys[near]))

    def leg_stays(self, a, b, piece):
        """Whether the straight leg a-b keeps to the ground of the path piece it
        stands for: on road, LEG_MARGIN px inside it (or as deep as the piece
        gets, less LEG_SLACK) where the piece is all road; else on ground no
        costlier than the piece's."""
        samples = segment_pixels(a, b)
        xs, ys = samples[:, 0], samples[:, 1]
        px, py = piece[:, 0], piece[:, 1]
        if self.road[py, px].all():
            need = min(LEG_MARGIN, float(self.depth[py, px].min())) - LEG_SLACK
            return bool(self.road[ys, xs].all() and self.depth[ys, xs].min() >= need)
        return bool(self.ground[ys, xs].max() <= self.ground[py, px].max())


def segment_pixels(a, b):
    """The pixels a straight line from a to b passes, sampled every half px."""
    n = max(1, math.ceil(2 * math.dist(a, b)))
    t = np.linspace(0.0, 1.0, n + 1)[:, None]
    points = np.round(np.array(a, np.float64) * (1 - t) + np.array(b, np.float64) * t).astype(np.int64)
    return np.unique(points, axis=0)


def search(cost, start, goals, window=None):
    """Least-cost 8-connected paths from start (A* toward one goal, Dijkstra for
    several) inside window (x0, y0, x1, y1). Returns {goal: [(x, y), ...]}."""
    h, w = cost.shape
    x0, y0, x1, y1 = window or (0, 0, w, h)
    sub = cost[y0:y1, x0:x1]
    sw, sh = x1 - x0, y1 - y0
    flat = sub.ravel().tolist()
    todo = {(gx - x0) + (gy - y0) * sw for gx, gy in goals}
    gx, gy = goals[0][0] - x0, goals[0][1] - y0
    one = len(goals) == 1
    least = float(np.min(sub)) if one else 0.0
    s = (start[0] - x0) + (start[1] - y0) * sw
    dist = {s: 0.0}
    prev = {}
    queue = [(0.0, 0.0, s)]
    done = set()
    while queue and todo:
        _, d, u = heapq.heappop(queue)
        if u in done:
            continue
        done.add(u)
        todo.discard(u)
        ux, uy = u % sw, u // sw
        cu = flat[u]
        for dx, dy, length in STEPS:
            vx, vy = ux + dx, uy + dy
            if not (0 <= vx < sw and 0 <= vy < sh):
                continue
            v = vx + vy * sw
            cv = flat[v]
            if cv == BLOCKED or v in done:
                continue
            nd = d + length * (cu + cv) / 2
            if nd < dist.get(v, BLOCKED):
                dist[v] = nd
                prev[v] = u
                f = nd + (least * math.hypot(vx - gx, vy - gy) if one else 0.0)
                heapq.heappush(queue, (f, nd, v))
    paths = {}
    for px, py in goals:
        t = (px - x0) + (py - y0) * sw
        if t not in done:
            continue
        path = [t]
        while path[-1] != s:
            path.append(prev[path[-1]])
        paths[(px, py)] = [(i % sw + x0, i // sw + y0) for i in reversed(path)]
    return paths


def window_around(points, shape, margin=SEARCH_MARGIN):
    h, w = shape
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return (max(0, min(xs) - margin), max(0, min(ys) - margin), min(w, max(xs) + margin + 1), min(h, max(ys) + margin + 1))


def find_paths(terrain, start, goals):
    """Paths from start to each goal, in a window around them, else on the
    whole map. Start and goals move to the nearest passable pixel."""
    s = terrain.nearest_passable(start)
    moved = {g: terrain.nearest_passable(g) for g in goals}
    if s is None:
        return {}
    wanted = [m for m in moved.values() if m is not None]
    if not wanted:
        return {}
    paths = search(terrain.cost, s, wanted, window_around([s] + wanted, terrain.cost.shape))
    if len(paths) < len(set(wanted)):
        paths = search(terrain.cost, s, wanted)
    return {g: paths[m] for g, m in moved.items() if m in paths}


def path_length(points):
    return sum(math.dist(a, b) for a, b in zip(points, points[1:]))


def path_seconds(terrain, points):
    return sum(terrain.seconds(a, b) for a, b in zip(points, points[1:]))


def water_px(terrain, points):
    """The px of a path's legs that cross water."""
    total = 0.0
    for a, b in zip(points, points[1:]):
        samples = segment_pixels(a, b)
        total += math.dist(a, b) * float(terrain.water[samples[:, 1], samples[:, 0]].mean())
    return total


def cut_points(path, step):
    """Points along a pixel path, each at most step px of path from the last:
    the corners of the path (approxPolyDP) and evenly spaced points between."""
    curve = np.array(path, np.int32).reshape(-1, 1, 2)
    corners = cv2.approxPolyDP(curve, 1.5, False).reshape(-1, 2).tolist()
    index = {}
    for i, p in enumerate(path):
        index.setdefault(tuple(p), i)
    keys = sorted({index[tuple(c)] for c in corners} | {0, len(path) - 1})
    arc = [0.0]
    for a, b in zip(path, path[1:]):
        arc.append(arc[-1] + math.dist(a, b))
    out = []
    for i, j in zip(keys, keys[1:]):
        pieces = max(1, math.ceil((arc[j] - arc[i]) / step))
        k = i
        for n in range(1, pieces + 1):
            target = arc[i] + (arc[j] - arc[i]) * n / pieces
            while k < j and arc[k + 1] <= target + 1e-9:
                k += 1
            out.append(tuple(path[k]))
    return out


def thin(points, start, step, min_gap):
    """Drops points closer than min_gap to the last kept one where the leg over
    them stays within step."""
    kept = []
    last = start
    for i, p in enumerate(points):
        final = i == len(points) - 1
        nxt = points[i + 1] if not final else None
        if not final and math.dist(last, p) < min_gap and math.dist(last, nxt) <= step:
            continue
        kept.append(p)
        last = p
    return kept


def fill_gaps(points, start, step, terrain):
    """Splits any leg longer than step (after snapping) at midpoints, snapped to
    the road while that keeps every leg within step."""
    for snap in (True, True, True, False):
        out = []
        last = start
        for p in points:
            gap = math.dist(last, p)
            pieces = math.ceil(gap / step) if gap > step else 1
            for n in range(1, pieces):
                t = n / pieces
                mid = (int(round(last[0] + (p[0] - last[0]) * t)), int(round(last[1] + (p[1] - last[1]) * t)))
                out.append(terrain.snap(mid) if snap else mid)
            out.append(p)
            last = p
        points = out
        if longest_leg(start, points) <= step:
            break
    return points


def longest_leg(start, points):
    return max((math.dist(a, b) for a, b in zip([start] + points, points)), default=0.0)


def path_indices(path, points):
    """For each point, the index of the nearest pixel of path, in order."""
    arr = np.array(path)
    out = []
    begin = 0
    for p in points:
        d = np.hypot(arr[begin:, 0] - p[0], arr[begin:, 1] - p[1])
        begin += int(np.argmin(d))
        out.append(begin)
    return out


def keep_legs_on_road(terrain, path, points):
    """Splits each leg that leaves the ground of the path piece it stands for
    (terrain.leg_stays) at the piece's pixel farthest from the leg, moved to
    the road's centre, until every leg stays or is shorter than two waypoint
    radii (the walker turns within a radius of each point anyway)."""
    arr = np.array(path)
    points = [tuple(path[0])] + list(points)
    index = path_indices(path, points)
    for _ in range(MAX_SPLITS):
        for k in range(len(points) - 1):
            a, b = points[k], points[k + 1]
            i, j = index[k], index[k + 1]
            short = math.dist(a, b) < 2 * RADIUS
            if short or j - i < 2 or terrain.leg_stays(a, b, arr[i : j + 1]):
                continue
            mid = farthest_from_leg(arr, i, j, a, b)
            points.insert(k + 1, terrain.snap(tuple(path[mid])))
            index.insert(k + 1, mid)
            break
        else:
            break
    return points[1:]


def farthest_from_leg(arr, i, j, a, b):
    """The index in (i, j) of the path pixel farthest from the line a-b."""
    inner = arr[i + 1 : j].astype(np.float64)
    (ax, ay), (bx, by) = a, b
    length = max(math.dist(a, b), 1e-9)
    dist = np.abs((bx - ax) * (inner[:, 1] - ay) - (by - ay) * (inner[:, 0] - ax)) / length
    return i + 1 + int(np.argmax(dist))


def route_points(terrain, path, step):
    """The ride's points (start excluded), at most step px apart, on the road's
    centre where on road, each leg on the road where its path piece is."""
    start = path[0]
    goal = tuple(path[-1])
    points = cut_points(path, step)
    points = [terrain.snap(p) for p in points[:-1]] + [goal]
    points = thin(points, start, step, min_gap=RADIUS)
    points = fill_gaps(points, start, step, terrain)
    return keep_legs_on_road(terrain, path, points)


def split_parts(terrain, start, points, max_s):
    """Splits points into parts of at most max_s seconds of ride (from each
    part's start), as even as the road allows, each part ending on a road
    point."""
    cum = []
    total = 0.0
    last = start
    for p in points:
        total += terrain.seconds(last, p)
        cum.append(total)
        last = p
    count = max(1, math.ceil(total / max_s))
    parts = []
    begin = 0
    base = 0.0
    for k in range(1, count):
        target = total * k / count
        room = [i for i in range(begin, len(points) - 1) if cum[i] - base <= max_s]
        if not room:
            break
        road = [i for i in room if terrain.on_road(points[i])] or room
        cut = min(road, key=lambda i: abs(cum[i] - target))
        parts.append(points[begin : cut + 1])
        begin = cut + 1
        base = cum[cut]
    rest = points[begin:]
    if rest:
        parts.append(rest)
    return parts


def point_name(terrain, point, number, final):
    if final:
        return "goal"
    x, y = point
    if terrain.bridge[y, x]:
        kind = "bridge"
    elif terrain.water[y, x]:
        kind = "water"
    elif terrain.on_road(point):
        kind = "road"
    else:
        kind = "off_road"
    return f"{kind}_{number:02d}"


def part_ids(id_prefix, slug, count):
    major, _, minor = id_prefix.rpartition(".")
    width = len(minor)
    ids = []
    for k in range(count):
        number = f"{major}.{int(minor) + k:0{width}d}" if major else f"{int(minor) + k:0{width}d}"
        ids.append(f"{number}-{slug}-{k + 1}" if count > 1 else f"{number}-{slug}")
    return ids


def make_plan(plan_id, map_name, part, start, waypoints, count, seconds, px, step, swum=0.0, avoid=()):
    source = " ".join(["dev/maps/sv_route_plan.py"] + [f"--avoid {avoid_text(a)}" for a in avoid])
    stops = [w["to"] for w in waypoints]
    swim = f", {swum:.0f} px of it swum at {SWIM_PX_PER_S} px/s" if swum >= 0.5 else ""
    return {
        "format": "gamepilot-checkpoint/1",
        "game": "sv",
        "execution": {},
        "metadata": {
            "phase": "testing",
            "retries": 1,
            "source": source,
            "notes": (
                f"Generated by dev/maps/sv_route_plan.py on {map_name}: part {part} of {count}. "
                f"Starts on foot at ({start[0]}, {start[1]}) and rides {len(stops)} road-centreline "
                f"points at most {step} px apart to ({stops[-1][0]}, {stops[-1][1]}): "
                f"{px:.0f} px, about {seconds:.1f} s at {RIDE_PX_PER_S} px/s{swim}."
            ),
        },
        "checkpoint": {
            "id": plan_id,
            "title": f"Ride part {part} of {count} on {map_name}",
            "events": [
                {
                    "id": "ride",
                    "kind": "walk",
                    "why": f"ride the road from ({start[0]}, {start[1]}) to ({stops[-1][0]}, {stops[-1][1]})",
                    "args": {"map": map_name, "by": "ride", "route": waypoints},
                }
            ],
        },
    }


def part_route_names(route_name, count):
    """Each part's route name: NAME alone, else NAME_1, NAME_2, ..."""
    return [route_name] if count == 1 else [f"{route_name}_{k + 1}" for k in range(count)]


def json_number(v):
    return int(v) if float(v).is_integer() else v


def name_routes(results, route_name, avoid, planner):
    """Moves each part's points out of its plan into a routes table entry
    (src/games/pokemon/sv/routes/routes.json), from the part's start to its
    last point, and has the plan's walk name it instead: {name: entry}."""
    names = part_route_names(route_name, len(results))
    entries = {}
    for name, (plan, begin, _, _, _) in zip(names, results):
        (event,) = plan["checkpoint"]["events"]
        args = event["args"]
        waypoints = args["route"]
        entry = {"map": args["map"], "from": [int(begin[0]), int(begin[1])], "to": list(waypoints[-1]["to"])}
        if avoid:
            entry["avoid"] = [[json_number(v) for v in area] for area in avoid]
        entry["planner"] = planner
        entry["points"] = [[w["name"], w["to"][0], w["to"][1], w["radius"]] for w in waypoints]
        entries[name] = entry
        event["args"] = {"by": args["by"], "route": name}
    return entries


def planner_command(args):
    """The command that made a route, with the colour map by its file name only
    (no machine's path) and no output flags."""
    words = ["python3", "dev/maps/sv_route_plan.py", os.path.basename(args.colour)]
    words += ["--from", f"{args.start[0]},{args.start[1]}", "--to", f"{args.goal[0]},{args.goal[1]}"]
    words += ["--map", args.map_name, "--max-ride-s", f"{args.max_ride_s:g}", "--step", str(args.step)]
    words += ["--swim"] if args.swim else []
    for area in args.avoid:
        words += ["--avoid", avoid_text(area)]
    return " ".join(words)


def write_routes(path, entries):
    """Adds the entries ({name: entry}) to the routes table at path, replacing
    any of the same name, and writes it formatted (dev/lint/fmt_json.py)."""
    table = {"format": ROUTES_FORMAT, "game": "sv", "routes": {}}
    if os.path.exists(path):
        with open(path) as f:
            table = json.load(f)
    table["routes"].update(entries)
    with open(path, "w") as f:
        f.write(fmt_json.fmt(table) + "\n")


def plan_route(terrain, start, goal, map_name, id_prefix, slug="ride", max_ride_s=DEFAULT_MAX_RIDE_S, step=DEFAULT_STEP):
    """The ride's plans and the whole path: ([(plan, start, points, px, seconds)], path), or None if no path."""
    paths = find_paths(terrain, start, [goal])
    if goal not in paths:
        return None
    path = paths[goal]
    points = route_points(terrain, path, step)
    parts = split_parts(terrain, path[0], points, max_ride_s)
    ids = part_ids(id_prefix, slug, len(parts))
    out = []
    begin = path[0]
    number = 1
    for k, (plan_id, part) in enumerate(zip(ids, parts)):
        px = path_length([begin] + part)
        seconds = path_seconds(terrain, [begin] + part)
        swum = water_px(terrain, [begin] + part)
        waypoints = []
        for i, p in enumerate(part):
            final = k == len(parts) - 1 and i == len(part) - 1
            radius = BRIDGE_RADIUS if terrain.bridge[p[1], p[0]] else RADIUS
            waypoints.append({"name": point_name(terrain, p, number, final), "to": [int(p[0]), int(p[1])], "radius": radius})
            number += 1
        plan = make_plan(plan_id, map_name, k + 1, begin, waypoints, len(parts), seconds, px, step, swum, terrain.avoid)
        out.append((plan, begin, part, px, seconds))
        begin = part[-1]
    return out, path


PART_COLOURS = [(0, 0, 255), (255, 0, 255), (255, 128, 0), (0, 160, 255), (128, 0, 128)]


def draw_preview(terrain, path, results, out_path):
    img = terrain.bgr.copy()
    tint = img.copy()
    tint[terrain.fields] = (0, 0, 200)
    tint[terrain.open_water] = (90, 40, 0)
    tint[terrain.avoided] = (60, 60, 60)
    img = cv2.addWeighted(img, 0.7, tint, 0.3, 0)
    ys, xs = np.mgrid[0 : img.shape[0], 0 : img.shape[1]]
    img[terrain.avoided & ((xs + ys) % 6 < 2)] = (40, 40, 40)
    for x, y, rx, ry in terrain.avoid:
        centre, axes = (int(round(x)), int(round(y))), (int(round(rx)), int(round(ry)))
        cv2.ellipse(img, centre, axes, 0, 0, 360, (40, 40, 40), 1)
    cv2.polylines(img, [np.array(path, np.int32)], False, (60, 60, 60), 1)
    for k, (_, begin, part, _, _) in enumerate(results):
        colour = PART_COLOURS[k % len(PART_COLOURS)]
        pts = [begin] + part
        for a, b in zip(pts, pts[1:]):
            cv2.line(img, tuple(map(int, a)), tuple(map(int, b)), colour, 2)
        for p in part:
            cv2.circle(img, tuple(map(int, p)), 3, colour, -1)
    cv2.circle(img, tuple(map(int, path[0])), 5, (0, 200, 0), 2)
    xs = [p[0] for p in path]
    ys = [p[1] for p in path]
    h, w = img.shape[:2]
    x0, y0 = max(0, min(xs) - 60), max(0, min(ys) - 60)
    x1, y1 = min(w, max(xs) + 60), min(h, max(ys) + 60)
    crop = img[y0:y1, x0:x1]
    scale = max(1.0, 1000 / crop.shape[1])
    cv2.imwrite(out_path, cv2.resize(crop, None, fx=scale, fy=scale, interpolation=cv2.INTER_NEAREST))


def ride_table(terrain, places):
    """{(a, b): seconds or None} for every ordered pair of named places."""
    names = list(places)
    table = {}
    for a in names:
        others = [tuple(places[b]) for b in names if b != a]
        paths = find_paths(terrain, tuple(places[a]), others) if others else {}
        for b in names:
            if b == a:
                table[(a, b)] = 0.0
                continue
            path = paths.get(tuple(places[b]))
            table[(a, b)] = path_seconds(terrain, path) if path else None
    return table


def print_table(names, table, out=None):
    out = out or sys.stdout
    width = max(8, *(len(n) for n in names))
    print(" " * width + "".join(f" {n:>{width}}" for n in names), file=out)
    for a in names:
        cells = []
        for b in names:
            s = table[(a, b)]
            cells.append(f" {'-':>{width}}" if s is None else f" {s:>{width}.1f}")
        print(f"{a:<{width}}" + "".join(cells), file=out)


def check_outside_avoid(parser, avoid, named_points):
    """Stops with a usage error if any (name, point) lies in an --avoid area."""
    for name, point in named_points:
        for area in avoid:
            if in_avoid(point, area):
                parser.error(f"{name} {tuple(point)} lies inside --avoid {avoid_text(area)}: the route cannot start or end there")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("colour")
    parser.add_argument("--from", dest="start", type=parse_point)
    parser.add_argument("--to", dest="goal", type=parse_point)
    parser.add_argument("--map", dest="map_name")
    parser.add_argument("--id-prefix")
    parser.add_argument("--slug", default="ride")
    parser.add_argument("--max-ride-s", type=float, default=DEFAULT_MAX_RIDE_S)
    parser.add_argument("--step", type=int, default=DEFAULT_STEP)
    parser.add_argument("--out-dir")
    parser.add_argument("--preview")
    parser.add_argument("--table")
    parser.add_argument("--swim", action="store_true", help="water is passable (after Bombirdier, 02.24)")
    parser.add_argument("--route-name", help="name the route in the routes table instead of listing its points")
    parser.add_argument("--routes-table", default=ROUTES_TABLE, help="the routes table --route-name writes to")
    parser.add_argument(
        "--avoid",
        type=parse_avoid,
        action="append",
        default=[],
        metavar="X,Y,RX[,RY]",
        help="block an ellipse (a circle without RY) in map px, e.g. a town the map cannot see into; repeatable",
    )
    args = parser.parse_args(argv)
    bgr = cv2.imread(args.colour, cv2.IMREAD_COLOR)
    if bgr is None:
        parser.error(f"cannot read {args.colour}")
    terrain = Terrain(bgr, swim=args.swim, avoid=args.avoid)
    if args.table:
        with open(args.table) as f:
            places = json.load(f)
        check_outside_avoid(parser, args.avoid, places.items())
        print_table(list(places), ride_table(terrain, places))
        return 0
    if not (args.start and args.goal and args.map_name and args.id_prefix):
        parser.error("--from, --to, --map and --id-prefix are required (or --table)")
    check_outside_avoid(parser, args.avoid, [("--from", args.start), ("--to", args.goal)])
    planned = plan_route(terrain, args.start, args.goal, args.map_name, args.id_prefix, args.slug, args.max_ride_s, args.step)
    if planned is None:
        print(f"no path from {args.start} to {args.goal}", file=sys.stderr)
        return 1
    results, path = planned
    if args.route_name:
        write_routes(args.routes_table, name_routes(results, args.route_name, args.avoid, planner_command(args)))
    for plan, _, part, px, seconds in results:
        text = fmt_json.fmt(plan) + "\n"
        plan_id = plan["checkpoint"]["id"]
        if args.out_dir:
            os.makedirs(args.out_dir, exist_ok=True)
            with open(os.path.join(args.out_dir, f"{plan_id}.plan.json"), "w") as f:
                f.write(text)
        else:
            sys.stdout.write(text)
    for plan, begin, part, px, seconds in results:
        gap = longest_leg(begin, part)
        swum = water_px(terrain, [begin] + part)
        print(
            f"{plan['checkpoint']['id']}: {len(part)} points, {px:.0f} px, {seconds:.1f} s, "
            f"from {tuple(begin)} to {tuple(part[-1])}, longest leg {gap:.1f} px"
            + (f", {swum:.0f} px swum" if swum >= 0.5 else "")
        )
    if args.preview:
        draw_preview(terrain, path, results, args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())

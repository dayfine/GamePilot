#!/usr/bin/env python3
"""Shortens an SV plan's ride route to its shape: a start and a few offsets.

  python3 dev/maps/sv_route_legs.py PLAN.json EVENT_ID [--tolerance 2]
      [--name NAME] [--colour COLOUR_PNG] [--write]

dev/maps/sv_route_plan.py cuts a ride's path into points at most 25 px apart,
so a road that runs straight for 150 px is six points on one line. This keeps
only the points the road's shape needs (Douglas-Peucker: every dropped point
lies within --tolerance px of the shorter path, 2 px by default, inside the
planner's 3 px road margin, LEG_MARGIN) and writes the walk's route as

  "route": {"name": "levincia_road", "radius": 8, "from": [487, 669],
            "offsets": [[6, -11], [67, 9], ...]}

"from" is the first point, each offset [dx, dy] is the next point from the one
before, in map px (x east, y south), and "radius" is every point's stop radius
but where a point says its own ([x, y, radius] or [dx, dy, radius]). The walk
reads it as the waypoints name_01, name_02, ... at those points, as before:
the kept points are the planner's own, so the start, the end and each corner
are where they were.

It prints, before it writes anything, the point count before and after and the
farthest the two paths get from each other (both ways, sampled every px).
With --colour (the colour mosaic sv_route_plan.py planned on) it also checks
every leg of the short path stays on the road pixels the planner rides, and
how far inside the road's edge it gets; a leg off the road is an error.
--write rewrites the plan (dev/lint/fmt_json.py format); without it the new
route is printed. --name names the points (default: the first point's name
without its _NN number).
"""

import argparse
import json
import math
import os
import re
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lint"))

import fmt_json  # noqa: E402

DEFAULT_TOLERANCE = 2.0


def segment_distance(p, a, b):
    """The distance from point p to the segment a-b."""
    (ax, ay), (bx, by), (px, py) = a, b, p
    dx, dy = bx - ax, by - ay
    length2 = dx * dx + dy * dy
    t = 0.0 if length2 == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length2))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def simplify(points, tolerance):
    """The indices of the points Douglas-Peucker keeps: the first, the last,
    and every point some dropped point needs to stay within tolerance."""
    keep = {0, len(points) - 1}
    spans = [(0, len(points) - 1)]
    while spans:
        i, j = spans.pop()
        far, k = 0.0, None
        for m in range(i + 1, j):
            d = segment_distance(points[m], points[i], points[j])
            if d > far:
                far, k = d, m
        if k is not None and far > tolerance:
            keep.add(k)
            spans += [(i, k), (k, j)]
    return sorted(keep)


def path_distance(p, path):
    return min(segment_distance(p, a, b) for a, b in zip(path, path[1:]))


def samples(path):
    """Points every px or less along the path, its corners included."""
    out = [path[0]]
    for a, b in zip(path, path[1:]):
        n = max(1, math.ceil(math.dist(a, b)))
        out += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    return out


def deviation(old, new):
    """The farthest either path gets from the other, in px."""
    return max(
        max(path_distance(p, new) for p in samples(old)),
        max(path_distance(p, old) for p in samples(new)),
    )


def point_name(waypoints, name):
    if name:
        return name
    return re.sub(r"_\d+$", "", waypoints[0]["name"])


def compact(waypoints, kept, name=None):
    """The route object of the kept waypoints (indices into waypoints)."""
    points = [waypoints[i] for i in kept]
    radius = Counter(w.get("radius", 0) for w in points).most_common(1)[0][0]

    def with_radius(xy, w):
        r = w.get("radius", 0)
        return list(xy) + ([r] if r != radius else [])

    first = points[0]
    offsets = [
        with_radius((b["to"][0] - a["to"][0], b["to"][1] - a["to"][1]), b) for a, b in zip(points, points[1:])
    ]
    return {
        "name": point_name(waypoints, name),
        "radius": radius,
        "from": with_radius(first["to"], first),
        "offsets": offsets,
    }


def expand(route):
    """The waypoints the walk reads from a route object, as the OCaml decoder
    (Route_offsets_decode) does."""
    def radius(item):
        return item[2] if len(item) > 2 else route["radius"]

    x, y = route["from"][:2]
    out = [{"name": f"{route['name']}_01", "to": [x, y], "radius": radius(route["from"])}]
    for k, offset in enumerate(route["offsets"]):
        x, y = x + offset[0], y + offset[1]
        out.append({"name": f"{route['name']}_{k + 2:02d}", "to": [x, y], "radius": radius(offset)})
    return out


def road_check(colour, swim, path):
    """(ok, shallowest depth inside the road in px) of the path's legs on the
    colour map, as sv_route_plan.py classes it."""
    import cv2
    import sv_route_plan

    bgr = cv2.imread(colour, cv2.IMREAD_COLOR)
    if bgr is None:
        raise SystemExit(f"cannot read {colour}")
    terrain = sv_route_plan.Terrain(bgr, swim=swim)
    ok, depth = True, math.inf
    for a, b in zip(path, path[1:]):
        pixels = sv_route_plan.segment_pixels(a, b)
        xs, ys = pixels[:, 0], pixels[:, 1]
        on_road = terrain.road[ys, xs]
        ok = ok and bool(on_road.all())
        depth = min(depth, float(terrain.depth[ys, xs].min()))
    return ok, depth


def walk_event(plan, event_id):
    for event in plan["checkpoint"]["events"]:
        if event["id"] == event_id:
            return event
    raise SystemExit(f"no event {event_id}")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("plan")
    parser.add_argument("event")
    parser.add_argument("--tolerance", type=float, default=DEFAULT_TOLERANCE)
    parser.add_argument("--name")
    parser.add_argument("--colour")
    parser.add_argument("--swim", action="store_true")
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args(argv)
    with open(args.plan) as f:
        plan = json.load(f)
    event = walk_event(plan, args.event)
    waypoints = event["args"]["route"]
    if not isinstance(waypoints, list):
        raise SystemExit(f"{args.event}'s route is not a list of waypoints")
    old = [tuple(w["to"]) for w in waypoints]
    kept = simplify(old, args.tolerance)
    route = compact(waypoints, kept, args.name)
    new = [tuple(w["to"]) for w in expand(route)]
    print(f"{args.event}: {len(old)} points -> {len(new)}, paths at most {deviation(old, new):.2f} px apart")
    if args.colour:
        ok, depth = road_check(args.colour, args.swim, new)
        print(f"on road: {'yes' if ok else 'NO'}, at least {depth:.1f} px inside its edge")
        if not ok:
            return 1
    event["args"]["route"] = route
    text = fmt_json.fmt(plan) + "\n"
    if args.write:
        with open(args.plan, "w") as f:
            f.write(text)
    else:
        sys.stdout.write(fmt_json.fmt(route) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())

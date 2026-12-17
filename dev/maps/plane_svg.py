#!/usr/bin/env python3
"""A plane file (`*.plane.json`) drawn as an SVG beside it, and its legs printed.

A plane is the top-down map of one small open area with no usable minimap: landmarks,
hazards, a route's waypoints and the path once driven by hand, in one unit (seconds of
running) from one origin. Legs are not stored: they follow from consecutive waypoints.

  plane_svg.py FILE.plane.json           write FILE.plane.svg
  plane_svg.py --legs FILE.plane.json    print each route's legs (heading, turn, seconds)
  plane_svg.py --check [ROOT]            fail if any plane under ROOT (default src) is
                                         invalid or its SVG is missing or stale
"""

import json
import math
import pathlib
import sys

FORMAT = "gamepilot-sv-plane/1"
KEYS = ["format", "id", "unit", "origin", "source", "landmarks", "hazards", "waypoints", "routes", "driven"]
HAZARD_STYLE = {
    "rock": 'stroke="#8a6d4b" stroke-width="3"',
    "wall": 'stroke="#3b3b3b" stroke-width="4"',
    "drop": 'stroke="#c0392b" stroke-width="3" stroke-dasharray="7 4"',
    "water": 'stroke="#2e86c1" stroke-width="3"',
}
PX_PER_UNIT = 9.0
MARGIN = 70.0
LABEL_ROOM = 130.0  # labels are written to the right of their point
SCALE_BAR_UNITS = 10.0


def problems(plane):
    """What is wrong with a plane, as a list of sentences (empty when it is valid)."""
    out = []
    if list(plane.keys()) != KEYS:
        out.append(f"keys must be exactly {KEYS}, in this order")
        return out
    if plane["format"] != FORMAT:
        out.append(f'format must be "{FORMAT}"')
    ids = set()
    for group in ("landmarks", "hazards", "waypoints", "routes"):
        for item in plane[group]:
            if item["id"] in ids:
                out.append(f'id "{item["id"]}" is used twice')
            ids.add(item["id"])
    for hazard in plane["hazards"]:
        if hazard["kind"] not in HAZARD_STYLE:
            out.append(f'hazard "{hazard["id"]}": kind must be one of {sorted(HAZARD_STYLE)}')
        if len(hazard["points"]) < 2:
            out.append(f'hazard "{hazard["id"]}": needs two points or more')
    waypoints = {w["id"] for w in plane["waypoints"]}
    for route in plane["routes"]:
        missing = [w for w in route["waypoints"] if w not in waypoints]
        if missing:
            out.append(f'route "{route["id"]}": no waypoint {missing}')
        if len(route["waypoints"]) < 2:
            out.append(f'route "{route["id"]}": needs two waypoints or more')
    return out + _walked_through(plane)


def _inside(point, ring):
    """Whether a point lies inside a closed ring of points (ray casting)."""
    odd = False
    for a, b in zip(ring, ring[1:]):
        if (a[1] > point[1]) != (b[1] > point[1]) and point[0] < (b[0] - a[0]) * (
            point[1] - a[1]
        ) / (b[1] - a[1]) + a[0]:
            odd = not odd
    return odd


def _cross(a, b, c, d):
    """Whether segments a-b and c-d cross."""

    def side(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])

    return side(c, d, a) * side(c, d, b) < 0 and side(a, b, c) * side(a, b, d) < 0


def _walked_through(plane):
    """Hazards the driven path or a waypoint lies in: the drive is ground truth, so the hazard is misplaced."""
    out = []
    driven = [tuple(p) for p in plane["driven"]]
    for hazard in plane["hazards"]:
        points = [tuple(p) for p in hazard["points"]]
        edges = list(zip(points, points[1:]))
        if hazard["kind"] == "rock":
            hit = any(_inside(p, points) for p in driven)
            for waypoint in plane["waypoints"]:
                if _inside((waypoint["x"], waypoint["y"]), points):
                    out.append(f'waypoint "{waypoint["id"]}" lies inside hazard "{hazard["id"]}"')
        else:
            hit = any(_cross(a, b, c, d) for a, b in zip(driven, driven[1:]) for c, d in edges)
        if hit:
            out.append(f'the driven path goes through hazard "{hazard["id"]}"')
    return out


def legs(plane, route):
    """A route's legs: (from id, to id, heading in degrees, turn in degrees, length).

    Heading 0 is the origin's +y, negative to the left; a turn is the change from the
    leg before (0 for the first leg)."""
    at = {w["id"]: (w["x"], w["y"]) for w in plane["waypoints"]}
    out = []
    before = None
    for a, b in zip(route["waypoints"][:-1], route["waypoints"][1:]):
        dx, dy = at[b][0] - at[a][0], at[b][1] - at[a][1]
        heading = math.degrees(math.atan2(dx, dy))
        turn = 0.0 if before is None else (heading - before + 180.0) % 360.0 - 180.0
        before = heading
        out.append((a, b, heading, turn, math.hypot(dx, dy)))
    return out


def _points(plane):
    for landmark in plane["landmarks"]:
        yield landmark["x"], landmark["y"]
    for waypoint in plane["waypoints"]:
        yield waypoint["x"], waypoint["y"]
    for hazard in plane["hazards"]:
        yield from (tuple(p) for p in hazard["points"])
    yield from (tuple(p) for p in plane["driven"])


def svg(plane):
    """The plane as SVG text: the same input always gives the same text."""
    xs, ys = zip(*_points(plane))
    width = (max(xs) - min(xs)) * PX_PER_UNIT + 2 * MARGIN + LABEL_ROOM
    height = (max(ys) - min(ys)) * PX_PER_UNIT + 2 * MARGIN

    def px(x, y):
        return (
            round(MARGIN + (x - min(xs)) * PX_PER_UNIT, 1),
            round(MARGIN + (max(ys) - y) * PX_PER_UNIT, 1),
        )

    def path(points):
        return " ".join("%s,%s" % px(*p) for p in points)

    def text(x, y, body, fill, size=12, dx=8, dy=-8):
        cx, cy = px(x, y)
        body = body.replace("&", "&amp;").replace("<", "&lt;")
        return f'<text x="{cx + dx}" y="{cy + dy}" font-size="{size}" fill="{fill}">{body}</text>'

    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {round(width)} {round(height)}"'
        ' font-family="Helvetica, Arial, sans-serif">',
        f"<title>{plane['id']}</title>",
        f'<rect width="{round(width)}" height="{round(height)}" fill="#f7f7f5"/>',
    ]
    if plane["driven"]:
        out.append(f'<polyline id="driven" points="{path(plane["driven"])}" fill="none" stroke="#b5b5b5" stroke-width="5"/>')
    for hazard in plane["hazards"]:
        out.append(f'<polyline id="{hazard["id"]}" points="{path(hazard["points"])}" fill="none" {HAZARD_STYLE[hazard["kind"]]}/>')
        out.append(text(*hazard["points"][0], f'{hazard["id"]} ({hazard["kind"]})', "#6b5a45", size=11, dy=14))
    for landmark in plane["landmarks"]:
        cx, cy = px(landmark["x"], landmark["y"])
        reach = round(landmark["error"] * PX_PER_UNIT, 1)
        out.append(f'<circle cx="{cx}" cy="{cy}" r="{reach}" fill="#2e7d32" fill-opacity="0.12"/>')
        out.append(f'<circle id="{landmark["id"]}" cx="{cx}" cy="{cy}" r="5" fill="#2e7d32"/>')
        out.append(text(landmark["x"], landmark["y"], landmark["id"], "#1b5e20"))
    at = {w["id"]: (w["x"], w["y"]) for w in plane["waypoints"]}
    for route in plane["routes"]:
        out.append(
            f'<polyline id="{route["id"]}" points="{path([at[w] for w in route["waypoints"]])}"'
            ' fill="none" stroke="#1f5fbf" stroke-width="3"/>'
        )
        for a, b, _, turn, length in legs(plane, route):
            mid = ((at[a][0] + at[b][0]) / 2, (at[a][1] + at[b][1]) / 2)
            label = f"{length:.0f} s" + ("" if a == route["waypoints"][0] else f", turn {turn:+.0f}")
            out.append(text(*mid, label, "#17468c", size=11, dy=16))
    for number, waypoint in enumerate(plane["waypoints"]):
        cx, cy = px(waypoint["x"], waypoint["y"])
        out.append(f'<circle id="{waypoint["id"]}" cx="{cx}" cy="{cy}" r="6" fill="#c62828"/>')
        out.append(text(waypoint["x"], waypoint["y"], f'{number} {waypoint["id"]}', "#8e1b1b", size=13))
    bar = SCALE_BAR_UNITS * PX_PER_UNIT
    out.append(f'<line x1="20" y1="{round(height) - 22}" x2="{20 + bar}" y2="{round(height) - 22}" stroke="#333" stroke-width="2"/>')
    out.append(
        f'<text x="{28 + bar}" y="{round(height) - 18}" font-size="11" fill="#333">'
        f"{SCALE_BAR_UNITS:.0f} {plane['unit']}; up = the origin's heading; turn: minus = left</text>"
    )
    out.append("</svg>")
    return "\n".join(out) + "\n"


def svg_path(plane_path):
    return plane_path.with_name(plane_path.name[: -len(".json")] + ".svg")


def check(root):
    """Lines saying what is wrong under root (empty when every plane is valid and drawn)."""
    out = []
    for plane_path in sorted(pathlib.Path(root).rglob("*.plane.json")):
        plane = json.loads(plane_path.read_text())
        wrong = problems(plane)
        out += [f"{plane_path}: {line}" for line in wrong]
        if wrong:
            continue
        drawn = svg_path(plane_path)
        if not drawn.exists() or drawn.read_text() != svg(plane):
            out.append(f"{drawn}: missing or stale; run dev/maps/plane_svg.py {plane_path}")
    return out


def main(argv):
    if argv and argv[0] == "--check":
        wrong = check(argv[1] if len(argv) > 1 else "src")
        print("\n".join(wrong) if wrong else "planes ok")
        return 1 if wrong else 0
    show_legs = bool(argv) and argv[0] == "--legs"
    files = argv[1:] if show_legs else argv
    if not files:
        print(__doc__)
        return 2
    for name in files:
        plane_path = pathlib.Path(name)
        plane = json.loads(plane_path.read_text())
        wrong = problems(plane)
        if wrong:
            print("\n".join(f"{plane_path}: {line}" for line in wrong))
            return 1
        if show_legs:
            for route in plane["routes"]:
                print(route["id"])
                for a, b, heading, turn, length in legs(plane, route):
                    print(f"  {a} -> {b}: heading {heading:+.0f}, turn {turn:+.0f}, {length:.1f} s")
        else:
            svg_path(plane_path).write_text(svg(plane))
            print(svg_path(plane_path))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

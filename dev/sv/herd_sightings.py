"""Where the Meadow reader saw wild Pokémon along the goal walk's route (Area Zero, Station 1
to the rock spot), from console runs' wire logs. Offline: frames' probe results on disk.

For each run's to_rock_spot event, every overworld frame's `sv.meadow_pokemon` blobs that
read as a Pokémon (Sv_readers.Meadow_pokemon.is_pokemon) are placed on the ground from the
player (Sv_walk.Meadow_camera.ground_position, focal 1260 at 1920) and then on the route: the
walk's believed place is the straight's start plus the time run along it, moved sideways by the
dodge's logged "s off the line"; the camera faces the straight's heading. A place is given as
(leg, along, side) on the plan's five-point route (99.57 on the old plane, 99.58 on the scaled
one, the same route points): the nearest straight, seconds along it, seconds right of it
(negative: left), so the two planes' places line up leg by leg. 99.57 run 1 walked only three
of the points; its places are put on the five-point route all the same.

Sightings within 1 s of each other on one run are one Pokémon; one seen on fewer than 5
frames is left out. Prints each Pokémon and a per-leg summary; `--json` writes them, run by
run, for the simulator's scene (meadow_sim/scenes/area-zero-goal-walk-herd.json).

Runs from GAMEPILOT_RUNS (default ~/.local/share/gamepilot/runs).
"""

import argparse
import glob
import json
import math
import os
import re

RUNS = os.environ.get("GAMEPILOT_RUNS", os.path.expanduser("~/.local/share/gamepilot/runs"))

# Sv_walk.Meadow_camera.fit
FOCAL, BEHIND, PITCH_DEG, FEET_ROW = 1260.0, 1.63, 15.9, 870.0
CX, CY = 960.0, 540.0
SHORTEST, TALLEST, MIN_DIP = 0.15, 0.33, 0.02
PITCH = math.radians(PITCH_DEG)
HEIGHT = BEHIND * math.tan(PITCH + math.atan((FEET_ROW - CY) / FOCAL))

# Sv_readers.Meadow_pokemon.is_pokemon
MIN_GRASS, MAX_ASPECT, BOTTOM_ROWS = 0.3, 5.0, 930.0
MINIMAP_LEFT, MINIMAP_TOP = 1560.0, 720.0

SAME_S, LEAST_FRAMES, FAR_S = 1.0, 5, 6.0

# The goal walks' route points: 99.57's on the old plane, 99.58's on the scaled one.
ROUTES = {
    "99.57": [(0, 0), (-1.5, 8.7), (-3.8, 11.8), (-8.6, 14.8), (-13.2, 15.6), (-17.8, 22.5), (-25.0, 23.3)],
    "99.58": [(0, 0), (-1.71, 8.53), (-4.28, 11.4), (-9.46, 13.65), (-13.84, 13.37), (-18.9, 19.7), (-26.0, 19.2)],
}

FROM = re.compile(r"goal walk: from \((-?[\d.]+), (-?[\d.]+)\) to \((-?[\d.]+), (-?[\d.]+)\), ([\d.]+) s at heading (-?[\d.]+) deg")
OFF = re.compile(r"\((-?[\d.]+) s off the line\)")


def is_pokemon(b):
    if b["h"] <= 0 or b["w"] / b["h"] >= MAX_ASPECT:
        return False
    if (b.get("ground") or 0.0) < MIN_GRASS:
        return False
    if b["y"] >= BOTTOM_ROWS:
        return False
    if b["x"] >= MINIMAP_LEFT and b["y"] >= MINIMAP_TOP:
        return False
    if 800 <= b["y"] <= 860 and b["w"] <= 16 and b["h"] <= 16:
        return False
    if 470 <= b["x"] <= 500 and 770 <= b["y"] <= 790 and b["w"] <= 50 and b["h"] <= 50:
        return False
    return True


def ground(b):
    u, v = b["x"] + b["w"] / 2, b["y"] + b["h"]
    nearest, farthest = FOCAL * SHORTEST / b["h"], FOCAL * TALLEST / b["h"]
    slope = (v - CY) / FOCAL
    dip = math.sin(PITCH) + slope * math.cos(PITCH)
    if dip <= MIN_DIP:
        from_camera, depth = nearest * math.cos(PITCH), nearest
    else:
        fc = HEIGHT * (math.cos(PITCH) - slope * math.sin(PITCH)) / dip
        d = fc * math.cos(PITCH) + HEIGHT * math.sin(PITCH)
        kept = min(farthest, max(nearest, d))
        from_camera, depth = fc * kept / d, kept
    return from_camera - BEHIND, (u - CX) * depth / FOCAL


def straights(run):
    """The goal walk's straights: start unix ms, from, to, heading, and (unix ms, off) anchors."""
    out, end_ms = [], None
    for line in open(os.path.join(run, "watch_log.jsonl")):
        d = json.loads(line)
        text = d["line"]
        if "to_rock_spot" not in text:
            continue
        m = FROM.search(text)
        if m:
            fx, fy, tx, ty, _, h = map(float, m.groups())
            out.append({"t": d["unix_ms"], "from": (fx, fy), "to": (tx, ty), "heading": h, "off": []})
        elif out and end_ms is None:
            o = OFF.search(text)
            if o:
                out[-1]["off"].append((d["unix_ms"], float(o.group(1))))
            if "at the goal as reckoned" in text or "wild battle interrupted" in text or "failed" in text:
                end_ms = d["unix_ms"]
    for a, b in zip(out, out[1:]):
        a["end"] = b["t"]
    if out:
        out[-1]["end"] = end_ms or out[-1]["t"] + 10000
    return out


def off_at(s, t):
    pts = [(s["t"], 0.0)] + s["off"]
    best = pts[0][1]
    for (t0, o0), (t1, o1) in zip(pts, pts[1:]):
        if t0 <= t <= t1:
            return o0 + (o1 - o0) * (t - t0) / max(1.0, t1 - t0)
        if t > t1:
            best = o1
    return best


def on_route(route, x, y):
    """(leg, along, side) of a plane place on the route: its nearest straight."""
    best = None
    for i, ((ax, ay), (bx, by)) in enumerate(zip(route, route[1:])):
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy)
        ux, uy = dx / length, dy / length
        along = (x - ax) * ux + (y - ay) * uy
        side = (x - ax) * uy - (y - ay) * ux
        gap = abs(side) + max(0.0, -along) + max(0.0, along - length)
        if best is None or gap < best[0]:
            best = (gap, i, along, side)
    return best[1:]


def sightings(run):
    route = ROUTES["99.57" if "-99.57-" in run else "99.58"]
    walk = straights(run)
    index = [json.loads(l) for l in open(os.path.join(run, "frames/index.jsonl"))]
    # unix ms from daemon ms, by the frame index's pairs
    pairs = [(f["t_ms"], f["unix_ms"]) for f in index]
    shift = sorted(u - t for t, u in pairs)[len(pairs) // 2]
    found = []
    for line in open(os.path.join(run, "wire.jsonl")):
        d = json.loads(line)
        m = d["msg"]
        if m.get("method") != "frame":
            continue
        probe = m["params"]["probes"].get("sv.meadow_pokemon")
        if not probe:
            continue
        u = d["t_ms"] + shift
        legs = [i for i, s in enumerate(walk) if s["t"] + 300 <= u <= s["end"]]
        if not legs:
            continue
        s = walk[legs[0]]
        (fx, fy), (tx, ty) = s["from"], s["to"]
        length = math.hypot(tx - fx, ty - fy)
        h = math.radians(s["heading"])
        fwd, right = (math.sin(h), math.cos(h)), (math.cos(h), -math.sin(h))
        along = min(length, (u - s["t"] - 300) / 1000.0)
        side_off = off_at(s, u)
        px = fx + along * fwd[0] + side_off * right[0]
        py = fy + along * fwd[1] + side_off * right[1]
        for b in probe.get("blobs", []):
            if not is_pokemon(b):
                continue
            ahead, side = ground(b)
            if math.hypot(ahead, side) > FAR_S:
                continue
            x = px + ahead * fwd[0] + side * right[0]
            y = py + ahead * fwd[1] + side * right[1]
            leg, on, off = on_route(route, x, y)
            found.append({"leg": leg, "along": on, "side": off, "t": u})
    return walk, found


def cluster(found):
    groups = []
    for f in found:
        for g in groups:
            if g["leg"] == f["leg"] and math.hypot(g["along"] - f["along"], g["side"] - f["side"]) <= SAME_S:
                n = g["n"]
                g["along"] = (g["along"] * n + f["along"]) / (n + 1)
                g["side"] = (g["side"] * n + f["side"]) / (n + 1)
                g["n"] = n + 1
                break
        else:
            groups.append({"leg": f["leg"], "along": f["along"], "side": f["side"], "n": 1})
    return [g for g in groups if g["n"] >= LEAST_FRAMES]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", help="write the Pokémon seen here")
    a = ap.parse_args()
    runs = sorted(
        r
        for r in glob.glob(os.path.join(RUNS, "*-99.5[78]-*testing-*"))
        if os.path.exists(os.path.join(r, "watch_log.jsonl"))
    )
    every = []
    for run in runs:
        walk, found = sightings(run)
        groups = cluster(found)
        name = os.path.basename(run)
        legs = len(walk)
        print(f"{name}: {legs} straights, {len(found)} sightings, {len(groups)} Pokémon")
        for g in groups:
            print(f"  leg {g['leg']} along {g['along']:5.1f} s, {g['side']:+5.1f} s {'right' if g['side'] > 0 else 'left'}, {g['n']} frames")
            every.append(dict(g, run=name))
    left = sum(1 for g in every if g["side"] < 0)
    print(f"all: {len(every)} Pokémon, {left} left of the line, {len(every) - left} right")
    for leg in range(6):
        gs = [g for g in every if g["leg"] == leg]
        if gs:
            sides = sorted(round(g["side"], 1) for g in gs)
            print(f"  leg {leg}: {len(gs)}, sides {sides}")
    if a.json:
        by_run = {}
        for g in every:
            by_run.setdefault(g["run"], []).append(
                {"leg": g["leg"], "along": round(g["along"], 1), "side": round(g["side"], 1), "frames": g["n"]}
            )
        about = (
            "Wild Pokémon the Meadow reader saw on 99.57/99.58 console runs' to_rock_spot, placed on "
            "the goal walk's five-point route: leg (straight 0-5), along (s from its start), side (s "
            "right of it). Written by dev/sv/herd_sightings.py."
        )
        with open(a.json, "w") as f:
            f.write("{\n \"about\": " + json.dumps(about, ensure_ascii=False) + ",\n \"runs\": {\n")
            f.write(",\n".join(
                "  " + json.dumps(name) + ": [\n" + ",\n".join("   " + json.dumps(g) for g in gs) + "\n  ]"
                for name, gs in by_run.items()
            ))
            f.write("\n }\n}\n")


if __name__ == "__main__":
    main()

"""Why the Area Zero landmark fix fails (WIP): the 99.58 pictures range windows and bearings over the fix_error test placements.

  python3 dev/sv/look_round_geometry.py PLANE.json
"""
import json, math, random, sys
p = json.load(open(sys.argv[1]))
L = {l["id"]: (l["x"], l["y"]) for l in p["landmarks"]}
# plan pictures' range windows (s) and held-out hit rates
W = {"big-tree": (10, 25, 0.82), "ledge-tree": (0, 50, 0.62), "stone-arch": (50, 70, 0.98)}
def brg(a, b): return math.degrees(math.atan2(b[0]-a[0], b[1]-a[1]))
def wrap(d): return (d+180) % 360 - 180
rnd = random.Random(1)
n = 2000; cnt = {0: 0, 1: 0, 2: 0, 3: 0}; sep30 = 0; seps = []
for _ in range(n):
    bx, by = -15 + rnd.uniform(-6, 6), 15 + rnd.uniform(-6, 6)
    x, y = bx + rnd.uniform(-3, 3), by + rnd.uniform(-3, 3)
    inwin = [k for k, (lo, hi, _) in W.items() if lo <= math.dist((x, y), L[k]) <= hi]
    cnt[len(inwin)] += 1
    if len(inwin) >= 2:
        b = [brg((x, y), L[k]) for k in inwin]
        s = max(abs(wrap(a - c)) for a in b for c in b); seps.append(s); sep30 += s >= 30
print("fix_error placements: landmarks inside their range window:", {k: round(v/n, 2) for k, v in cnt.items()})
seps.sort()
print("with >=2 in window: bearing spread median %.1f deg, p90 %.1f, >=30 deg: %d/%d" % (seps[len(seps)//2], seps[len(seps)*9//10], sep30, len(seps)))
for wid in ["at-rim-boulder", "big-tree-gap", "rock-item-spot"]:
    w = next(v for v in p["waypoints"] if v["id"] == wid); q = (w["x"], w["y"])
    print(wid, {k: (round(math.dist(q, L[k]), 1), round(brg(q, L[k]))) for k in W})

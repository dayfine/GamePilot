"""Fit straight legs to a padbridge recording of a free-camera ride (SwSh Wild Area).

usage: fit_route.py RECORDING.tsv FROM_S TO_S [EPS]

Dead-reckons the player from the recorded sticks: the left stick moves the player relative to
the camera (bike speed = 1 unit per second), and the right stick's x turns the camera at
CAMERA_DEG_PER_S. Prints the standing camera turn before the ride, then legs [angle, ms] in the
camera frame at the start of the ride, simplified with Ramer-Douglas-Peucker (EPS in riding
seconds, default 0.4).

The camera follows a riding bike, so turns made during the ride read larger than the net change
and the fitted angles are a first guess: check each leg's end against the user's frames.
"""
import math
import sys

CAMERA_DEG_PER_S = 1000 / 10.8  # Camera_turn.ms_per_deg
STICK_DEADZONE = 0.2


def read_rows(path):
    rows = []
    for line in open(path):
        if line.startswith("#"):
            continue
        f = line.rstrip("\n").split("\t")
        rows.append((int(f[0]) / 1000, float(f[1]), float(f[2]), float(f[3])))
    return rows


def dead_reckon(rows, t0, t1):
    x = y = yaw = 0.0
    ride_yaw = None
    pts = [(0.0, 0.0, t0)]
    for (t, lx, ly, rx), (t2, *_) in zip(rows, rows[1:]):
        if t2 <= t0 or t >= t1:
            continue
        t, t2 = max(t, t0), min(t2, t1)
        yaw += rx * CAMERA_DEG_PER_S * (t2 - t)
        m = math.hypot(lx, ly)
        if m > STICK_DEADZONE:
            if ride_yaw is None:
                ride_yaw = yaw
            h = math.radians(yaw + math.degrees(math.atan2(lx, ly)))
            x += m * (t2 - t) * math.sin(h)
            y += m * (t2 - t) * math.cos(h)
            pts.append((x, y, t2))
    return pts, (ride_yaw if ride_yaw is not None else yaw), yaw


def rdp(p, eps):
    if len(p) < 3:
        return p
    (ax, ay, _), (bx, by, _) = p[0], p[-1]
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy) or 1e-9
    d = [abs(dy * (q[0] - ax) - dx * (q[1] - ay)) / length for q in p[1:-1]]
    i = max(range(len(d)), key=d.__getitem__)
    if d[i] > eps:
        return rdp(p[: i + 2], eps)[:-1] + rdp(p[i + 1 :], eps)
    return [p[0], p[-1]]


def main(argv):
    path, t0, t1 = argv[1], float(argv[2]), float(argv[3])
    eps = float(argv[4]) if len(argv) > 4 else 0.4
    pts, ride_yaw, yaw = dead_reckon(read_rows(path), t0, t1)
    print(f"standing turn before the ride: {ride_yaw:.0f} deg; turns during the ride: {yaw - ride_yaw:.0f} deg")
    print("legs [angle, ms] in the camera frame at the start of the ride:")
    for a, b in zip(rdp(pts, eps), rdp(pts, eps)[1:]):
        h = math.degrees(math.atan2(b[0] - a[0], b[1] - a[1])) - ride_yaw
        h = (h + 180) % 360 - 180
        ms = math.hypot(b[0] - a[0], b[1] - a[1]) * 1000
        print(f"  [{round(h / 5) * 5}, {round(ms / 100) * 100}]   (t {a[2]:.1f}-{b[2]:.1f} s)")


if __name__ == "__main__":
    main(sys.argv)

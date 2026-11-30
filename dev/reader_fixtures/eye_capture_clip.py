"""Cuts clips of an eye capture ([core.gray_pixels@1] frames) out of a run's
wire log, for the eye template cut's tests.

  python3 eye_capture_clip.py WIRE PROBE X,Y,W,H OUT FROM_MS-TO_MS...

WIRE is a run's wire.jsonl; PROBE the capture probe's id (for
bdsp.static_rng's pedestal, bdsp_eye_player.capture; in the Mystery Space,
bdsp_eye_chamber.capture). Since the cut locates the eye in one large box
(192x281 pixels at 1080p), a clip of the whole box is a fixture for the
locate step too. Each frame the daemon
sent (a frame repeated with the same seq is kept once) whose t_ms lies in one
of the FROM_MS-TO_MS ranges is cropped to the X,Y,W,H rectangle of the
capture's pixels. OUT.pgm gets the crops stacked top to bottom (one binary PGM,
W wide and H times the frames tall) and OUT.times one t_ms per line, in the
same order. Standard library only.
"""

import base64
import json
import sys


def frames(wire, probe):
    last = None
    with open(wire, encoding="utf-8") as f:
        for line in f:
            msg = json.loads(line)["msg"]
            if msg.get("method") != "frame":
                continue
            params = msg["params"]
            p = params["probes"].get(probe)
            if p is None or params["seq"] == last:
                continue
            last = params["seq"]
            yield params["t_ms"], p["width"], base64.b64decode(p["pixels"])


def crop(pixels, width, x, y, w, h):
    return b"".join(
        pixels[(y + r) * width + x : (y + r) * width + x + w] for r in range(h)
    )


def main(argv):
    wire, probe, rect, out = argv[:4]
    x, y, w, h = (int(v) for v in rect.split(","))
    ranges = [tuple(float(v) for v in r.split("-")) for r in argv[4:]]
    kept = [
        (t, crop(pixels, width, x, y, w, h))
        for t, width, pixels in frames(wire, probe)
        if any(a <= t <= b for a, b in ranges)
    ]
    with open(out + ".pgm", "wb") as f:
        f.write(b"P5\n%d %d\n255\n" % (w, h * len(kept)))
        for _, image in kept:
            f.write(image)
    with open(out + ".times", "w", encoding="utf-8") as f:
        for t, _ in kept:
            f.write("%.1f\n" % t)
    print("%d frames" % len(kept))


if __name__ == "__main__":
    main(sys.argv[1:])

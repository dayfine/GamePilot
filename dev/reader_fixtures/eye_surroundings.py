"""Cuts the surroundings of the player's eye out of a full-resolution still,
as the gray pixels of the eye cut's one large capture box, for the eye
template cut's tests.

  python3 eye_surroundings.py STILL X,Y,W,H OUT.pgm [WIRE PROBE CX,CY]

STILL is a 1920x1080 frame (PNG); X,Y,W,H the capture box in its pixels.
OUT.pgm gets the box's pixels as 8-bit gray (BT.601 weights, as the daemon's
OpenCV BGR2GRAY). With WIRE, PROBE and CX,CY, the gray levels are first
matched to a capture recorded at another moment: a gain and offset, fitted by
least squares, that take the still's pixels under the capture's first frame
(PROBE's [core.gray_pixels@1] frames in the run's wire.jsonl, whose top-left
corner is CX,CY of the still) to that frame's. The capture card's levels drift
between moments; the test pastes the capture's frames over the surroundings.

Needs Pillow (uv run --with pillow python3 eye_surroundings.py ...).
"""

import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from eye_capture_clip import frames  # noqa: E402


def gray(still, x, y, w, h):
    rgb = Image.open(still).convert("RGB")
    out = bytearray()
    for r in range(y, y + h):
        for c in range(x, x + w):
            red, green, blue = rgb.getpixel((c, r))
            out.append(min(255, int(0.299 * red + 0.587 * green + 0.114 * blue + 0.5)))
    return out


def fit(xs, ys):
    n = len(xs)
    mx = sum(xs) / n
    my = sum(ys) / n
    sxx = sum((a - mx) ** 2 for a in xs)
    sxy = sum((a - mx) * (b - my) for a, b in zip(xs, ys))
    gain = sxy / sxx
    return gain, my - gain * mx


def main(argv):
    still, rect, out = argv[:3]
    x, y, w, h = (int(v) for v in rect.split(","))
    pixels = gray(still, x, y, w, h)
    if len(argv) > 3:
        wire, probe, corner = argv[3:6]
        cx, cy = (int(v) for v in corner.split(","))
        _, fw, first = next(frames(wire, probe))
        fh = len(first) // fw
        under = gray(still, cx, cy, fw, fh)
        gain, offset = fit(list(under), list(first))
        pixels = bytearray(
            max(0, min(255, int(gain * v + offset + 0.5))) for v in pixels
        )
        print("gain %.3f offset %.1f" % (gain, offset))
    with open(out, "wb") as f:
        f.write(b"P5\n%d %d\n255\n" % (w, h))
        f.write(bytes(pixels))


if __name__ == "__main__":
    main(sys.argv[1:])

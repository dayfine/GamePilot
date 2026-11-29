"""Draws BDSP's yellow Paralysis pill over a console capture of its light blue
Sleep pill, for the foe status reader's tests while no capture of a paralysed
foe exists.

  python3 bdsp_status_badge.py IN OUT

IN is a 1920x1080 capture with the foe asleep, its Sleep pill fully shown in
place of the foe's level; OUT is IN with that pill recoloured as the Paralysis
pill, the frame's size unchanged.

Where the colours come from: the badge art of both pills (Bulbapedia's
AsleepIC_BDSP.png and ParalysisIC_BDSP.png, 132x32, via
web.archive.org/web/2025id_/https://archives.bulbagarden.net/media/upload/
f/f9/AsleepIC_BDSP.png and 2/2d/ParalysisIC_BDSP.png). ASLEEP's fill is
(134, 196, 255), PARALYSIS's (255, 207, 0), both with dark (32, 32, 32) icon
and text. On console A's capture card the Sleep pill's fill reads
(146, 209, 255) (2026-11-29 Latios capture): red and green about 8% over the
art, blue clipped. The Paralysis fill is taken through the same gain:
(255, 221, 0).

Each pixel of the pill box is split into the three colours the pill is made
of on screen, the Sleep fill, the plate's white (248, 248, 248) and the text's
dark (36, 36, 40), by solving p = a*fill + w*white + d*dark, and put back
together with the Paralysis fill: the pill's text, the plate's level showing
through it as it fades and the capture's blur all stay as captured.

Needs Pillow (uv run --with pillow python3 bdsp_status_badge.py ...).
"""

import sys

from PIL import Image

# The bdsp_foe_slp / bdsp_foe_par box (Battle_hud), 2 px more each side.
BOX = (1705, 66, 1882, 116)
SLEEP_FILL = (146, 209, 255)
PARALYSIS_FILL = (255, 221, 0)
WHITE = (248, 248, 248)
DARK = (36, 36, 40)


def clamp(v):
    return max(0, min(255, round(v)))


def det3(m):
    return (
        m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
        - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
        + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
    )


def solve(basis, p):
    """Weights (a, w, d) with p = a*basis[0] + w*basis[1] + d*basis[2]."""
    cols = list(basis)
    m = [[cols[j][i] for j in range(3)] for i in range(3)]
    d = det3(m)
    weights = []
    for k in range(3):
        mk = [[p[i] if j == k else m[i][j] for j in range(3)] for i in range(3)]
        weights.append(det3(mk) / d)
    return weights


def recolour(p):
    a, w, d = solve((SLEEP_FILL, WHITE, DARK), p)
    return tuple(
        clamp(a * PARALYSIS_FILL[i] + w * WHITE[i] + d * DARK[i]) for i in range(3)
    )


def main(argv):
    src, out = argv
    image = Image.open(src).convert("RGB")
    left, top, right, bottom = BOX
    for y in range(top, bottom):
        for x in range(left, right):
            image.putpixel((x, y), recolour(image.getpixel((x, y))))
    image.save(out, "PNG")


if __name__ == "__main__":
    main(sys.argv[1:])

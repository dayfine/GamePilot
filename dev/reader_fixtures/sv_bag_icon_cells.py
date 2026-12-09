"""Records the colours of SV's Bag item icons for Sv_readers.Battle_bag_icons:
for each ITEM, the mean colour of each 8x8 cell of the icon grid that lies
inside the icon on FRAME's ROW (the Bag's list, rows 81 px apart), in 1080p
game pixels; cells over the background are left out, so a row reads the same
lit or not.

  python3 sv_bag_icon_cells.py OUT.json ITEM=FRAME:ROW ...
  python3 dev/lint/fmt_json.py OUT.json

The asset was written from console A's frames of Violet's overworld Bag
(potion, super_potion, revive and ether, rows 0 to 3, a 1080p capture), of
Scarlet's battle Bag (full_heal, row 2, a 640-wide run frame) and of Violet's
overworld Medicine pocket (antidote, row 3, a 1080p capture of 2026-12-09,
cursor on row 0), the last appended to the asset.

A frame narrower than 1920 is scaled up first. The icon is told from the row's
background (sampled left of the icon, x 274 to 278) by a colour difference of
more than 70, its holes filled and its edge eroded by a pixel; a cell counts
when 90% of it is icon. Needs Pillow and numpy
(uv run --with pillow --with numpy python3 sv_bag_icon_cells.py ...).
"""

import json
import sys

import numpy as np
from PIL import Image

# The grid, as Battle_bag_icons reads it: 4 columns from x 283 and 6 rows from
# 16 px under the row's top (y 178 + 81 * row), 8 px cells.
COLS = [283, 291, 299, 307]
ROWS = [16, 24, 32, 40, 48, 56]
CELL = 8
ROW_TOP, ROW_STEP = 178, 81
# The icon's crop around the grid, and where the background is sampled.
X0, X1, DY0, DY1 = 281, 319, 14, 68
BG_X0, BG_X1, BG_DY0, BG_DY1 = 274, 279, 45, 72
DIFF, INSIDE = 70, 0.9


def frame(path):
    im = Image.open(path).convert("RGB")
    if im.size != (1920, 1080):
        im = im.resize((1920, 1080), Image.BILINEAR)
    return np.asarray(im).astype(float)


def fill_holes(mask):
    h, w = mask.shape
    outside = np.zeros((h + 2, w + 2), bool)
    free = np.ones((h + 2, w + 2), bool)
    free[1:-1, 1:-1] = ~mask
    stack = [(0, 0)]
    while stack:
        y, x = stack.pop()
        if 0 <= y < h + 2 and 0 <= x < w + 2 and free[y, x] and not outside[y, x]:
            outside[y, x] = True
            stack += [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]
    return ~outside[1:-1, 1:-1]


def erode(mask):
    p = np.pad(mask, 1)
    out = np.ones_like(mask)
    for dy in range(3):
        for dx in range(3):
            out &= p[dy : dy + mask.shape[0], dx : dx + mask.shape[1]]
    return out


def icon_mask(im, top):
    crop = im[top + DY0 : top + DY1, X0:X1]
    bg = np.median(im[top + BG_DY0 : top + BG_DY1, BG_X0:BG_X1].reshape(-1, 3), 0)
    return erode(fill_holes(np.abs(crop - bg).sum(2) > DIFF))


def cells(path, row):
    im = frame(path)
    top = ROW_TOP + ROW_STEP * row
    mask = icon_mask(im, top)
    out = []
    for i, dy in enumerate(ROWS):
        for j, x in enumerate(COLS):
            inside = mask[dy - DY0 : dy - DY0 + CELL, x - X0 : x - X0 + CELL]
            if inside.mean() >= INSIDE:
                box = im[top + dy : top + dy + CELL, x : x + CELL].reshape(-1, 3)
                rgb = [round(float(c), 1) for c in box.mean(0)]
                out.append({"row": i, "col": j, "rgb": rgb})
    return out


def main(out, specs):
    items = []
    for spec in specs:
        item, _, where = spec.partition("=")
        path, _, row = where.rpartition(":")
        items.append({"item": item, "cells": cells(path, int(row))})
    with open(out, "w") as f:
        json.dump({"items": items}, f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])

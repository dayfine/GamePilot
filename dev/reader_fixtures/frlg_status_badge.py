"""Draws a FireRed/LeafGreen status badge on the wild foe's HP box of a native
mGBA battle frame (240x160), as the game draws it, for the foe status reader's
tests when no capture of that status exists.

  python3 frlg_status_badge.py ELEMENTS OUT STATUS IMAGE...

ELEMENTS is pret pokefirered's graphics/battle_interface/healthbox_elements.png
(the battle interface tiles, in PokemonSimulation's external/pokefirered).
STATUS is one of PSN, PAR, SLP, FRZ, BRN. Each IMAGE (a frame with a healthy
foe's singles HP box) is written to OUT/<image name>-<status in lower case>.png.

What the game does (pokefirered src/battle_interface.c,
UpdateStatusIconInHealthbox, for the opponent in a singles battle):

- the foe's healthbox is a 64x32 sprite centred at (44, 30)
  (InitBattlerHealthboxCoords), so its top-left is (12, 14);
- the three badge tiles B_INTERFACE_GFX_STATUS_<S>_BATTLER1 go to healthbox
  tiles 0x11..0x13: screen x 20..43, y 30..37. Their pixels use healthbox.pal:
  colour 2 the cream (255, 255, 222), 3 the shade (222, 213, 180), and 13 the
  status colour, set from sStatusIconColors (PAR RGB(23, 23, 3), SLP
  RGB(20, 20, 17), PSN RGB(24, 12, 24), FRZ RGB(17, 22, 28), BRN
  RGB(28, 14, 10));
- the HP bar sprite's first tile (the "HP" label's left half, x 35..42) becomes
  transparent, so the badge shows through, and its second (x 43..50) becomes
  B_INTERFACE_GFX_HP_BAR_LEFT_BORDER, in the elements' own palette; where
  either is transparent the healthbox shows: the badge, or the box's cream;
- a caught species' Poké Ball mark, inside the same tiles, is gone.

Colours are 15-bit GBA colours shown as mGBA shows them: each 5-bit channel v
becomes (v << 3) | (v >> 2), as the frames' own colours are (cream reads
(255, 255, 222), the shade (222, 214, 181)).

Needs Pillow (uv run --with pillow python3 frlg_status_badge.py ...).
"""

import os
import sys

from PIL import Image

BADGE_TILES = {"PSN": 71, "PAR": 74, "SLP": 77, "FRZ": 80, "BRN": 83}
STATUS_COLOURS = {
    "PSN": (24, 12, 24),
    "PAR": (23, 23, 3),
    "SLP": (20, 20, 17),
    "FRZ": (17, 22, 28),
    "BRN": (28, 14, 10),
}
HP_BAR_LEFT_BORDER = 65
BADGE_X, BADGE_Y = 20, 30
BADGE_END_X = BADGE_X + 3 * 8
HP_LABEL_X = 35
TILES_PER_ROW = 40
TILE = 8


def gba(v5):
    return (v5 << 3) | (v5 >> 2)


def from_pal(rgb8):
    return tuple(gba(v >> 3) for v in rgb8)


HEALTHBOX = {2: from_pal((255, 255, 222)), 3: from_pal((222, 213, 180))}


def tile_pixel(elements, tile, x, y):
    tx = (tile % TILES_PER_ROW) * TILE
    ty = (tile // TILES_PER_ROW) * TILE
    return elements.getpixel((tx + x, ty + y)) & 15


def draw_badge(frame, elements, status):
    colours = dict(HEALTHBOX)
    colours[13] = tuple(gba(v) for v in STATUS_COLOURS[status])
    first = BADGE_TILES[status]
    for i in range(3):
        for y in range(TILE):
            for x in range(TILE):
                n = tile_pixel(elements, first + i, x, y)
                frame.putpixel((BADGE_X + i * TILE + x, BADGE_Y + y), colours[n])


def draw_left_border(frame, elements):
    palette = elements.getpalette()
    x0 = HP_LABEL_X + TILE
    for y in range(TILE):
        for x in range(TILE):
            n = tile_pixel(elements, HP_BAR_LEFT_BORDER, x, y)
            if n:
                colour = from_pal(palette[3 * n : 3 * n + 3])
            elif x0 + x < BADGE_END_X:
                continue
            else:
                colour = HEALTHBOX[2]
            frame.putpixel((x0 + x, BADGE_Y + y), colour)


def main():
    elements_path, out, status = sys.argv[1:4]
    elements = Image.open(elements_path)
    os.makedirs(out, exist_ok=True)
    for image in sys.argv[4:]:
        frame = Image.open(image).convert("RGB")
        draw_badge(frame, elements, status)
        draw_left_border(frame, elements)
        name = os.path.splitext(os.path.basename(image))[0]
        frame.save(os.path.join(out, "%s-%s.png" % (name, status.lower())))


if __name__ == "__main__":
    main()

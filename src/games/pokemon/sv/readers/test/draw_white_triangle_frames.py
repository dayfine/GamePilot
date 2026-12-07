"""Draws made-up 1920 x 1080 frames for Sv_readers.White_triangle's fixture
(regen_fixture.sh): no capture of the Levincia gym's hide-and-seek has been
read here yet, so these stand in until one is.

  triangle-dark.png     the template (assets/templates/white_triangle.png)
                        laid over a dark scene inside the reader's box, as
                        PokemonSV_AutoStory_Segment_22.cpp's checkpoint 52
                        expects it at the top right
  triangle-sky.png      the same over a light blue sky
  no-triangle.png       the dark scene alone
  white-square.png      a filled white 15 x 16 square in the box: the
                        triangle's size, but not its shape

  python3 draw_white_triangle_frames.py TEMPLATE OUT

Needs Pillow (uv run --with pillow python3 draw_white_triangle_frames.py ...).
"""

import os
import sys

from PIL import Image

WIDTH, HEIGHT = 1920, 1080
DARK = (34, 36, 48)
SKY = (120, 156, 196)
# The template's top left: the box is x 1816 to 1843, y 31 to 58.
AT = (1822, 36)


def scene(colour):
    return Image.new("RGB", (WIDTH, HEIGHT), colour)


def with_triangle(template, colour):
    image = scene(colour)
    image.paste(template, AT, template)
    return image


def main():
    template = Image.open(sys.argv[1]).convert("RGBA")
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    with_triangle(template, DARK).save(os.path.join(out, "triangle-dark.png"))
    with_triangle(template, SKY).save(os.path.join(out, "triangle-sky.png"))
    scene(DARK).save(os.path.join(out, "no-triangle.png"))
    square = scene(DARK)
    square.paste((255, 255, 255), (AT[0], AT[1], AT[0] + 15, AT[1] + 16))
    square.save(os.path.join(out, "white-square.png"))


if __name__ == "__main__":
    main()

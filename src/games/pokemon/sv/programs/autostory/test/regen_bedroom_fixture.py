"""Rebuild bedroom.probes.jsonl from synthetic images using the daemon's offline tool.

From the repository root:
    uv run --with pillow python src/games/pokemon/sv/programs/autostory/test/regen_bedroom_fixture.py \
        daemon/build/probe_images third_party/Packages/Resources
"""

import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image

PROMPT = {"x": 0.435, "y": 0.912, "w": 0.046, "h": 0.047}
CASES = [
    ("movie", None, 858),
    ("stick", "LStick.png", 858),
    ("other", "WhiteButtonB.png", 858),
    ("edge", "LStick.png", 835),
]


def measure(tool, buttons, folder, width, height):
    scale = width / 1920
    probe = {
        "id": "sv.bedroom.l_stick",
        "kind": "core.find@1",
        "box": PROMPT,
        "delivery": "every",
        "filters": [{"min": [128, 128, 128], "max": [255, 255, 255]}],
        "min_area": 50 / scale**2,
        "template": "LStick.png",
    }
    (folder / "spec.json").write_text(json.dumps({"probes": [probe]}))
    names = []
    for case, glyph, x in CASES:
        image = Image.new("RGB", (width, height), (28, 32, 40))
        if glyph:
            with Image.open(buttons / glyph) as png:
                g = png.convert("RGBA")
            size = round(g.width * scale), round(g.height * scale)
            g = g.resize(size, Image.Resampling.LANCZOS)
            image.paste(g, (round(x * scale), round(995 * scale)), g)
        name = f"{case}-{height}.png"
        image.save(folder / name)
        names.append(name)
    return subprocess.check_output(
        [tool, "--spec", "spec.json", "--viewport", "native", *names],
        cwd=folder,
        text=True,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("probe_images", type=Path)
    parser.add_argument("resources", type=Path)
    args = parser.parse_args()
    buttons = args.resources / "PokemonSV/Buttons"
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        shutil.copyfile(buttons / "LStick.png", folder / "LStick.png")
        lines = "".join(
            measure(args.probe_images.resolve(), buttons, folder, width, height)
            for width, height in [(1920, 1080), (1280, 720)]
        )
    Path(__file__).with_name("bedroom.probes.jsonl").write_text(lines)


if __name__ == "__main__":
    main()

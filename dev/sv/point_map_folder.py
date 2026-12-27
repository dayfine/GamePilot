#!/usr/bin/env python3
"""Writes a section's point maps as the folder that Sv_walk_live.Point_map_files reads.

    point_map_folder.py MAPS.npz FOLDER

MAPS.npz holds, for each map, `NAME/points` (n x 3, in run-seconds) and `NAME/descriptors` (n x 128), and in `maps` a
JSON list of where each lies: name, source, right, ahead, turn, tilt, scale. FOLDER gets maps.json, NAME.points and
NAME.descriptors. Maps are made from pictures, so the folder stays outside the repo.
"""

import argparse
import json
import os

import numpy as np

FOCAL = 420 / 640  # of the picture's width, as scene_points.py takes it
KEPT = ("name", "source", "right", "ahead", "turn", "tilt")


def write(npz_path: str, folder: str) -> int:
    """How many maps were written."""
    with np.load(npz_path, allow_pickle=False) as held:
        maps = json.loads(str(held["maps"]))
        os.makedirs(folder)
        for m in maps:
            if m["scale"] != 1:
                raise ValueError(f"{m['name']}: its points are not in run-seconds (scale {m['scale']})")
            for kind, numbers in (("points", "<f4"), ("descriptors", "u1")):
                held[f"{m['name']}/{kind}"].astype(numbers).tofile(os.path.join(folder, f"{m['name']}.{kind}"))
    with open(os.path.join(folder, "maps.json"), "w", encoding="utf-8") as fh:
        json.dump({"focal": FOCAL, "maps": [{k: m[k] for k in KEPT} for m in maps]}, fh, indent=1)
    return len(maps)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("npz")
    p.add_argument("folder", help="a new folder")
    args = p.parse_args()
    print(write(args.npz, args.folder), "maps")


if __name__ == "__main__":
    main()

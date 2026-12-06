"""sv_map_stitch.py on synthetic tiles: 1080p map shots cut from
mesagoza_cortondo.pgm scaled up to the closest zoom, with jittered pans,
fake UI over the masked boxes, a fake centre cursor and noise. The stitch must
find every pan within 1.5 px and give back the reference map.

  python3 -m unittest dev/maps/test_sv_map_stitch.py   (needs numpy and cv2)
"""

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import sv_map_capture  # noqa: E402
import sv_map_stitch  # noqa: E402

REFERENCE = os.path.join(HERE, "..", "..", "src", "games", "pokemon", "sv", "assets", "maps", "mesagoza_cortondo.pgm")


def fake_shot(world, x, y, rng):
    """A 1080p shot of the map with its window's top-left at world (x, y)."""
    wx, wy, ww, wh = sv_map_stitch.WINDOW
    frame = np.full((1080, 1920), 200, np.float32)
    frame[wy : wy + wh, wx : wx + ww] = world[y : y + wh, x : x + ww]
    for bx, by, bw, bh in sv_map_stitch.MASKS:
        frame[by : by + bh, bx : bx + bw] = rng.integers(0, 256, (bh, bw))
    cv2.circle(frame, (960, 540), 60, 255, 12)
    frame += rng.normal(0, 3, frame.shape)
    gray = np.clip(frame, 0, 255).astype(np.uint8)
    return cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)


class StitchTest(unittest.TestCase):
    def test_synthetic_grid(self):
        reference = cv2.imread(REFERENCE, cv2.IMREAD_UNCHANGED)
        world = cv2.resize(reference, None, fx=1 / 0.462, fy=1 / 0.462, interpolation=cv2.INTER_CUBIC)
        rng = np.random.default_rng(7)
        cols, rows = 5, 2
        order = sv_map_capture.serpentine(cols, rows)
        truth = []
        with tempfile.TemporaryDirectory() as folder:
            tiles = []
            for index, (col, row) in enumerate(order):
                x = 40 + col * 640 + int(rng.integers(-20, 21))
                y = 400 - row * 320 + int(rng.integers(-20, 21))
                truth.append((x, y))
                name = f"t{index}.png"
                cv2.imwrite(os.path.join(folder, name), fake_shot(world, x, y, rng))
                tiles.append({"file": name, "col": col, "row": row})
            with open(os.path.join(folder, "grid.json"), "w") as f:
                json.dump({"cols": cols, "rows": rows, "tiles": tiles}, f)
            out = os.path.join(folder, "map.pgm")
            with contextlib.redirect_stdout(io.StringIO()):
                positions = sv_map_stitch.main([folder, "--out", out])
            mosaic = sv_map_stitch.read_pgm(out)

        truth = np.array(truth, float)
        error = (positions - positions[0]) - (truth - truth[0])
        self.assertLess(np.abs(error).max(), 1.5)

        x0, y0 = np.round(truth.min(axis=0) * 0.462).astype(int)
        h, w = mosaic.shape
        expected = reference[y0 : y0 + h, x0 : x0 + w].astype(np.float32)
        inner = (slice(4, min(h, expected.shape[0]) - 4), slice(4, min(w, expected.shape[1]) - 4))
        self.assertLess(np.abs(mosaic[inner] - expected[inner]).mean(), 4.0)

    def test_serpentine(self):
        self.assertEqual(sv_map_capture.serpentine(3, 2), [(0, 0), (1, 0), (2, 0), (2, 1), (1, 1), (0, 1)])


if __name__ == "__main__":
    unittest.main()

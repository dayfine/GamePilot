#!/usr/bin/env python3
"""Tests for point_map_folder.py on made-up maps. Run: python3 dev/sv/test_point_map_folder.py"""

import json
import os
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import point_map_folder as pf

MAP = {"name": "a", "source": "made up", "right": 1.5, "ahead": -2.0, "turn": 33.0, "tilt": 12.5, "scale": 1.0, "points": 2}
POINTS = np.arange(6, dtype=np.float32).reshape(2, 3)
DESCRIPTORS = np.arange(256).astype(np.uint8).reshape(2, 128)


class FolderTest(unittest.TestCase):
    def written(self, **changed) -> str:
        base = tempfile.mkdtemp()
        npz, folder = os.path.join(base, "maps.npz"), os.path.join(base, "maps")
        np.savez(npz, **{"a/points": POINTS, "a/descriptors": DESCRIPTORS, "maps": json.dumps([{**MAP, **changed}])})
        pf.write(npz, folder)
        return folder

    def test_files(self):
        folder = self.written()
        with open(os.path.join(folder, "maps.json"), encoding="utf-8") as fh:
            told = json.load(fh)
        kept = {k: MAP[k] for k in ("name", "source", "right", "ahead", "turn", "tilt")}
        self.assertEqual(told, {"focal": 0.65625, "maps": [kept]})
        self.assertEqual(np.fromfile(os.path.join(folder, "a.points"), "<f4").tolist(), POINTS.ravel().tolist())
        self.assertEqual(np.fromfile(os.path.join(folder, "a.descriptors"), "u1").tolist(), DESCRIPTORS.ravel().tolist())

    def test_another_scale_is_refused(self):
        with self.assertRaises(ValueError):
            self.written(scale=1.2)


if __name__ == "__main__":
    unittest.main()

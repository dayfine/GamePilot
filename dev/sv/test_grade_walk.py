#!/usr/bin/env python3
"""Unit tests for dev/sv/grade_walk.py and dev/sv/sim_gate.py."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import grade_walk  # noqa: E402
import sim_gate  # noqa: E402


def write_fake_run(root: Path, result: str, lines: list[str]) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    (root / "run.json").write_text(json.dumps({"result": result}))
    (root / "story.log").write_text("\n".join(lines) + "\n")
    return root


class GradeWalkTests(unittest.TestCase):
    def test_clean_pass_meets_all_postconditions(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run = write_fake_run(
                Path(td) / "clean",
                "pass",
                [
                    "[Run] 99.90-station-2-to-3-by-legs #6 walk_to_station_3: start",
                    "leg 1 of 4, along the slope, down to the river, leads at 85; at 10000 ms the camera at 84, wall 90",
                    "leg 1 of 4, along the slope, down to the river, leads at 80; at 30000 ms the camera at 80, wall 85",
                    "leg 2 of 4, across the river, leads at 45; at 55000 ms the camera at 48, on bare ground",
                    "leg 3 of 4, past the tree, leads at 10; at 65000 ms the camera at 15, on grass",
                    "leg 4 of 4, to the huts, leads at -35; at 80000 ms the camera at -30, on grass",
                    "leg 4 of 4, to the huts, leads at -35; at 105000 ms the camera at -35, on grass",
                    "SV walk_to_station_3: a dialog box: the talk starts.",
                ],
            )
            m = grade_walk.grade_run(run)
            self.assertEqual(m["verdict"], "CLEAN_PASS")
            self.assertEqual(m["violations"], [])

    def test_dirty_pass_catches_wall_slams_and_backtrack(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run = write_fake_run(
                Path(td) / "dirty",
                "pass",
                [
                    "[Run] 99.90-station-2-to-3-by-legs #6 walk_to_station_3: start",
                    "leg 1 of 4, along the slope, down to the river, leads at 85; at 10000 ms the camera at 84",
                    "SV walk_to_station_3: Pokémon dodging: blocked (ground left 0.0001), turning from it to the left at -120 deg",
                    "leg 2 of 4, across the river, leads at 45; at 55000 ms the camera at 48",
                    "leg 3 of 4, past the tree, leads at 10; at 65000 ms the camera at 15",
                    "leg 4 of 4, to the huts, leads at -35; at 80000 ms the camera at -30",
                    "leg 3 of 4, past the tree, leads at 10; at 95000 ms the camera at 10",
                    "leg 4 of 4, to the huts, leads at -35; at 110000 ms the camera at -35",
                    "SV walk_to_station_3: a dialog box: the talk starts.",
                ],
            )
            m = grade_walk.grade_run(run)
            self.assertEqual(m["verdict"], "DIRTY_PASS")
            joined = " ".join(m["violations"])
            self.assertIn("L1 blocked", joined)
            self.assertIn("backtrack", joined)
            self.assertIn("blind left turn", joined)

    def test_catches_premature_leg3_transition(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run = write_fake_run(
                Path(td) / "early_l3",
                "fail",
                [
                    "[Run] 99.90-station-2-to-3-by-legs #6 walk_to_station_3: start",
                    "leg 1 of 4, along the slope, down to the river, leads at 85; at 10000 ms the camera at 84",
                    "leg 2 of 4, across the river, leads at 45; at 53000 ms the camera at 48",
                    "leg 3 of 4, past the tree, leads at 7; at 60000 ms the camera at 44",
                    "leg 4 of 4, to the huts, leads at -43; at 61400 ms the camera at 26",
                    "[Run] 99.90-station-2-to-3-by-legs #6 walk_to_station_3: failed: fell: fell off the path",
                ],
            )
            m = grade_walk.grade_run(run)
            self.assertEqual(m["verdict"], "FAIL")
            self.assertIsNotNone(m["first_wrong"])
            self.assertEqual(m["first_wrong"]["kind"], "early_leg3")


class SimGateTests(unittest.TestCase):
    def test_parse_and_diff_detects_regressions_and_new_falls(self) -> None:
        base_txt = (
            "1: at the huts at 29.0, 48.2 after 95 s; 0 battles, 0 dodges, 0 sharp\n"
            "2: off the known ground at 42.0, 14.0 after 50 s; 0 battles, 0 dodges, 0 sharp\n"
            "3: fell at 8.5, 4.9 after 8 s; 0 battles, 0 dodges, 0 sharp\n"
        )
        cand_txt = (
            "1: fell at 15.0, 4.0 after 18 s; 0 battles, 0 dodges, 0 sharp\n"
            "2: at the huts at 29.1, 48.3 after 98 s; 0 battles, 0 dodges, 0 sharp\n"
            "3: at the huts at 29.2, 48.1 after 101 s; 0 battles, 0 dodges, 0 sharp\n"
        )
        base = sim_gate.parse_sim_output(base_txt)
        cand = sim_gate.parse_sim_output(cand_txt)
        d = sim_gate.diff_runs(base, cand)
        self.assertEqual(d["improved"], [2, 3])
        self.assertEqual(d["regressed"], [1])
        self.assertEqual(d["new_falls"], [1])
        self.assertEqual(d["fixed_falls"], [3])


if __name__ == "__main__":
    unittest.main()

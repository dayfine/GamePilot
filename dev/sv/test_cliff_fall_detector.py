#!/usr/bin/env python3
"""Regression tests for live cliff-fall detection across recorded Area Zero runs."""

from __future__ import annotations

import json
import os
import unittest

import cv2
import numpy as np

RUNS_ROOT = os.path.expanduser("~/.local/share/gamepilot/runs")

# Matches Sv_readers.Walkable_ground / live player-anchor cliff-fall detector:
# player red backpack in lower-center torso anchor (y=105..165, x=130..190 at 320x180).
ANCHOR_Y0, ANCHOR_Y1 = 105, 165
ANCHOR_X0, ANCHOR_X1 = 130, 190
MISSING_FRAC = 0.0005
PRESENT_FRAC = 0.002
FALL_SCORE_THRESH = 10


def anchor_red_frac(bgr: np.ndarray) -> float:
    small = cv2.resize(bgr, (320, 180))
    hsv = cv2.cvtColor(small, cv2.COLOR_BGR2HSV)
    patch = hsv[ANCHOR_Y0:ANCHOR_Y1, ANCHOR_X0:ANCHOR_X1]
    h, s, v = patch[:, :, 0], patch[:, :, 1], patch[:, :, 2]
    mask = ((h <= 10) | (h >= 170)) & (s >= 95) & (v >= 60)
    return float(mask.mean())


def detect_falls_in_run(run_dir: str, arrow_prefix: str = "arrow") -> list[tuple[float, str, str]]:
    idx_path = os.path.join(run_dir, "frames", "index.jsonl")
    with open(idx_path, "r", encoding="utf-8") as fh:
        idx = [json.loads(line) for line in fh if line.strip()]
    t0 = next(
        (r["t_ms"] for r in idx if r.get("step") == "outside_station_2"),
        idx[0]["t_ms"],
    )
    score = 0
    hits: list[tuple[float, str, str]] = []
    for rec in idx:
        step = str(rec.get("step", ""))
        if not step.startswith(arrow_prefix):
            score = 0
            continue
        im = cv2.imread(os.path.join(run_dir, "frames", rec["file"]))
        if im is None:
            continue
        lo = anchor_red_frac(im)
        if lo < MISSING_FRAC:
            score += 1
        elif lo >= PRESENT_FRAC:
            score = max(0, score - 2)
        if score >= FALL_SCORE_THRESH:
            t_s = round((rec["t_ms"] - t0) / 1000.0, 1)
            hits.append((t_s, step, rec["file"]))
            score = 0
    return hits


class TestCliffFallDetector(unittest.TestCase):
    def test_synthetic_fall_triggers_and_single_flicker_does_not_reset(self) -> None:
        # 10 missing frames with a 1-frame flicker should still trigger at 12 frames.
        score = 0
        seq = [0.0] * 6 + [0.005] + [0.0] * 6
        triggered = False
        for lo in seq:
            if lo < MISSING_FRAC:
                score += 1
            elif lo >= PRESENT_FRAC:
                score = max(0, score - 2)
            if score >= FALL_SCORE_THRESH:
                triggered = True
        self.assertTrue(triggered)

    def test_recorded_20_08_probes_catch_all_falls_with_zero_false_positives(self) -> None:
        cases = [
            ("2026-12-22-20.08-area-zero-station-2-to-station-3-testing-24", "arrow2_to_wp_03", True),
            ("2026-12-22-20.08-area-zero-station-2-to-station-3-testing-26", "arrow2_to_wp_03", True),
            ("2026-12-22-20.08-area-zero-station-2-to-station-3-testing-28", "arrow", False),
            ("2026-12-22-20.08-area-zero-station-2-to-station-3-testing-29", "arrow", False),
            ("2026-12-22-20.08-area-zero-station-2-to-station-3-testing-30", "arrow2_to_wp_03", True),
        ]
        present = [c for c in cases if os.path.isdir(os.path.join(RUNS_ROOT, c[0]))]
        if not present:
            self.skipTest("Recorded 20.08 runs not present locally")
        for run_name, prefix, expect_fall in present:
            hits = detect_falls_in_run(os.path.join(RUNS_ROOT, run_name), arrow_prefix=prefix)
            if expect_fall:
                self.assertGreater(len(hits), 0, f"Expected cliff fall detection in {run_name} ({prefix})")
            else:
                self.assertEqual(len(hits), 0, f"Unexpected false positive in {run_name}: {hits}")


if __name__ == "__main__":
    unittest.main()

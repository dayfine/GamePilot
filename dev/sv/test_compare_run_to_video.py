#!/usr/bin/env python3
"""Unit tests for dev/sv/compare_run_to_video.py."""

from __future__ import annotations

import os
import sys
import unittest

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compare_run_to_video as cmp_mod
import video_odometry as vo


class TestCompareRunToVideo(unittest.TestCase):
    def test_cross_match_mask_excludes_subtitle_band(self) -> None:
        mask = cmp_mod.make_cross_match_mask()
        self.assertEqual(mask.shape, (vo.WORK_H, vo.WORK_W))
        # Subtitle band y=260..359 must be completely masked out
        self.assertEqual(int(mask[260:, :].sum()), 0)
        # Upper scene band must remain active
        self.assertGreater(int(mask[20:140, 20:620].sum()), 0)

    def test_full_vo_mask_excludes_subtitle_band(self) -> None:
        mask = vo.make_full_vo_mask()
        self.assertEqual(int(mask[260:, :].sum()), 0)

    def test_identical_subtitles_on_different_scenes_yield_zero_inliers(self) -> None:
        rng = np.random.default_rng(7)
        # Two completely unrelated scenes in the upper 260 rows
        img1 = rng.integers(0, 256, size=(360, 640, 3), dtype=np.uint8)
        img2 = rng.integers(0, 256, size=(360, 640, 3), dtype=np.uint8)
        # Stamp identical crisp white Area Zero subtitle text into y=280..335
        for im in (img1, img2):
            im[270:345, 100:540] = (20, 25, 30)
            cv2.putText(
                im,
                "My big sister'll probably take over the business,",
                (120, 305),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.55,
                (255, 255, 255),
                2,
                cv2.LINE_AA,
            )
            cv2.putText(
                im,
                "so they pretty much let me do what I wanted.",
                (120, 330),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.55,
                (255, 255, 255),
                2,
                cv2.LINE_AA,
            )

        mask = cmp_mod.make_cross_match_mask()
        sift = cv2.SIFT_create(nfeatures=600)
        kp1, d1 = sift.detectAndCompute(cv2.cvtColor(img1, cv2.COLOR_BGR2GRAY), mask)
        kp2, d2 = sift.detectAndCompute(cv2.cvtColor(img2, cv2.COLOR_BGR2GRAY), mask)
        bf = cv2.BFMatcher()
        good = []
        if d1 is not None and d2 is not None:
            for pair in bf.knnMatch(d1, d2, k=2):
                if len(pair) == 2 and pair[0].distance < 0.75 * pair[1].distance:
                    good.append(pair[0])
        self.assertLess(len(good), 10)

    def test_attribute_failure_pinpoints_early_divergence_before_failed_event(self) -> None:
        samples = [
            {"t_run": 0.0, "ref_t": 10.0, "event_id": "arrow1", "x": 0.0, "y": 0.0, "yaw_deg": 0.0, "cte_s": 0.0, "dyaw_deg": 0.0, "inliers": 40, "status": "matched"},
            {"t_run": 6.0, "ref_t": 16.0, "event_id": "arrow2", "x": 5.0, "y": 3.0, "yaw_deg": 0.0, "cte_s": 0.1, "dyaw_deg": 1.0, "inliers": 28, "status": "matched"},
            # Cliff fall in arrow2: visual match drops out and CTE/yaw diverge
            {"t_run": 10.0, "ref_t": 20.0, "event_id": "arrow2", "x": 8.0, "y": 4.0, "yaw_deg": -35.0, "cte_s": -2.5, "dyaw_deg": -35.0, "inliers": 0, "status": "vo_interp"},
            {"t_run": 12.0, "ref_t": 22.0, "event_id": "arrow2", "x": 9.0, "y": 5.0, "yaw_deg": -45.0, "cte_s": -4.0, "dyaw_deg": -45.0, "inliers": 0, "status": "vo_interp"},
            # Later event where checkpoint finally times out
            {"t_run": 80.0, "ref_t": 40.0, "event_id": "arrow5", "x": 15.0, "y": 20.0, "yaw_deg": -80.0, "cte_s": -25.0, "dyaw_deg": -80.0, "inliers": 0, "status": "vo_interp"},
        ]
        meta = {"failed_event": {"id": "arrow5", "detail": "no dialog box"}}
        attr = cmp_mod.detect_divergence_and_attribute(samples, meta)
        self.assertIsNotNone(attr["divergence_onset"])
        self.assertEqual(attr["divergence_onset"]["event_id"], "arrow2")
        self.assertEqual(attr["divergence_onset"]["t_run"], 10.0)


if __name__ == "__main__":
    unittest.main()

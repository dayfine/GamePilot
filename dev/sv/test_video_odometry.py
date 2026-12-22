#!/usr/bin/env python3
"""Unit tests for dev/sv/video_odometry.py."""

import json
import math
import os
import sys
import tempfile
import unittest

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    import az_poc_loop as poc_loop
except ImportError:
    poc_loop = None
import compare_run_to_video as cmp_run
import plane_to_route as p2r
try:
    import verify_plan_offline as vpo
except ImportError:
    vpo = None
import video_odometry as vo
import video_to_plane as v2p


def _rot_world_yaw_in_pitched_cam(yaw_deg: float, pitch_down_deg: float) -> np.ndarray:
    """Build exact camera-1 -> camera-2 rotation matrix R for a world-vertical
    yaw of +yaw_deg (right positive) while the camera is pitched down by
    pitch_down_deg in OpenCV coordinates (+X right, +Y down, +Z forward).
    """
    p = math.radians(pitch_down_deg)
    # World-up axis (0, -1, 0) rotated into camera frame pitched down by p:
    # u_cam = (0, -cos p, +sin p). Turning camera right by +yaw rotates
    # world points in camera frame by +yaw around u_cam (i.e. rvec = +yaw * u_cam).
    axis = np.array([0.0, -math.cos(p), math.sin(p)], dtype=np.float64)
    rvec = math.radians(yaw_deg) * axis
    r_mat, _ = cv2.Rodrigues(rvec)
    return r_mat


class TestVideoOdometry(unittest.TestCase):
    def test_kabsch_pure_yaw_sign_and_accuracy(self):
        rng = np.random.default_rng(42)
        pts1 = np.column_stack([rng.uniform(40, 600, 80), rng.uniform(20, 180, 80)])
        rays1 = vo.pixels_to_unit_rays(pts1)
        for gt_yaw in (-25.0, -8.5, 0.0, 12.0, 32.0):
            r_gt = _rot_world_yaw_in_pitched_cam(gt_yaw, pitch_down_deg=0.0)
            rays2 = rays1 @ r_gt.T
            pts2 = np.column_stack(
                [vo.CX + vo.F_PX * rays2[:, 0] / rays2[:, 2], vo.CY + vo.F_PX * rays2[:, 1] / rays2[:, 2]]
            )
            r_est, n_inl = vo.ransac_kabsch_rotation(pts1, pts2, seed=0)
            self.assertIsNotNone(r_est)
            self.assertEqual(n_inl, len(pts1))
            dyaw, dpitch = vo.rotation_to_yaw_pitch_deg(r_est)
            self.assertAlmostEqual(dyaw, gt_yaw, places=2)
            self.assertAlmostEqual(dpitch, 0.0, places=2)

    def test_kabsch_pitch_invariant_world_yaw(self):
        rng = np.random.default_rng(7)
        pts1 = np.column_stack([rng.uniform(40, 600, 100), rng.uniform(20, 180, 100)])
        rays1 = vo.pixels_to_unit_rays(pts1)
        # Camera pitched down 45 deg, turning right by +18 deg and left by -22 deg
        for gt_yaw in (18.0, -22.0):
            r_gt = _rot_world_yaw_in_pitched_cam(gt_yaw, pitch_down_deg=45.0)
            rays2 = rays1 @ r_gt.T
            pts2 = np.column_stack(
                [vo.CX + vo.F_PX * rays2[:, 0] / rays2[:, 2], vo.CY + vo.F_PX * rays2[:, 1] / rays2[:, 2]]
            )
            r_est, n_inl = vo.ransac_kabsch_rotation(pts1, pts2, seed=1)
            self.assertIsNotNone(r_est)
            self.assertGreaterEqual(n_inl, 95)
            dyaw, _ = vo.rotation_to_yaw_pitch_deg(r_est)
            self.assertAlmostEqual(dyaw, gt_yaw, places=2)

    def test_rdp_and_stick_reconstruction_roundtrip(self):
        # Build a synthetic L-shaped + diagonal trajectory:
        # 10s north (yaw 0), 10s west (yaw -90), 10s southwest (yaw -135)
        traj = []
        x, y, t = 0.0, 0.0, 0.0
        for yaw_deg, dur_s in [(0.0, 10.0), (-90.0, 10.0), (-135.0, 10.0)]:
            steps = int(dur_s * 5)
            dt = dur_s / steps
            for _ in range(steps):
                traj.append({"t_s": t, "x": x, "y": y, "yaw_deg": yaw_deg, "moving": True})
                x += math.sin(math.radians(yaw_deg)) * dt
                y += math.cos(math.radians(yaw_deg)) * dt
                t += dt
        traj.append({"t_s": t, "x": x, "y": y, "yaw_deg": -135.0, "moving": True})

        sticks, waypoints = vo.reconstruct_timed_sticks(traj, rdp_eps=0.5)
        self.assertEqual(len(waypoints), 4)
        self.assertGreaterEqual(len(sticks), 4)
        replayed = vo.replay_timed_sticks(sticks)
        end_err = math.hypot(replayed[-1][0] - x, replayed[-1][1] - y)
        self.assertLess(end_err, 1.0)

    def test_fade_and_parse_frame_entries(self):
        black = np.zeros((vo.WORK_H, vo.WORK_W), dtype=np.uint8)
        white = np.full((vo.WORK_H, vo.WORK_W), 255, dtype=np.uint8)
        noisy = np.random.default_rng(0).integers(40, 200, size=(vo.WORK_H, vo.WORK_W), dtype=np.uint8)
        self.assertTrue(vo.is_fade_or_blank(black))
        self.assertTrue(vo.is_fade_or_blank(white))
        self.assertFalse(vo.is_fade_or_blank(noisy))

        with tempfile.TemporaryDirectory() as tmp:
            # Millisecond-named frames
            for ms in (1000, 1100, 1200, 1500):
                cv2.imwrite(os.path.join(tmp, f"{ms}.jpg"), black)
            entries = vo.parse_frame_entries(tmp, t_start=1.05, t_end=1.45)
            self.assertEqual([round(t, 2) for t, _ in entries], [1.1, 1.2])

        with tempfile.TemporaryDirectory() as tmp:
            # Sequential frames at 2 fps
            for idx in range(1, 6):
                cv2.imwrite(os.path.join(tmp, f"{idx:03d}.jpg"), black)
            entries = vo.parse_frame_entries(tmp, fps=2.0)
            self.assertEqual([round(t, 2) for t, _ in entries], [0.0, 0.5, 1.0, 1.5, 2.0])

    def test_eval_plane_perfect_match(self):
        driven = [[0.0, 0.0], [0.0, 5.0], [-5.0, 5.0]]
        traj = [
            {"t_s": 0.0, "x": 0.0, "y": 0.0, "yaw_deg": 0.0, "moving": True},
            {"t_s": 5.0, "x": 0.0, "y": 5.0, "yaw_deg": 0.0, "moving": True},
            {"t_s": 10.0, "x": -5.0, "y": 5.0, "yaw_deg": -90.0, "moving": True},
        ]
        sticks, _ = vo.reconstruct_timed_sticks(traj, rdp_eps=0.3)
        with tempfile.TemporaryDirectory() as tmp:
            plane_path = os.path.join(tmp, "test.plane.json")
            with open(plane_path, "w", encoding="utf-8") as fh:
                json.dump({"driven": driven}, fh)
            metrics = vo.evaluate_against_plane(traj, sticks, plane_path)
            self.assertEqual(metrics["vo_cte_median_s"], 0.0)
            self.assertEqual(metrics["vo_endpoint_err_s"], 0.0)

    def test_foe_travel_angle_recovery_with_rotation(self):
        """Synthetic ground plane + combined camera yaw and off-axis travel angle."""
        rng = np.random.default_rng(123)
        # Generate 3D points on ground plane Y = +1.0 (below camera) at Z in [2.5, 10.0]
        n = 90
        z1 = rng.uniform(2.5, 9.0, n)
        x1 = rng.uniform(-3.5, 3.5, n)
        y1 = np.full(n, 1.0, dtype=np.float64)
        p1_3d = np.column_stack([x1, y1, z1])

        u1 = vo.CX + vo.F_PX * (p1_3d[:, 0] / p1_3d[:, 2])
        v1 = vo.CY + vo.F_PX * (p1_3d[:, 1] / p1_3d[:, 2])
        valid = (u1 >= 25) & (u1 <= 615) & (v1 >= 205) & (v1 <= 345)
        p1_3d = p1_3d[valid]
        pts1 = np.column_stack([u1[valid], v1[valid]])

        for gt_travel_deg, gt_yaw_deg in [(0.0, 0.0), (18.0, 0.0), (-22.0, 3.5), (30.0, -4.0)]:
            # Camera moves forward by dz=0.4 and sideways by dx=dz*tan(gt_travel_deg)
            dz = 0.4
            dx = dz * math.tan(math.radians(gt_travel_deg))
            t_cam = np.array([dx, 0.0, dz], dtype=np.float64)
            r_cam = _rot_world_yaw_in_pitched_cam(gt_yaw_deg, pitch_down_deg=0.0)
            # In cam2 frame: P2 = R @ (P1 - T)
            p2_3d = (p1_3d - t_cam) @ r_cam.T
            pts2 = np.column_stack(
                [
                    vo.CX + vo.F_PX * (p2_3d[:, 0] / p2_3d[:, 2]),
                    vo.CY + vo.F_PX * (p2_3d[:, 1] / p2_3d[:, 2]),
                ]
            )
            est_deg, n_inl = vo.estimate_travel_angle_foe(pts1, pts2, r_cam, seed=0)
            self.assertIsNotNone(est_deg)
            self.assertGreaterEqual(n_inl, int(0.8 * len(pts1)))
            self.assertAlmostEqual(est_deg, gt_travel_deg, delta=1.5)


class TestVideoToPlane(unittest.TestCase):
    def test_three_surfaces_and_obstacle_segmentation(self):
        # Construct synthetic 640x360 HSV bands and convert to BGR
        hsv = np.zeros((vo.WORK_H, vo.WORK_W, 3), dtype=np.uint8)
        # Grass band (y=0..80): H=58, S=110, V=130
        hsv[0:80, :] = (58, 110, 130)
        # Pale dirt rock_trail band (y=80..160): H=26, S=22, V=165
        hsv[80:160, :] = (26, 22, 165)
        # Cave stone band (y=160..240): H=105, S=120, V=120
        hsv[160:240, :] = (105, 120, 120)
        # Dark rock/wall band (y=240..300): H=10, S=20, V=50
        hsv[240:300, :] = (10, 20, 50)
        # Bright misty chasm/drop band (y=300..360): H=100, S=55, V=215
        hsv[300:360, :] = (100, 55, 215)

        bgr = cv2.cvtColor(hsv, cv2.COLOR_HSV2BGR)
        segs = v2p.segment_surfaces(bgr)
        self.assertGreater(segs["grass"][10:70, :].mean(), 0.95)
        self.assertGreater(segs["rock_trail"][90:150, :].mean(), 0.95)
        self.assertGreater(segs["cave_stone"][170:230, :].mean(), 0.95)
        self.assertGreater(segs["rock"][250:290, :].mean(), 0.90)
        self.assertGreater(segs["drop"][310:350, :].mean(), 0.90)

    def test_occupancy_grid_and_plane_export_roundtrip(self):
        # Geometrically consistent synthetic world corridor along +y:
        #   wx <= -1.8 => chasm drop, -1.8 < wx < 1.8 => grass, wx >= 1.8 => dark rock
        hsv = np.full((vo.WORK_H, vo.WORK_W, 3), (58, 110, 130), dtype=np.uint8)
        hsv[0:180, :] = (105, 60, 210)  # bright sky above horizon so std > 10 (not blank)
        for v in range(190, vo.WORK_H):
            for u in range(vo.WORK_W):
                proj = v2p.project_pixel_to_ground(float(u), float(v))
                if proj is None:
                    continue
                _, right_s = proj
                if right_s <= -1.2:
                    hsv[v, u] = (100, 45, 220)  # drop
                elif right_s >= 1.2:
                    hsv[v, u] = (10, 15, 45)    # dark rock
        bgr = cv2.cvtColor(hsv, cv2.COLOR_HSV2BGR)

        frames = [(i * 0.5, bgr) for i in range(24)]
        poses = [{"t_s": i * 0.5, "x": 0.0, "y": i * 0.5, "yaw_deg": 0.0} for i in range(24)]

        grid = v2p.build_occupancy_grid(frames[0::2], poses[0::2], res=0.35)
        metrics = v2p.verify_held_out(grid, frames[1::2], poses[1::2])
        self.assertGreaterEqual(metrics["held_out_acc"], 0.90)
        self.assertGreater(metrics["surface_shares"]["grass"], 0.80)

        full_grid = v2p.build_occupancy_grid(frames, poses, res=0.35)
        hazards = v2p.extract_hazards(full_grid, [(p["x"], p["y"]) for p in poses])
        kinds = {h["kind"] for h in hazards}
        self.assertTrue(kinds.issubset({"rock", "wall", "drop"}))
        self.assertGreaterEqual(len(hazards), 1)

        plane_doc = v2p.build_plane_document(poses, hazards, plane_id="unit-test", source_note="test")
        self.assertEqual(plane_doc["format"], "gamepilot-sv-plane/1")
        self.assertEqual(plane_doc["waypoints"][0]["id"], "start")
        self.assertEqual(plane_doc["waypoints"][-1]["id"], "goal")
        self.assertGreaterEqual(len(plane_doc["driven"]), 2)


class TestCompareRunToVideo(unittest.TestCase):
    def test_sift_cross_match_yaw_sign_and_scale(self):
        rng = np.random.default_rng(7)
        # Create textured synthetic scene
        ref = np.zeros((vo.WORK_H, vo.WORK_W), dtype=np.uint8)
        for _ in range(140):
            x = int(rng.integers(40, vo.WORK_W - 40))
            y = int(rng.integers(20, vo.WORK_H - 40))
            r = int(rng.integers(4, 16))
            val = int(rng.integers(90, 250))
            cv2.circle(ref, (x, y), r, val, -1)
        ref = cv2.GaussianBlur(ref, (3, 3), 0.7)

        # Shift scene RIGHT by +45 px in run frame => run camera aimed LEFT (dyaw < 0)
        dx_shift = 45.0
        m_shift = np.float32([[1.0, 0.0, dx_shift], [0.0, 1.0, 0.0]])
        run_img = cv2.warpAffine(ref, m_shift, (vo.WORK_W, vo.WORK_H))

        sift = cv2.SIFT_create(nfeatures=900, contrastThreshold=0.015, edgeThreshold=15)
        bf = cv2.BFMatcher(cv2.NORM_L2)
        mask = cmp_run.make_cross_match_mask()
        kp_ref, des_ref = sift.detectAndCompute(ref, mask)
        kp_run, des_run = sift.detectAndCompute(run_img, mask)

        n_inl, dyaw_deg, scale = cmp_run.match_frame_pair_sift(kp_run, des_run, kp_ref, des_ref, bf)
        expected_dyaw = math.degrees(math.atan2(-dx_shift, vo.F_PX))
        self.assertGreaterEqual(n_inl, 30)
        self.assertAlmostEqual(scale, 1.0, delta=0.05)
        self.assertAlmostEqual(dyaw_deg, expected_dyaw, delta=1.5)

    def test_signed_cte_and_divergence_attribution(self):
        ref_poly = [(0.0, 0.0), (0.0, 10.0), (0.0, 20.0)]
        cte_left, _ = cmp_run.signed_cte_to_polyline(-2.5, 10.0, ref_poly)
        cte_right, _ = cmp_run.signed_cte_to_polyline(3.0, 10.0, ref_poly)
        self.assertAlmostEqual(cte_left, -2.5, places=3)
        self.assertAlmostEqual(cte_right, 3.0, places=3)

        samples = [
            {"t_run": 0.0, "ref_t": 170.0, "event_id": "arrow4b_down_dirt_ramp", "x": -40.0, "y": 17.0, "yaw_deg": -90.0, "cte_s": -0.2, "dyaw_deg": -3.0, "scale": 1.0, "inliers": 40, "status": "matched", "moving": True},
            {"t_run": 1.0, "ref_t": 171.0, "event_id": "arrow4b_down_dirt_ramp", "x": -41.0, "y": 16.5, "yaw_deg": -108.0, "cte_s": -1.9, "dyaw_deg": -18.0, "scale": 1.0, "inliers": 30, "status": "matched", "moving": True},
            {"t_run": 2.0, "ref_t": 172.0, "event_id": "arrow4b_down_dirt_ramp", "x": -42.0, "y": 15.8, "yaw_deg": -112.0, "cte_s": -2.4, "dyaw_deg": -22.0, "scale": 1.0, "inliers": 25, "status": "matched", "moving": True},
        ]
        meta = {"failed_event": {"id": "arrow4b_down_dirt_ramp", "detail": "leg_stalled"}}
        attr = cmp_run.detect_divergence_and_attribute(samples, meta)
        self.assertTrue(attr["diverged"])
        self.assertEqual(attr["drift_side"], "left")
        self.assertGreater(attr["heading_correction_deg"], 15.0)
        self.assertEqual(attr["hazard_circle"]["kind"], "drop")
        self.assertIsNotNone(attr["divergence_onset"])
        self.assertEqual(attr["divergence_onset"]["t_run"], 1.0)


class TestPlaneToRoute(unittest.TestCase):
    def test_dodge_pair_filtering(self):
        # Quick R/L dodge pair within 3.0 s nets out to straight hold
        segs = [
            p2r._make_seg(0.0, 4000, 0.0, 4.0, (0.0, 0.0), (0.0, 4.0), 0.0),
            p2r._make_seg(1.0, 200, 4.0, 4.2, (0.0, 4.0), (0.05, 4.2), 17.6),
            p2r._make_seg(0.0, 1200, 4.2, 5.4, (0.05, 4.2), (0.4, 5.3), 17.6),
            p2r._make_seg(-1.0, 190, 5.4, 5.6, (0.4, 5.3), (0.45, 5.5), 0.9),
            p2r._make_seg(0.0, 4000, 5.6, 9.6, (0.45, 5.5), (0.45, 9.5), 0.9),
        ]
        cleaned, n_filt = p2r.filter_dodge_pairs(segs, dodge_window_s=3.0)
        self.assertEqual(n_filt, 1)
        self.assertEqual(len(cleaned), 1)
        self.assertEqual(cleaned[0]["rx"], 0.0)
        self.assertEqual(cleaned[0]["ms"], 9590)

        # Opposite turns > 3.0 s apart must be preserved
        wide_segs = [
            p2r._make_seg(1.0, 300, 0.0, 0.3, (0.0, 0.0), (0.1, 0.3), 26.4),
            p2r._make_seg(0.0, 4000, 0.3, 4.3, (0.1, 0.3), (1.9, 3.9), 26.4),
            p2r._make_seg(-1.0, 300, 4.3, 4.6, (1.9, 3.9), (2.0, 4.2), 0.0),
        ]
        kept, n_filt2 = p2r.filter_dodge_pairs(wide_segs, dodge_window_s=3.0)
        self.assertEqual(n_filt2, 0)
        self.assertEqual(len(kept), 3)

    def test_arrow_segmentation_and_turn_buffer_windows(self):
        # Synthetic 80 s route with 4 turns and 5 straight holds (including one short 2.0 s hold)
        segs = [
            p2r._make_seg(0.0, 2000, 0.0, 2.0, (0.0, 0.0), (0.0, 2.0), 0.0),
            p2r._make_seg(-1.0, 400, 2.0, 2.4, (0.0, 2.0), (-0.1, 2.4), -35.2),
            p2r._make_seg(0.0, 18000, 2.4, 20.4, (-0.1, 2.4), (-10.5, 17.1), -35.2),
            p2r._make_seg(-1.0, 300, 20.4, 20.7, (-10.5, 17.1), (-10.7, 17.3), -61.6),
            p2r._make_seg(0.0, 24000, 20.7, 44.7, (-10.7, 17.3), (-31.8, 28.7), -61.6),
            p2r._make_seg(-1.0, 250, 44.7, 45.0, (-31.8, 28.7), (-32.0, 28.8), -83.6),
            p2r._make_seg(0.0, 20000, 45.0, 65.0, (-32.0, 28.8), (-51.9, 31.0), -83.6),
            p2r._make_seg(-1.0, 250, 65.0, 65.2, (-51.9, 31.0), (-52.1, 30.9), -105.6),
            p2r._make_seg(0.0, 14800, 65.2, 80.0, (-52.1, 30.9), (-66.4, 26.9), -105.6),
        ]
        arrows = p2r.segment_into_arrows(segs, max_arrow_s=25.0, min_straight_s=3.5)
        self.assertEqual(len(arrows), 4)
        total_ms = sum(sum(s["ms"] for s in a) for a in arrows)
        self.assertEqual(total_ms, sum(s["ms"] for s in segs))

        for arrow in arrows:
            arrow_ms = sum(s["ms"] for s in arrow)
            self.assertLessEqual(arrow_ms, 25000)
            wins = p2r.compute_straight_windows(arrow, min_straight_s=3.5, turn_buffer_ms=400)
            # Collect turn spans in this arrow
            turn_spans = []
            cur = 0
            for s in arrow:
                if abs(s["rx"]) > 0.1:
                    turn_spans.append((cur, cur + s["ms"]))
                cur += s["ms"]
            # Check >= 400 ms buffer from every turn and strictly non-overlapping
            for i, w in enumerate(wins):
                self.assertGreaterEqual(w["seg_ms"], 3500)
                self.assertLess(w["from_ms"], w["until_ms"])
                for t0, t1 in turn_spans:
                    self.assertTrue(
                        w["until_ms"] <= t0 - 400 or w["from_ms"] >= t1 + 400,
                        f"window {w} violates 400ms buffer from turn [{t0}, {t1}]",
                    )
                if i > 0:
                    self.assertGreater(w["from_ms"], wins[i - 1]["until_ms"])

    def test_route_document_and_az_poc_compile_roundtrip(self):
        from pathlib import Path

        segs = [
            p2r._make_seg(0.0, 8000, 0.0, 8.0, (0.0, 0.0), (0.0, 8.0), 0.0),
            p2r._make_seg(-1.0, 300, 8.0, 8.3, (0.0, 8.0), (-0.1, 8.3), -26.4),
            p2r._make_seg(0.0, 12000, 8.3, 20.3, (-0.1, 8.3), (-5.4, 19.0), -26.4),
            p2r._make_seg(-1.0, 300, 20.3, 20.6, (-5.4, 19.0), (-5.6, 19.2), -52.8),
            p2r._make_seg(0.0, 15000, 20.6, 35.6, (-5.6, 19.2), (-17.5, 28.3), -52.8),
        ]
        arrows = p2r.segment_into_arrows(segs, max_arrow_s=25.0, min_straight_s=3.5)
        wps_per_arrow = []
        img_names = []
        for a_i, arrow in enumerate(arrows, start=1):
            wins = p2r.compute_straight_windows(arrow, min_straight_s=3.5, turn_buffer_ms=400)
            a_wps = []
            for w_j, w in enumerate(wins, start=1):
                name = f"unit-arrow{a_i}-wp{w_j}.png"
                img_names.append(name)
                a_wps.append(
                    {
                        "image": name,
                        "min_inliers": 20,
                        "scale": [0.7, 1.3],
                        "from_ms": w["from_ms"],
                        "until_ms": w["until_ms"],
                        "heading_deg": [0, 0],
                        "tolerance_deg": 4,
                    }
                )
            wps_per_arrow.append(a_wps)

        plane_doc = {
            "id": "unit-plane",
            "waypoints": [
                {"id": "start", "x": 0.0, "y": 0.0},
                {"id": "mid", "x": -5.4, "y": 19.0},
                {"id": "goal", "x": -17.5, "y": 28.3},
            ],
            "hazards": [
                {"id": "h0", "kind": "rock", "points": [[4.0, 4.0], [5.0, 4.0], [5.0, 5.0]]}
            ],
        }
        route = p2r.build_route_document(
            arrows,
            wps_per_arrow,
            plane_doc=plane_doc,
            plane_ref="unit.plane.json",
            checkpoint_id="unit-route",
            title="Unit test route",
        )
        self.assertEqual(route["format"], "gamepilot-sv-route/1")
        self.assertEqual(len(route["arrows"]), len(arrows))
        if poc_loop is None or vpo is None:
            return

        plan, _ = poc_loop.compile_route(route, upto=len(arrows))
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            dummy = np.zeros((vo.WORK_H, vo.WORK_W, 3), dtype=np.uint8)
            for name in img_names:
                cv2.imwrite(str(tmp_dir / name), dummy)
            lint = vpo.lint_plan_structure(plan, tmp_dir)
            self.assertTrue(lint["passed"], f"lint errors: {lint['errors']}")


if __name__ == "__main__":
    unittest.main()

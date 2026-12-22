#!/usr/bin/env python3
"""Automated unittest suite for SV Area Zero offline tools:
  - dev/sv/az_run_triage.py
  - dev/sv/verify_plan_offline.py
  - dev/sv/preflight_az_run.sh
"""
from __future__ import annotations

import base64
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import cv2
import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]
DEV_SV = REPO_ROOT / "dev" / "sv"
TRIAGE_PY = DEV_SV / "az_run_triage.py"
VERIFY_PY = DEV_SV / "verify_plan_offline.py"
PREFLIGHT_SH = DEV_SV / "preflight_az_run.sh"

sys.path.insert(0, str(DEV_SV))
import verify_plan_offline as vpo  # noqa: E402


def _resolve_probe_images() -> Path:
    env = os.environ.get("GAMEPILOT_PROBE_IMAGES")
    if env:
        return Path(env)
    return REPO_ROOT / "daemon" / "build" / "probe_images"


def _resolve_daemon_bin() -> Path:
    env = os.environ.get("GAMEPILOT_DAEMON")
    if env:
        return Path(env)
    return REPO_ROOT / "daemon" / "build" / "gamepilot_daemon"


PROBE_IMAGES = _resolve_probe_images()
DAEMON_BIN = _resolve_daemon_bin()


def _make_textured_image(seed: int, width: int = 1920, height: int = 1080) -> np.ndarray:
    """Create a deterministic high-texture BGR image suitable for SIFT keypoint matching."""
    rng = np.random.default_rng(seed)
    img = np.full((height, width, 3), 120, dtype=np.uint8)
    for _ in range(90):
        x = int(rng.integers(40, width - 160))
        y = int(rng.integers(40, height - 160))
        w = int(rng.integers(30, 140))
        h = int(rng.integers(30, 140))
        color = tuple(int(c) for c in rng.integers(10, 245, size=3))
        cv2.rectangle(img, (x, y), (x + w, y + h), color, -1)
        cv2.circle(img, (x + w // 2, y + h // 2), max(8, min(w, h) // 3), (255 - color[0], 255 - color[1], 255 - color[2]), 2)
    return img


def _make_far_band_strip(shift_px: int, width: int = 160, height: int = 40) -> str:
    """Create a horizontally shifted textured 160x40 grayscale strip encoded as base64."""
    rng = np.random.default_rng(42)
    base = rng.integers(30, 225, size=(height, width), dtype=np.uint8)
    base = cv2.GaussianBlur(base, (3, 3), 0)
    shifted = np.roll(base, shift_px, axis=1)
    return base64.b64encode(shifted.tobytes()).decode("ascii")


def _build_synthetic_run(
    run_dir: Path,
    *,
    outcome: str = "PASS",
    include_failures: bool = False,
    include_self_detect: bool = False,
    camera_spin: bool = False,
) -> Path:
    run_dir.mkdir(parents=True, exist_ok=True)
    frames_dir = run_dir / "frames"
    frames_dir.mkdir(exist_ok=True)

    (run_dir / "summary.txt").write_text(f"{outcome} synthetic_checkpoint\n", encoding="utf-8")
    (run_dir / "run.json").write_text(json.dumps({"result": outcome.lower()}), encoding="utf-8")

    story_lines = [
        "[Run] 00:00:01 #1 back_out: start",
        "[Run] 00:00:03 #1 back_out: done",
        "[Run] 00:00:04 #2 through_tunnel: start",
    ]
    if include_failures:
        story_lines.extend([
            "[Run] 00:00:08 Wild battle interrupted the walk",
            "[Run] 00:00:12 sv corridor: stalled",
            "[Run] 00:00:15 sv corridor: stalled",
        ])
    story_lines.append("[Run] 00:00:20 #2 through_tunnel: done")
    story_lines.append("[Run] 00:00:21 #3 to_landmark: start")
    if include_failures:
        story_lines.extend([
            "[Run] 00:00:25 A dialog read did not hold",
            "[Run] 00:00:27 A dialog read did not hold",
            "[Run] 00:00:30 #3 to_landmark: failed: leg_interrupted: stopped early",
        ])
    else:
        story_lines.append("[Run] 00:00:30 keyframe reached")
        story_lines.append("[Run] 00:00:31 #3 to_landmark: done")
    (run_dir / "story.log").write_text("\n".join(story_lines) + "\n", encoding="utf-8")

    # Write 8 synthetic JPEG frames + frames/index.jsonl
    index_rows = []
    steps = ["back_out", "through_tunnel", "through_tunnel", "through_tunnel", "to_landmark", "to_landmark", "to_landmark", "to_landmark"]
    for i, step in enumerate(steps, start=1):
        fname = f"{i:06d}.jpg"
        img = _make_textured_image(100 + i, width=640, height=360)
        cv2.imwrite(str(frames_dir / fname), img, [int(cv2.IMWRITE_JPEG_QUALITY), 85])
        index_rows.append(json.dumps({"n": i, "t_ms": i * 3500, "step": step, "file": fname}))
    (frames_dir / "index.jsonl").write_text("\n".join(index_rows) + "\n", encoding="utf-8")

    # Write wire.jsonl with keyframe, template, blob, and far_band probes
    wire_rows = []
    n_wire = 25 if (include_self_detect or camera_spin) else 8
    for idx in range(n_wire):
        t_ms = idx * 400
        blobs = []
        if include_self_detect:
            # Player-centered blob inside PLAYER_BOX (820..1100, 450..960)
            blobs.append({"x": 930.0, "y": 540.0, "w": 40.0, "h": 40.0, "fill": 0.8, "ground": 0.6})
        else:
            # Legitimate off-player blob
            blobs.append({"x": 300.0, "y": 500.0, "w": 36.0, "h": 36.0, "fill": 0.8, "ground": 0.6})

        shift = (idx * 8) if camera_spin else (0 if idx >= 4 else idx * 2)
        probes = {
            "sv.keyframe": {
                "kind": "core.keyframe_match@1",
                "hits": [
                    {"inliers": 24 if idx == 5 else 8, "dx": 0.05, "scale": 1.02},
                    {"inliers": 12, "dx": -0.02, "scale": 0.98},
                ],
            },
            "sv.landmark_tpl": {
                "kind": "core.template_ncc@1",
                "score": 0.82 if idx == 4 else 0.41,
                "x": 0.5,
            },
            "sv.overworld_pokemon": {
                "kind": "core.find@1",
                "blobs": blobs,
            },
            "sv.far_band": {
                "kind": "core.gray_pixels@1",
                "width": 160,
                "height": 40,
                "pixels": _make_far_band_strip(shift),
            },
        }
        wire_rows.append(
            json.dumps({"msg": {"method": "frame", "params": {"t_ms": t_ms, "probes": probes}}})
        )
    (run_dir / "wire.jsonl").write_text("\n".join(wire_rows) + "\n", encoding="utf-8")
    return run_dir


class TestAzRunTriage(unittest.TestCase):
    def _run_triage(self, run_dir: Path, *extra: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(TRIAGE_PY), str(run_dir), *extra],
            capture_output=True, text=True, check=False,
        )

    def test_pass_run_and_line_budget(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run_dir = _build_synthetic_run(Path(td) / "synthetic-pass", outcome="PASS")
            res_txt = self._run_triage(run_dir)
            self.assertEqual(res_txt.returncode, 0, res_txt.stderr)
            lines = res_txt.stdout.strip().splitlines()
            self.assertLessEqual(len(lines), 45)
            self.assertIn("Outcome: PASS", res_txt.stdout)

            res_json = self._run_triage(run_dir, "--json")
            self.assertEqual(res_json.returncode, 0, res_json.stderr)
            data = json.loads(res_json.stdout)
            self.assertEqual(data["outcome"], "PASS")
            self.assertEqual(data["blobs"]["sv.overworld_pokemon"]["on_player_hits"], 0)
            self.assertFalse(data["blobs"]["sv.overworld_pokemon"]["self_detection_suspect"])
            self.assertEqual(data["keyframe_peaks"]["0"]["inliers"], 24)
            self.assertGreaterEqual(data["far_band"]["stall_spans_count"], 1)

    def test_fail_run_events_and_self_detection(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run_dir = _build_synthetic_run(
                Path(td) / "synthetic-fail",
                outcome="FAIL",
                include_failures=True,
                include_self_detect=True,
            )
            res = self._run_triage(run_dir, "--json")
            self.assertEqual(res.returncode, 0, res.stderr)
            data = json.loads(res.stdout)
            self.assertEqual(data["outcome"], "FAIL")
            by_id = {e["id"]: e for e in data["events"]}
            self.assertEqual(by_id["through_tunnel"]["wild_battles"], 1)
            self.assertEqual(by_id["through_tunnel"]["stall_escapes"], 2)
            self.assertEqual(by_id["to_landmark"]["unheld_dialogs"], 2)
            self.assertEqual(by_id["to_landmark"]["end_status"], "leg_interrupted")
            op = data["blobs"]["sv.overworld_pokemon"]
            self.assertTrue(op["self_detection_suspect"])
            self.assertEqual(op["on_player_hits"], 25)

    def test_far_band_camera_spin_detection(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            run_dir = _build_synthetic_run(
                Path(td) / "synthetic-spin",
                outcome="FAIL",
                camera_spin=True,
            )
            res = self._run_triage(run_dir, "--json")
            self.assertEqual(res.returncode, 0, res.stderr)
            data = json.loads(res.stdout)
            self.assertGreater(data["far_band"]["total_abs_yaw_deg"], 60.0)

    def test_contact_sheets_triage_and_landmarks(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            run_dir = _build_synthetic_run(td_p / "synthetic-sheet", outcome="PASS")
            out_triage = td_p / "triage.jpg"
            out_lm = td_p / "landmarks.jpg"

            r1 = self._run_triage(run_dir, "--contact-sheet", str(out_triage), "--mode", "triage")
            self.assertEqual(r1.returncode, 0, r1.stderr)
            img1 = cv2.imread(str(out_triage))
            self.assertIsNotNone(img1)
            self.assertEqual(img1.shape[:2], (720, 1280))

            r2 = self._run_triage(run_dir, "--contact-sheet", str(out_lm), "--mode", "landmarks")
            self.assertEqual(r2.returncode, 0, r2.stderr)
            img2 = cv2.imread(str(out_lm))
            self.assertIsNotNone(img2)
            self.assertEqual(img2.shape[:2], (720, 1280))


class TestVerifyPlanOfflineUnit(unittest.TestCase):
    def test_lint_rejects_long_grass_corridor(self) -> None:
        plan = {
            "checkpoint": {
                "id": "20.99-grass-too-long",
                "events": [
                    {
                        "id": "long_grass",
                        "kind": "walk",
                        "args": {
                            "corridor": "grass",
                            "timed_sticks": [[0.0, 1.0, 0.0, 0.0, 30000]],
                            "keyframe": {"references": [{"image": "lm.png"}]},
                        },
                    }
                ],
            }
        }
        with tempfile.TemporaryDirectory() as td:
            assets_dir = Path(td)
            (assets_dir / "lm.png").write_bytes(b"png")
            res = vpo.lint_plan_structure(plan, assets_dir)
            self.assertFalse(res["passed"])
            self.assertTrue(any("corridor='grass'" in e for e in res["errors"]))

    def test_lint_rejects_unanchored_walk_and_missing_asset(self) -> None:
        unanchored = {
            "checkpoint": {
                "id": "20.99-unanchored",
                "events": [
                    {
                        "id": "blind_walk",
                        "kind": "walk",
                        "args": {"timed_sticks": [[0.0, 1.0, 0.0, 0.0, 20000]]},
                    }
                ],
            }
        }
        missing_asset = {
            "checkpoint": {
                "id": "20.99-missing-asset",
                "events": [
                    {
                        "id": "anchored_walk",
                        "kind": "walk",
                        "args": {
                            "timed_sticks": [[0.0, 1.0, 0.0, 0.0, 12000]],
                            "keyframe": {"references": [{"image": "missing.png"}]},
                        },
                    }
                ],
            }
        }
        with tempfile.TemporaryDirectory() as td:
            assets_dir = Path(td)
            r1 = vpo.lint_plan_structure(unanchored, assets_dir)
            self.assertFalse(r1["passed"])
            self.assertTrue(any("visual anchor" in e for e in r1["errors"]))

            r2 = vpo.lint_plan_structure(missing_asset, assets_dir)
            self.assertFalse(r2["passed"])
            self.assertTrue(any("missing landmark asset" in e for e in r2["errors"]))

    def test_lint_passes_valid_anchored_plan(self) -> None:
        plan = {
            "checkpoint": {
                "id": "20.99-valid",
                "events": [
                    {
                        "id": "anchored_walk",
                        "kind": "walk",
                        "args": {
                            "timed_sticks": [[0.0, 1.0, 0.0, 0.0, 12000]],
                            "keyframe": {"references": [{"image": "ok.png"}]},
                        },
                    }
                ],
            }
        }
        with tempfile.TemporaryDirectory() as td:
            assets_dir = Path(td)
            (assets_dir / "ok.png").write_bytes(b"png")
            res = vpo.lint_plan_structure(plan, assets_dir)
            self.assertTrue(res["passed"])
            self.assertEqual(res["errors"], [])

    def test_gate_a_probe_jsonl_evaluation(self) -> None:
        samples = [("scarlet_overworld-pokemon", Path("frame1.jpg")), ("violet_sample", Path("frame2.jpg"))]
        rows = [
            {
                "image": "frame1.jpg",
                "probes": {
                    "sv.overworld_pokemon": {
                        "blobs": [
                            # Inside PLAYER_BOX -> caught by mask, 0 leaked
                            {"x": 930.0, "y": 540.0, "w": 40.0, "h": 40.0, "fill": 0.8, "ground": 0.6},
                        ]
                    },
                    "sv.cave_pokemon": {"blobs": []},
                    "sv.alert_mark": {
                        "blobs": [
                            # Inside PACK_BOX -> masked out
                            {"x": 950.0, "y": 650.0, "w": 12.0, "h": 40.0, "fill": 0.8, "ground": 0.7},
                        ]
                    },
                },
            },
            {
                "image": "frame2.jpg",
                "probes": {
                    "sv.overworld_pokemon": {"blobs": []},
                    "sv.cave_pokemon": {"blobs": []},
                    "sv.alert_mark": {"blobs": []},
                },
            },
        ]
        res = vpo.evaluate_gate_a_rows(samples, rows)
        self.assertTrue(res["passed"])
        self.assertEqual(res["frames_checked"], 2)
        self.assertEqual(res["violet_frames_checked"], 1)
        self.assertEqual(res["raw_on_player_caught_by_mask"], 1)
        self.assertEqual(res["on_player_after_mask"], 0)
        self.assertEqual(res["alert_on_pack_after_mask"], 0)

        empty_res = vpo.evaluate_gate_a_rows([], [])
        self.assertFalse(empty_res["passed"])


@unittest.skipUnless(PROBE_IMAGES.is_file(), "probe_images binary not available (set GAMEPILOT_PROBE_IMAGES)")
class TestVerifyPlanOfflineIntegration(unittest.TestCase):
    def test_passes_synthetic_anchored_plan_with_real_probe_images(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            assets_dir = td_p / "landmarks"
            assets_dir.mkdir()
            target_run = td_p / "target_run"
            (target_run / "frames").mkdir(parents=True)

            # Create a textured 1920x1080 landmark PNG and matching target frame, plus distinct negative frame
            target_img = _make_textured_image(7, width=1920, height=1080)
            neg_img = np.full((1080, 1920, 3), 40, dtype=np.uint8)

            cv2.imwrite(str(assets_dir / "synthetic-landmark.png"), target_img)
            cv2.imwrite(str(target_run / "frames" / "000001.jpg"), target_img, [int(cv2.IMWRITE_JPEG_QUALITY), 92])
            neg_path = td_p / "negative.jpg"
            cv2.imwrite(str(neg_path), neg_img, [int(cv2.IMWRITE_JPEG_QUALITY), 90])

            plan = {
                "format": "gamepilot-checkpoint/1",
                "game": "sv",
                "checkpoint": {
                    "id": "20.99-synthetic-pass",
                    "title": "Synthetic offline verify pass",
                    "events": [
                        {
                            "id": "to_landmark",
                            "kind": "walk",
                            "args": {
                                "timed_sticks": [[0.0, 1.0, 0.0, 0.0, 12000]],
                                "keyframe": {"references": [{"image": "synthetic-landmark.png"}]},
                            },
                        }
                    ],
                },
            }
            plan_path = td_p / "pass.plan.json"
            plan_path.write_text(json.dumps(plan), encoding="utf-8")

            res = subprocess.run(
                [
                    sys.executable, str(VERIFY_PY), str(plan_path),
                    "--probe-images", str(PROBE_IMAGES),
                    "--assets-dir", str(assets_dir),
                    "--target-run", str(target_run),
                    "--negative-frame", str(neg_path),
                    "--json",
                ],
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
            data = json.loads(res.stdout)
            self.assertTrue(data["passed"])
            self.assertTrue(data["lint"]["passed"])
            self.assertTrue(data["gate_a"]["passed"])
            self.assertGreaterEqual(data["gate_a"]["frames_checked"], 16)
            self.assertEqual(data["gate_a"]["on_player_after_mask"], 0)
            self.assertTrue(data["gate_b"]["passed"])
            self.assertEqual(len(data["gate_b"]["assets"]), 1)
            self.assertGreaterEqual(data["gate_b"]["assets"][0]["target_peak"], 18)
            self.assertLess(data["gate_b"]["assets"][0]["neg_peak"], 10)

    def test_rejects_unanchored_walk_plan_cli(self) -> None:
        bad_plan = {
            "format": "gamepilot-checkpoint/1",
            "game": "sv",
            "checkpoint": {
                "id": "20.99-unanchored",
                "title": "Test unanchored",
                "events": [
                    {
                        "id": "blind_walk",
                        "kind": "walk",
                        "args": {"timed_sticks": [[0.0, 1.0, 0.0, 0.0, 20000]]},
                    }
                ],
            },
        }
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "bad.plan.json"
            p.write_text(json.dumps(bad_plan), encoding="utf-8")
            res = subprocess.run(
                [
                    sys.executable, str(VERIFY_PY), str(p),
                    "--probe-images", str(PROBE_IMAGES),
                    "--json",
                ],
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(res.returncode, 1)
            data = json.loads(res.stdout)
            self.assertFalse(data["lint"]["passed"])
            self.assertTrue(any("visual anchor" in e for e in data["lint"]["errors"]))
            self.assertTrue(data["gate_a"]["passed"])


class TestPreflightAzRun(unittest.TestCase):
    def _make_fresh_bin(self, td: Path) -> Path:
        p = td / "fake_gamepilot"
        p.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        p.chmod(p.stat().st_mode | stat.S_IXUSR)
        return p

    def _make_fake_daemon(self, td: Path, *, with_keyframe: bool = True) -> Path:
        p = td / ("good_daemon" if with_keyframe else "bad_daemon")
        body = "#!/bin/sh\necho core.keyframe_match@1\n" if with_keyframe else "#!/bin/sh\necho no_kf\n"
        p.write_text(body, encoding="utf-8")
        p.chmod(p.stat().st_mode | stat.S_IXUSR)
        return p

    def _run_preflight(self, gp_bin: Path, *args: str) -> subprocess.CompletedProcess[str]:
        env = dict(os.environ)
        env["GAMEPILOT_BIN"] = str(gp_bin)
        return subprocess.run(
            ["sh", str(PREFLIGHT_SH), *args],
            capture_output=True, text=True, env=env, check=False,
        )

    def test_valid_testing_probe_passes(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            res = self._run_preflight(
                gp,
                "--kind", "probe", "--",
                "sv.autostory", "--daemon", str(daemon),
                "--options", "game=scarlet",
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--no-save-after-pass", "--record",
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("PASS", res.stdout)

    def test_valid_verification_passes(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            res = self._run_preflight(
                gp,
                "--mode", "verification", "--runs", "3", "--record",
                "--options", "game=violet",
                "--daemon", str(daemon),
            )
            self.assertEqual(res.returncode, 0, res.stderr)

    def test_rejects_missing_game_option(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            res = self._run_preflight(
                gp,
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--no-save-after-pass", "--record",
                "--daemon", str(daemon),
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("game=scarlet", res.stderr)

    def test_rejects_testing_missing_no_save_or_bad_retries(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            r1 = self._run_preflight(
                gp,
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--record", "--options", "game=scarlet", "--daemon", str(daemon),
            )
            self.assertNotEqual(r1.returncode, 0)
            self.assertIn("--no-save-after-pass", r1.stderr)

            r2 = self._run_preflight(
                gp,
                "--kind", "probe", "--", "--runs", "1", "--retries", "1",
                "--no-save-after-pass", "--record",
                "--options", "game=scarlet", "--daemon", str(daemon),
            )
            self.assertNotEqual(r2.returncode, 0)
            self.assertIn("--retries 0", r2.stderr)

    def test_rejects_verification_runs_not_3(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            res = self._run_preflight(
                gp,
                "--mode", "verification", "--runs", "1", "--record",
                "--options", "game=violet", "--daemon", str(daemon),
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("--runs 3", res.stderr)

    def test_rejects_daemon_without_keyframe_match(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            bad_daemon = self._make_fake_daemon(td_p, with_keyframe=False)
            res = self._run_preflight(
                gp,
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--no-save-after-pass", "--record",
                "--options", "game=scarlet", "--daemon", str(bad_daemon),
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("core.keyframe_match@1", res.stderr)

    def test_rejects_stale_gamepilot_bin(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            td_p = Path(td)
            gp = self._make_fresh_bin(td_p)
            daemon = self._make_fake_daemon(td_p, with_keyframe=True)
            # Set mtime to year 2000 so src/**/*.ml is strictly newer
            os.utime(gp, (946684800, 946684800))
            res = self._run_preflight(
                gp,
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--no-save-after-pass", "--record",
                "--options", "game=scarlet", "--daemon", str(daemon),
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("older than source", res.stderr)

    @unittest.skipUnless(DAEMON_BIN.is_file(), "gamepilot_daemon binary not available (set GAMEPILOT_DAEMON)")
    def test_real_daemon_passes_preflight(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            gp = self._make_fresh_bin(Path(td))
            res = self._run_preflight(
                gp,
                "--kind", "probe", "--",
                "sv.autostory", "--daemon", str(DAEMON_BIN),
                "--options", "game=scarlet",
                "--mode", "testing", "--runs", "1", "--retries", "0",
                "--no-save-after-pass", "--record",
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("PASS", res.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)

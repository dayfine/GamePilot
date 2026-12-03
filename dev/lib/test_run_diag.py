#!/usr/bin/env python3
# harness: project
"""Unit tests for dev/lib/run_diag.py."""
from __future__ import annotations

import contextlib
import gzip
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_diag  # noqa: E402


def write_jsonl(path: Path, rows: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as fh:
        for row in rows:
            fh.write(json.dumps(row) + "\n")


def make_motion_frame(
    t_ms: float,
    *,
    dx: float = 0.0,
    dy: float = 0.0,
    speed: float = 0.0,
    response: float = 0.8,
    dt_ms: float = 100.0,
    extra_probes: dict | None = None,
) -> dict:
    probes: dict = {
        "swsh.overworld_flow": {
            "kind": "core.motion_flow@1",
            "dx": dx,
            "dy": dy,
            "speed": speed,
            "div": 0.0,
            "response": response,
            "coherence": 0.9,
            "dt_ms": dt_ms,
        }
    }
    if extra_probes:
        probes.update(extra_probes)
    return {
        "conn": 1,
        "dir": "out",
        "t_ms": t_ms,
        "msg": {
            "jsonrpc": "2.0",
            "method": "frame",
            "params": {"seq": int(t_ms // 16), "t_ms": t_ms, "probes": probes},
        },
    }


def make_submit(t_ms: float, commands: list[dict]) -> dict:
    return {
        "conn": 1,
        "dir": "in",
        "t_ms": t_ms,
        "msg": {
            "jsonrpc": "2.0",
            "id": int(t_ms),
            "method": "submit",
            "params": {"batch_id": f"b{int(t_ms)}", "commands": commands},
        },
    }


class RunDiagTest(unittest.TestCase):
    def _build_full_run(self, run_dir: Path, *, gzip_wire: bool = False) -> None:
        run_dir.mkdir(parents=True, exist_ok=True)
        (run_dir / "summary.txt").write_text(
            "FAIL 02-route1 run 1 at #4 walk_north: motion stall after 300ms\n",
            encoding="utf-8",
        )
        (run_dir / "run.json").write_text(
            json.dumps(
                {
                    "run": run_dir.name,
                    "checkpoint": "02-route1",
                    "result": "fail",
                    "at": "#4 walk_north",
                    "reason": "motion stall after 300ms",
                    "started_ms": 1700000000000,
                    "ended_ms": 1700000025500,
                }
            ),
            encoding="utf-8",
        )
        (run_dir / "failure.png").write_bytes(b"\x89PNG\r\n\x1a\n")

        frames = [
            {"n": 1, "file": "000001.jpg", "seq": 60, "t_ms": 1000.0, "step": "#3 talk_mom", "why": "step"},
            {"n": 2, "file": "000002.jpg", "seq": 600, "t_ms": 10000.0, "step": "#4 walk_north", "why": "step"},
            {"n": 3, "file": "000003.jpg", "seq": 660, "t_ms": 11000.0, "step": "#4 walk_north", "why": "tick"},
            {"n": 4, "file": "000004.jpg", "seq": 720, "t_ms": 12000.0, "step": "#4 walk_north", "why": "tick"},
            {"n": 5, "file": "000005.jpg", "seq": 780, "t_ms": 13000.0, "step": "#4 walk_north", "why": "tick"},
            {"n": 6, "file": "000006.jpg", "seq": 840, "t_ms": 14000.0, "step": "#4 walk_north", "why": "failure"},
        ]
        write_jsonl(run_dir / "frames" / "index.jsonl", frames)

        story_lines = [
            "[Run] 02-route1 #3 talk_mom: starting dialog",
            "  pressed A to advance",
            "[Run] 02-route1 #4 walk_north: starting walk",
        ] + [f"  walk_north detail line {i}" for i in range(1, 13)]
        (run_dir / "story.log").write_text("\n".join(story_lines) + "\n", encoding="utf-8")

        wire_rows = [
            # Earlier step (before window start t=10000.0) -> should be ignored
            make_submit(2000.0, [{"press": ["A"], "hold_ms": 80}]),
            make_motion_frame(2100.0, dx=0.0, dy=0.05, speed=0.05, response=0.9, dt_ms=100.0),
            # Inside #4 walk_north window:
            make_submit(
                10100.0,
                [
                    {"press": ["B"], "left_stick": [0.0, 1.0], "hold_ms": 1200, "cooldown_ms": 0},
                    {"wait_ms": 100},
                ],
            ),
            # Warm-up (dt_ms == 0 -> invalid)
            make_motion_frame(10200.0, dx=0.0, dy=0.0, speed=0.0, response=0.9, dt_ms=0.0),
            # Fade / low response (response 0.10 < 0.25 -> invalid)
            make_motion_frame(
                10300.0,
                dx=0.0,
                dy=0.0,
                speed=0.0,
                response=0.10,
                dt_ms=100.0,
                extra_probes={
                    "swsh.fade": {"kind": "core.color_stats@1", "mean": [5.0, 5.0, 5.0]},
                    "swsh.dialog": {"kind": "core.color_count@1", "fraction": 0.05},
                },
            ),
            # Moving north: optical flow dy > 0, dx = 0 -> atan2(-0, +dy) = 0 deg
            make_motion_frame(
                10900.0,
                dx=0.0,
                dy=0.02,
                speed=0.02,
                response=0.75,
                dt_ms=100.0,
                extra_probes={
                    "swsh.fade": {"kind": "core.color_stats@1", "mean": [120.0, 125.0, 130.0]},
                    "swsh.dialog": {"kind": "core.color_count@1", "fraction": 0.05},
                },
            ),
            make_motion_frame(11100.0, dx=-0.01, dy=0.02, speed=0.02236, response=0.80, dt_ms=100.0),
            make_motion_frame(11900.0, dx=0.0, dy=0.02, speed=0.02, response=0.85, dt_ms=100.0),
            # Final stall onset at 12800ms (4 consecutive slow frames x 100ms = 400ms)
            make_submit(12700.0, [{"macro": "nudge_north"}, {"press": ["B"], "left_stick": [0.0, 1.0], "hold_ms": 800}]),
            make_motion_frame(
                12800.0,
                dx=0.0,
                dy=0.0005,
                speed=0.0005,
                response=0.70,
                dt_ms=100.0,
                extra_probes={"swsh.dialog": {"kind": "core.color_count@1", "fraction": 0.82}},
            ),
            make_motion_frame(12900.0, dx=0.0, dy=0.0002, speed=0.0002, response=0.72, dt_ms=100.0),
            make_motion_frame(13000.0, dx=0.0, dy=0.0001, speed=0.0001, response=0.71, dt_ms=100.0),
            make_motion_frame(13100.0, dx=0.0, dy=0.0001, speed=0.0001, response=0.69, dt_ms=100.0),
        ]

        if gzip_wire:
            with gzip.open(run_dir / "wire.jsonl.gz", "wt", encoding="utf-8") as fh:
                for row in wire_rows:
                    fh.write(json.dumps(row) + "\n")
        else:
            write_jsonl(run_dir / "wire.jsonl", wire_rows)

    def test_full_run_diagnostic_and_human_output(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "2026-12-03-02-route1-testing-1"
            self._build_full_run(run_dir)

            diag = run_diag.build_diagnostic(run_dir)
            self.assertEqual(diag["outcome"], "FAIL")
            self.assertEqual(diag["cause"], "motion stall after 300ms")
            self.assertEqual(diag["step"], "#4 walk_north")
            self.assertEqual(diag["event_id"], "walk_north")
            self.assertEqual(diag["duration_ms"], 25500.0)

            kf = diag["keyframes"]
            self.assertEqual(kf["event_start"]["path"], "frames/000002.jpg")
            self.assertEqual(kf["last_moving"]["path"], "frames/000003.jpg")
            self.assertEqual(kf["stall_onset"]["path"], "frames/000005.jpg")
            self.assertEqual(kf["failure"]["path"], "failure.png")
            self.assertEqual(kf["failure"]["t_ms"], 14000.0)

            wire = diag["wire"]
            self.assertEqual(wire["source"], "wire.jsonl")
            self.assertFalse(wire["truncated"])
            # 4 commands inside window; earlier step command at t=2000ms excluded.
            self.assertEqual(len(wire["commands"]), 4)
            self.assertIn("lstick=[0.00,1.00]", wire["commands"][0]["text"])
            self.assertIn("macro=nudge_north", wire["commands"][2]["text"])

            mf = wire["motion_flow"]
            self.assertEqual(mf["valid_frames"], 7)
            self.assertEqual(mf["invalid_frames"], 2)
            self.assertAlmostEqual(mf["min_response"], 0.10, places=2)
            self.assertAlmostEqual(mf["max_response"], 0.85, places=2)
            self.assertEqual(mf["longest_slow_streak_ms"], 400.0)
            self.assertAlmostEqual(mf["median_heading_deg"], 0.0, places=1)

            probes_changed = [tr["probe"] for tr in wire["transitions"]]
            self.assertIn("swsh.fade", probes_changed)
            self.assertIn("swsh.dialog", probes_changed)

            # Story log tail: last 10 lines of #4 walk_north only.
            self.assertEqual(len(diag["story_tail"]), 10)
            self.assertTrue(diag["story_tail"][-1].endswith("line 12"))
            self.assertFalse(any("talk_mom" in line for line in diag["story_tail"]))

            human = run_diag.format_human(diag)
            line_count = len(human.splitlines())
            self.assertGreaterEqual(line_count, 20)
            self.assertLessEqual(line_count, 42)
            self.assertIn("Motion flow (swsh.overworld_flow)", human)
            self.assertIn("failure.png", human)

    def test_gzipped_wire_log(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "2026-12-03-02-route1-testing-2"
            self._build_full_run(run_dir, gzip_wire=True)

            diag = run_diag.build_diagnostic(run_dir)
            self.assertEqual(diag["wire"]["source"], "wire.jsonl.gz")
            self.assertFalse(diag["wire"]["truncated"])
            self.assertEqual(diag["wire"]["motion_flow"]["valid_frames"], 7)
            self.assertEqual(len(diag["wire"]["commands"]), 4)

    def test_truncated_wire_log_graceful(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "2026-12-03-trunc-testing-1"
            run_dir.mkdir()
            (run_dir / "summary.txt").write_text("FAIL cp run 1 at #1 walk: died\n", encoding="utf-8")
            good_line = json.dumps(make_submit(500.0, [{"press": ["A"], "hold_ms": 50}]))
            (run_dir / "wire.jsonl").write_text(good_line + '\n{"conn":1,"dir":"out","msg":', encoding="utf-8")

            diag = run_diag.build_diagnostic(run_dir)
            self.assertTrue(diag["wire"]["truncated"])
            self.assertEqual(len(diag["wire"]["commands"]), 1)

    def test_missing_optional_files_graceful(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            run_dir = Path(tmp) / "2026-12-03-bare-testing-1"
            run_dir.mkdir()

            diag = run_diag.build_diagnostic(run_dir)
            self.assertEqual(diag["outcome"], "UNKNOWN")
            self.assertIsNone(diag["step"])
            self.assertIsNone(diag["wire"]["source"])
            self.assertEqual(diag["story_tail"], [])
            human = run_diag.format_human(diag)
            self.assertIn("no wire.jsonl", human)
            self.assertIn("no story.log", human)

    def test_step_resolution_fallbacks_and_override(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            # 1) Fallback to frames/index.jsonl failure mark
            run1 = Path(tmp) / "run1"
            run1.mkdir()
            write_jsonl(
                run1 / "frames" / "index.jsonl",
                [
                    {"n": 1, "file": "000001.jpg", "t_ms": 100.0, "step": "intro", "why": "step"},
                    {"n": 2, "file": "000002.jpg", "t_ms": 200.0, "step": "boss_fight", "why": "failure"},
                ],
            )
            diag1 = run_diag.build_diagnostic(run1)
            self.assertEqual(diag1["event_id"], "boss_fight")
            self.assertEqual(diag1["keyframes"]["failure"]["path"], "frames/000002.jpg")

            # 2) --step override
            diag_override = run_diag.build_diagnostic(run1, step_override="intro")
            self.assertEqual(diag_override["event_id"], "intro")
            self.assertEqual(diag_override["keyframes"]["event_start"]["path"], "frames/000001.jpg")

            # 3) Fallback to last step in story.log
            run2 = Path(tmp) / "run2"
            run2.mkdir()
            (run2 / "story.log").write_text(
                "[Run] 01-intro #1 wake_up: ok\n[Run] 01-intro #2 leave_house: stuck\n",
                encoding="utf-8",
            )
            diag2 = run_diag.build_diagnostic(run2)
            self.assertEqual(diag2["event_id"], "leave_house")

    def test_latest_fail_and_cli_json(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            runs_dir = Path(tmp) / "runs"
            runs_dir.mkdir()

            older_fail = runs_dir / "2026-12-01-cp-testing-1"
            older_fail.mkdir()
            (older_fail / "summary.txt").write_text("FAIL cp run 1 at #1 old: err\n", encoding="utf-8")
            (older_fail / "run.json").write_text(json.dumps({"ended_ms": 1000}), encoding="utf-8")

            newer_fail = runs_dir / "2026-12-02-cp-testing-1"
            newer_fail.mkdir()
            (newer_fail / "summary.txt").write_text("FAIL cp run 1 at #2 latest: boom\n", encoding="utf-8")
            (newer_fail / "run.json").write_text(json.dumps({"ended_ms": 2000}), encoding="utf-8")

            newest_pass = runs_dir / "2026-12-03-cp-testing-1"
            newest_pass.mkdir()
            (newest_pass / "summary.txt").write_text("PASS cp run 1\n", encoding="utf-8")
            (newest_pass / "run.json").write_text(json.dumps({"ended_ms": 3000}), encoding="utf-8")

            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                code = run_diag.main(["--runs-dir", str(runs_dir), "--latest-fail", "--json"])
            self.assertEqual(code, 0)
            payload = json.loads(buf.getvalue())
            self.assertEqual(payload["folder"], "2026-12-02-cp-testing-1")
            self.assertEqual(payload["event_id"], "latest")
            self.assertEqual(payload["cause"], "boom")


if __name__ == "__main__":
    unittest.main()

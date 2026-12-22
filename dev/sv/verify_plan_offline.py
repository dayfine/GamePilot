#!/usr/bin/env python3
"""Offline C++ probe_images verifier for SV Area Zero checkpoint plans.

Enforces three gates before any Switch console run:
  1. Plan structure lint:
     - Rejects "corridor": "grass" on any walk event whose total timed_sticks > 25000 ms.
     - Fails if an outdoor/cavern multi-leg walk lacks any align_camera, keyframe_pose,
       keyframe, keyframe_steer, or follow anchor.
     - Verifies every referenced landmark asset exists under the landmarks asset directory.
  2. Gate A (Cross-Game Reader False-Positive Gate):
     - Runs sv.overworld_pokemon, sv.cave_pokemon, and sv.alert_mark via C++ probe_images
       on committed Pokemon-free Scarlet fixtures (and an optional Violet sample run via
       --violet-sample or GAMEPILOT_VIOLET_SAMPLE_RUN), asserting 0 on_player-masked
       self-detections.
  3. Gate B (C++ probe_images Landmark Discrimination):
     - Runs every align_camera, follow, keyframe, and keyframe_steer asset referenced by
       the plan through C++ probe_images against target-run frames and wrong-station exit
       negative frames; asserts >= 18 SIFT inliers (or >= 0.68 NCC) on target frames and
       < 10 SIFT inliers (or < 0.50 NCC) on negative frames.

Usage:
  python3 dev/sv/verify_plan_offline.py <plan.json>
      [--target-run RUN_DIR ...] [--negative-frame IMG ...]
      [--violet-sample DIR] [--assets-dir DIR]
      [--probe-images BIN] [--json]
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

# Reuse exact OCaml blob filter logic from az_run_triage
sys.path.insert(0, str(Path(__file__).resolve().parent))
import az_run_triage as triage  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]

MAX_GRASS_CORRIDOR_MS = 25000
MIN_SIFT_INLIERS = 18
MAX_NEG_SIFT_INLIERS = 10
MIN_NCC_SCORE = 0.68
MAX_NEG_NCC_SCORE = 0.50

# Exact subscribe specs matching src/games/pokemon/sv/readers/lib/
READER_PROBES: list[dict[str, Any]] = [
    {
        "id": "sv.overworld_pokemon",
        "kind": "core.find@1",
        "box": {"x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0},
        "delivery": "every",
        "space": "hsv",
        "min_area": 100.0,
        "filters": [{"min": [16, 116, 91], "max": [28, 255, 255]}],
        "ground": {"filters": [{"min": [34, 55, 30], "max": [92, 255, 255]}], "margin": 12.0},
    },
    {
        "id": "sv.cave_pokemon",
        "kind": "core.find@1",
        "box": {"x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0},
        "delivery": "every",
        "space": "hsv",
        "min_area": 100.0,
        "min_size": [14.0, 14.0],
        "filters": [
            {"min": [11, 50, 95], "max": [32, 255, 255]},
            {"min": [164, 28, 140], "max": [179, 85, 220]},
            {"min": [0, 28, 140], "max": [6, 85, 220]},
            {"min": [114, 42, 115], "max": [148, 190, 255]},
        ],
        "ground": {"filters": [{"min": [94, 80, 55], "max": [110, 255, 180]}], "margin": 12.0},
    },
    {
        "id": "sv.alert_mark",
        "kind": "core.find@1",
        "box": {"x": 0.0, "y": 0.0, "w": 1.0, "h": 1.0},
        "delivery": "every",
        "space": "hsv",
        "min_area": 40.0,
        "filters": [{"min": [166, 90, 185], "max": [179, 185, 255]}],
        "ground": {"filters": [{"min": [0, 0, 195], "max": [179, 60, 255]}], "margin": 6.0},
    },
]

KEYFRAME_BOX = {"x": 0.0, "y": 0.0, "w": 1.0, "h": 250.0 / 360.0}
KEYFRAME_EXCLUDE = [
    {"x": 270.0 / 640.0, "y": 120.0 / 360.0, "w": 100.0 / 640.0, "h": 240.0 / 360.0},
    {"x": 500.0 / 640.0, "y": 230.0 / 360.0, "w": 140.0 / 640.0, "h": 130.0 / 360.0},
]


def default_probe_images() -> Path:
    env = os.environ.get("GAMEPILOT_PROBE_IMAGES")
    if env:
        return Path(env)
    return REPO_ROOT / "daemon" / "build" / "probe_images"


def default_violet_sample() -> Path | None:
    env = os.environ.get("GAMEPILOT_VIOLET_SAMPLE_RUN")
    if env:
        return Path(env)
    return None


def find_repo_root(plan_path: Path) -> Path:
    for parent in [plan_path.resolve().parent, *plan_path.resolve().parents]:
        if (parent / "src" / "games" / "pokemon" / "sv" / "assets").is_dir():
            return parent
    return REPO_ROOT


def run_probe_images(
    probe_bin: Path,
    probes: list[dict[str, Any]],
    assets_dir: Path,
    asset_files: list[str],
    images: list[Path],
) -> list[dict[str, Any]]:
    if not images:
        return []
    with tempfile.TemporaryDirectory(prefix="gp_verify_") as td:
        td_path = Path(td)
        for name in set(asset_files):
            src = assets_dir / name
            shutil.copy2(src, td_path / name)
        spec_path = td_path / "probes.json"
        spec_path.write_text(json.dumps({"probes": probes}), encoding="utf-8")
        cmd = [
            str(probe_bin),
            "--spec", str(spec_path),
            "--viewport", "native",
            "--game-size", "1920x1080",
            "--dt-ms", "250",
            *[str(p) for p in images],
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0:
            raise RuntimeError(f"probe_images failed (rc={proc.returncode}): {proc.stderr.strip()}")
        rows: list[dict[str, Any]] = []
        for line in proc.stdout.splitlines():
            line = line.strip()
            if line:
                rows.append(json.loads(line))
        return rows


def extract_plan_assets(plan: dict[str, Any]) -> list[dict[str, Any]]:
    """Extract all align_camera, follow, keyframe, keyframe_pose, and keyframe_steer assets."""
    assets: list[dict[str, Any]] = []
    events = (plan.get("checkpoint") or {}).get("events") or []
    for ev in events:
        eid = str(ev.get("id", ""))
        kind = str(ev.get("kind", ""))
        args = ev.get("args") or {}

        if kind == "align_camera" and args.get("template"):
            assets.append({
                "event": eid,
                "source": "align_camera",
                "mode": "ncc" if args.get("match", "ncc") == "ncc" else "template",
                "image": str(args["template"]),
                "area": args.get("area") or {"x": 0, "y": 0, "w": 1920, "h": 1080},
            })

        if kind == "keyframe_pose":
            for ref in args.get("references") or []:
                if isinstance(ref, dict) and ref.get("image"):
                    assets.append({
                        "event": eid,
                        "source": "keyframe_pose",
                        "mode": "keyframe",
                        "image": str(ref["image"]),
                    })

        follow = args.get("follow")
        if isinstance(follow, dict) and follow.get("template"):
            tpl_name = str(follow["template"])
            mode = (
                "station_huts"
                if tpl_name == "area-zero-station-huts.png"
                else ("ncc" if follow.get("match", "ncc") == "ncc" else "template")
            )
            assets.append({
                "event": eid,
                "source": "follow",
                "mode": mode,
                "image": tpl_name,
                "area": follow.get("area") or {"x": 0, "y": 0, "w": 1920, "h": 1080},
            })

        kf = args.get("keyframe")
        if isinstance(kf, dict):
            for ref in kf.get("references") or []:
                if isinstance(ref, dict) and ref.get("image"):
                    assets.append({
                        "event": eid,
                        "source": "keyframe",
                        "mode": "keyframe",
                        "image": str(ref["image"]),
                    })

        kfs = args.get("keyframe_steer")
        if isinstance(kfs, dict):
            for wp in kfs.get("waypoints") or []:
                if isinstance(wp, dict) and wp.get("image"):
                    assets.append({
                        "event": eid,
                        "source": "keyframe_steer",
                        "mode": "keyframe",
                        "image": str(wp["image"]),
                    })
    return assets


def lint_plan_structure(plan: dict[str, Any], assets_dir: Path) -> dict[str, Any]:
    errors: list[str] = []
    warnings: list[str] = []
    events = (plan.get("checkpoint") or {}).get("events") or []

    has_any_anchor = False
    outdoor_walk_count = 0

    for ev in events:
        eid = str(ev.get("id", ""))
        kind = str(ev.get("kind", ""))
        args = ev.get("args") or {}

        if kind in ("align_camera", "keyframe_pose"):
            has_any_anchor = True

        if kind == "walk":
            sticks = args.get("timed_sticks") or []
            total_ms = sum(int(s[4]) for s in sticks if isinstance(s, list) and len(s) >= 5)
            corridor = args.get("corridor")
            if corridor == "grass" and total_ms > MAX_GRASS_CORRIDOR_MS:
                errors.append(
                    f"event '{eid}': corridor='grass' rejected on walk with {total_ms} ms > {MAX_GRASS_CORRIDOR_MS} ms"
                )
            if args.get("keyframe_steer") or args.get("keyframe") or args.get("follow"):
                has_any_anchor = True
            if total_ms >= 8000 and eid != "back_out":
                outdoor_walk_count += 1

    if outdoor_walk_count >= 1 and not has_any_anchor:
        errors.append(
            "outdoor/cavern walk lacks any visual anchor (align_camera, keyframe_pose, keyframe, keyframe_steer, or follow)"
        )

    assets = extract_plan_assets(plan)
    for a in assets:
        if not (assets_dir / a["image"]).is_file():
            errors.append(f"missing landmark asset for '{a['event']}': {a['image']}")

    return {"passed": not errors, "errors": errors, "warnings": warnings}


def sample_run_frames(
    run_dir: Path,
    *,
    max_frames: int = 24,
    start_n: int | None = None,
    end_n: int | None = None,
) -> list[Path]:
    fdir = run_dir / "frames"
    if not fdir.is_dir():
        return []
    jpgs = sorted(fdir.glob("*.jpg"))
    if start_n is not None or end_n is not None:
        filtered: list[Path] = []
        for p in jpgs:
            try:
                n = int(p.stem)
            except ValueError:
                continue
            if start_n is not None and n < start_n:
                continue
            if end_n is not None and n > end_n:
                continue
            filtered.append(p)
        jpgs = filtered
    if len(jpgs) <= max_frames:
        return jpgs
    step = max(1, len(jpgs) // max_frames)
    return jpgs[::step][:max_frames]


def collect_gate_a_samples(
    repo_root: Path, violet_sample: Path | None = None
) -> list[tuple[str, Path]]:
    """Collect committed Pokemon-free Scarlet fixtures and optional Violet sample frames."""
    samples: list[tuple[str, Path]] = []
    images_root = repo_root / "src" / "games" / "pokemon" / "sv" / "readers" / "test" / "images"
    for sub in ("overworld-pokemon", "cave-pokemon"):
        sub_dir = images_root / sub
        if sub_dir.is_dir():
            for p in sorted(sub_dir.glob("none-*.jpg")):
                samples.append((f"scarlet_{sub}", p))

    if violet_sample is not None and violet_sample.is_dir():
        if (violet_sample / "frames").is_dir():
            for p in sample_run_frames(violet_sample, max_frames=12):
                samples.append(("violet_sample", p))
        else:
            imgs = sorted(
                p for p in violet_sample.iterdir()
                if p.is_file() and p.suffix.lower() in (".jpg", ".jpeg", ".png")
            )
            step = max(1, len(imgs) // 12) if len(imgs) > 12 else 1
            for p in imgs[::step][:12]:
                samples.append(("violet_sample", p))

    return samples


def evaluate_gate_a_rows(
    samples: list[tuple[str, Path]], rows: list[dict[str, Any]]
) -> dict[str, Any]:
    """Evaluate C++ probe_images JSONL rows for Gate A false positives."""
    if not samples:
        return {
            "passed": False,
            "errors": ["Gate A: no Scarlet/Violet corpus frames found on disk"],
            "frames_checked": 0,
            "violet_frames_checked": 0,
            "raw_on_player_caught_by_mask": 0,
            "on_player_after_mask": 0,
            "alert_on_pack_after_mask": 0,
        }

    on_player_after_mask = 0
    raw_on_player_caught = 0
    alert_on_pack_after_mask = 0
    violet_frames = sum(1 for tag, _ in samples if tag == "violet_sample")
    errors: list[str] = []

    for (_, _), row in zip(samples, rows):
        probes = row.get("probes") or {}
        for pid, is_fn in (
            ("sv.overworld_pokemon", triage.is_overworld_pokemon),
            ("sv.cave_pokemon", triage.is_cave_pokemon),
        ):
            blobs = (probes.get(pid) or {}).get("blobs") or []
            for b in blobs:
                if is_fn(b, mask_player=False) and triage.blob_on_player(b):
                    raw_on_player_caught += 1
                if is_fn(b, mask_player=True) and triage.blob_on_player(b):
                    on_player_after_mask += 1
        alert_blobs = (probes.get("sv.alert_mark") or {}).get("blobs") or []
        for b in alert_blobs:
            if triage.is_alert_mark(b, mask_pack=True) and triage.blob_on_pack(b):
                alert_on_pack_after_mask += 1

    if on_player_after_mask > 0:
        errors.append(f"Gate A: {on_player_after_mask} on_player detections leaked past mask")
    if alert_on_pack_after_mask > 0:
        errors.append(f"Gate A: {alert_on_pack_after_mask} alert_mark detections on player pack")

    return {
        "passed": not errors,
        "frames_checked": len(rows),
        "violet_frames_checked": violet_frames,
        "raw_on_player_caught_by_mask": raw_on_player_caught,
        "on_player_after_mask": on_player_after_mask,
        "alert_on_pack_after_mask": alert_on_pack_after_mask,
        "errors": errors,
    }


def run_gate_a(
    probe_bin: Path,
    repo_root: Path,
    assets_dir: Path,
    violet_sample: Path | None = None,
) -> dict[str, Any]:
    """Cross-game reader false-positive gate on Pokemon-free Scarlet & optional Violet frames."""
    samples = collect_gate_a_samples(repo_root, violet_sample=violet_sample)
    if not samples:
        return evaluate_gate_a_rows([], [])

    images = [p for _, p in samples]
    rows = run_probe_images(probe_bin, READER_PROBES, assets_dir, [], images)
    return evaluate_gate_a_rows(samples, rows)


def run_gate_b(
    probe_bin: Path,
    assets_dir: Path,
    plan: dict[str, Any],
    target_runs: list[Path],
    negative_frames: list[Path],
) -> dict[str, Any]:
    assets = extract_plan_assets(plan)
    if not assets:
        return {
            "passed": True,
            "target_frames_checked": 0,
            "negative_frames_checked": 0,
            "assets": [],
            "errors": [],
        }

    missing = [a["image"] for a in assets if not (assets_dir / a["image"]).is_file()]
    if missing:
        return {
            "passed": False,
            "target_frames_checked": 0,
            "negative_frames_checked": 0,
            "assets": [],
            "errors": [f"Gate B: missing assets: {', '.join(missing)}"],
        }

    # Build probe specs for all assets
    probes: list[dict[str, Any]] = []
    asset_files: list[str] = []
    kf_assets = [a for a in assets if a["mode"] == "keyframe"]
    huts_assets = [a for a in assets if a["mode"] == "station_huts"]
    tpl_assets = [a for a in assets if a["mode"] not in ("keyframe", "station_huts")]

    if huts_assets:
        probes.append({
            "id": "sv.station_huts.stripes",
            "kind": "core.find@1",
            "box": {"x": 0.0, "y": 0.0, "w": 1.0, "h": 450.0 / 1080.0},
            "delivery": "every",
            "space": "hsv",
            "filters": [{"min": [103, 100, 160], "max": [114, 255, 255]}],
            "min_area": 40.0,
        })

    if kf_assets:
        refs = [a["image"] for a in kf_assets]
        asset_files.extend(refs)
        probes.append({
            "id": "gate_b_keyframes",
            "kind": "core.keyframe_match@1",
            "box": KEYFRAME_BOX,
            "delivery": "latest",
            "exclude": KEYFRAME_EXCLUDE,
            "features": 1500,
            "min_dt_ms": 0.0,
            "ransac_px": 6.0,
            "ratio": 0.75,
            "references": refs,
            "work_width": 640,
        })

    for idx, a in enumerate(tpl_assets):
        asset_files.append(a["image"])
        area = a["area"]
        box = {
            "x": float(area["x"]) / 1920.0,
            "y": float(area["y"]) / 1080.0,
            "w": float(area["w"]) / 1920.0,
            "h": float(area["h"]) / 1080.0,
        }
        probes.append({
            "id": f"gate_b_tpl_{idx}",
            "kind": "core.template_ncc@1" if a["mode"] == "ncc" else "core.template_match@1",
            "box": box,
            "delivery": "latest",
            "template": a["image"],
        })

    target_images: list[Path] = []
    for r in target_runs:
        target_images.extend(sample_run_frames(r, max_frames=36))

    target_rows = run_probe_images(probe_bin, probes, assets_dir, asset_files, target_images)
    neg_rows = run_probe_images(probe_bin, probes, assets_dir, asset_files, negative_frames)

    results: list[dict[str, Any]] = []
    errors: list[str] = []

    # Score keyframe assets
    for idx, a in enumerate(kf_assets):
        best_tgt = 0
        best_tgt_img = ""
        for row in target_rows:
            hits = (row.get("probes", {}).get("gate_b_keyframes") or {}).get("hits") or []
            if idx < len(hits):
                inl = int(hits[idx].get("inliers", 0))
                if inl > best_tgt:
                    best_tgt = inl
                    best_tgt_img = Path(row["image"]).name
        best_neg = 0
        for row in neg_rows:
            hits = (row.get("probes", {}).get("gate_b_keyframes") or {}).get("hits") or []
            if idx < len(hits):
                best_neg = max(best_neg, int(hits[idx].get("inliers", 0)))
        ok_tgt = (not target_images) or (best_tgt >= MIN_SIFT_INLIERS)
        ok_neg = (not negative_frames) or (best_neg < MAX_NEG_SIFT_INLIERS)
        if not ok_tgt:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) peak target inliers={best_tgt} < {MIN_SIFT_INLIERS}"
            )
        if not ok_neg:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) negative frame inliers={best_neg} >= {MAX_NEG_SIFT_INLIERS}"
            )
        results.append({
            "event": a["event"],
            "image": a["image"],
            "mode": "keyframe",
            "target_peak": best_tgt,
            "target_frame": best_tgt_img,
            "neg_peak": best_neg,
            "passed": ok_tgt and ok_neg,
        })

    # Score Station_huts HSV stripe assets (total pixels >= 1200 on target, < 600 on neg)
    for a in huts_assets:
        best_tgt = 0.0
        best_tgt_img = ""
        for row in target_rows:
            blobs = (row.get("probes", {}).get("sv.station_huts.stripes") or {}).get("blobs") or []
            px = sum(float(b.get("fill", 0.0)) * float(b.get("w", 0.0)) * float(b.get("h", 0.0)) for b in blobs)
            if px > best_tgt:
                best_tgt = px
                best_tgt_img = Path(row["image"]).name
        best_neg = 0.0
        for row in neg_rows:
            blobs = (row.get("probes", {}).get("sv.station_huts.stripes") or {}).get("blobs") or []
            px = sum(float(b.get("fill", 0.0)) * float(b.get("w", 0.0)) * float(b.get("h", 0.0)) for b in blobs)
            best_neg = max(best_neg, px)
        ok_tgt = (not target_images) or (best_tgt >= 1200.0)
        ok_neg = (not negative_frames) or (best_neg < 600.0)
        if not ok_tgt:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) peak station_huts pixels={best_tgt:.0f} < 1200"
            )
        if not ok_neg:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) negative station_huts pixels={best_neg:.0f} >= 600"
            )
        results.append({
            "event": a["event"],
            "image": a["image"],
            "mode": "station_huts",
            "target_peak": round(best_tgt, 1),
            "target_frame": best_tgt_img,
            "neg_peak": round(best_neg, 1),
            "passed": ok_tgt and ok_neg,
        })

    # Score template/NCC assets
    for idx, a in enumerate(tpl_assets):
        pid = f"gate_b_tpl_{idx}"
        best_tgt = -1.0
        best_tgt_img = ""
        for row in target_rows:
            val = row.get("probes", {}).get(pid) or {}
            sc = float(val.get("score", -1.0))
            if sc > best_tgt:
                best_tgt = sc
                best_tgt_img = Path(row["image"]).name
        best_neg = -1.0
        for row in neg_rows:
            val = row.get("probes", {}).get(pid) or {}
            best_neg = max(best_neg, float(val.get("score", -1.0)))
        ok_tgt = (not target_images) or (best_tgt >= MIN_NCC_SCORE)
        ok_neg = (not negative_frames) or (best_neg < MAX_NEG_NCC_SCORE)
        if not ok_tgt:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) peak target score={best_tgt:.3f} < {MIN_NCC_SCORE}"
            )
        if not ok_neg:
            errors.append(
                f"Gate B: {a['image']} ({a['event']}) negative frame score={best_neg:.3f} >= {MAX_NEG_NCC_SCORE}"
            )
        results.append({
            "event": a["event"],
            "image": a["image"],
            "mode": a["mode"],
            "target_peak": round(best_tgt, 3),
            "target_frame": best_tgt_img,
            "neg_peak": round(best_neg, 3),
            "passed": ok_tgt and ok_neg,
        })

    return {
        "passed": not errors,
        "target_frames_checked": len(target_rows),
        "negative_frames_checked": len(neg_rows),
        "assets": results,
        "errors": errors,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Offline C++ probe_images verifier for SV Area Zero plans.")
    ap.add_argument("plan", type=Path, help="Path to .plan.json")
    ap.add_argument("--target-run", type=Path, action="append", default=[], help="Target Console A run directory")
    ap.add_argument("--negative-frame", type=Path, action="append", default=[], help="Negative (wrong-station) frame")
    ap.add_argument(
        "--violet-sample",
        type=Path,
        default=default_violet_sample(),
        help="Optional Violet run or image directory for Gate A (default: $GAMEPILOT_VIOLET_SAMPLE_RUN)",
    )
    ap.add_argument(
        "--assets-dir",
        type=Path,
        default=None,
        help="Override landmarks asset directory (default: src/games/pokemon/sv/assets/landmarks)",
    )
    ap.add_argument(
        "--probe-images",
        type=Path,
        default=default_probe_images(),
        help="Path to C++ probe_images binary (default: $GAMEPILOT_PROBE_IMAGES or daemon/build/probe_images)",
    )
    ap.add_argument("--json", action="store_true", help="Emit JSON output")
    args = ap.parse_args(argv)

    plan_path = args.plan.expanduser().resolve()
    if not plan_path.is_file():
        print(f"verify_plan_offline: plan not found: {plan_path}", file=sys.stderr)
        return 2
    probe_bin = args.probe_images.expanduser().resolve()
    if not probe_bin.is_file():
        print(f"verify_plan_offline: probe_images binary not found: {probe_bin}", file=sys.stderr)
        return 2

    plan = json.loads(plan_path.read_text(encoding="utf-8"))
    plan_id = str((plan.get("checkpoint") or {}).get("id") or plan_path.stem)
    repo_root = find_repo_root(plan_path)
    assets_dir = (
        args.assets_dir.expanduser().resolve()
        if args.assets_dir is not None
        else repo_root / "src" / "games" / "pokemon" / "sv" / "assets" / "landmarks"
    )
    violet_sample = args.violet_sample.expanduser().resolve() if args.violet_sample is not None else None

    target_runs = [p.expanduser().resolve() for p in args.target_run]
    neg_frames = [p.expanduser().resolve() for p in args.negative_frame]

    lint_res = lint_plan_structure(plan, assets_dir)
    gate_a = run_gate_a(probe_bin, repo_root, assets_dir, violet_sample=violet_sample)
    gate_b = run_gate_b(probe_bin, assets_dir, plan, target_runs, neg_frames)

    passed = lint_res["passed"] and gate_a["passed"] and gate_b["passed"]
    report = {
        "plan": str(plan_path),
        "plan_id": plan_id,
        "passed": passed,
        "lint": lint_res,
        "gate_a": gate_a,
        "gate_b": gate_b,
    }

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        status = "PASS" if passed else "FAIL"
        print(f"=== Offline Plan Verify: {plan_id} [{status}] ===")
        print(f"Structure lint: {'PASS' if lint_res['passed'] else 'FAIL'}")
        for e in lint_res["errors"]:
            print(f"  [ERR] {e}")
        print(
            f"Gate A (Reader FP): {'PASS' if gate_a['passed'] else 'FAIL'} "
            f"(frames={gate_a.get('frames_checked', 0)}, "
            f"violet={gate_a.get('violet_frames_checked', 0)}, "
            f"raw_on_player_caught={gate_a.get('raw_on_player_caught_by_mask', 0)}, "
            f"on_player_leaked={gate_a.get('on_player_after_mask', 0)})"
        )
        for e in gate_a.get("errors") or []:
            print(f"  [ERR] {e}")
        print(
            f"Gate B (Landmarks): {'PASS' if gate_b['passed'] else 'FAIL'} "
            f"(tgt_frames={gate_b.get('target_frames_checked', 0)}, neg_frames={gate_b.get('negative_frames_checked', 0)})"
        )
        for a in gate_b.get("assets") or []:
            mark = "OK" if a["passed"] else "FAIL"
            print(
                f"  [{mark}] {a['image']} ({a['event']}, {a['mode']}): "
                f"tgt={a['target_peak']} ({a['target_frame']}) neg={a['neg_peak']}"
            )
        for e in gate_b.get("errors") or []:
            print(f"  [ERR] {e}")

    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Stitch up to 4 frames (or a run_diag.py failure bundle) into one 2x2 contact sheet.

Keeps LLM vision cost to 1 image read per novel stall or section framing.

Usage:
  python3 dev/sv/contact_sheet.py --run-dir RUN_DIR --out OUT.jpg
  python3 dev/sv/contact_sheet.py --images A.jpg B.jpg C.jpg D.jpg --out OUT.jpg
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path
import cv2
import numpy as np


TILE_W, TILE_H = 640, 360


def render_tile(path: Path, label: str) -> np.ndarray:
    img = cv2.imread(str(path))
    if img is None:
        tile = np.zeros((TILE_H, TILE_W, 3), dtype=np.uint8)
        cv2.putText(tile, f"MISSING: {path.name}", (20, 180),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 255), 2)
    else:
        tile = cv2.resize(img, (TILE_W, TILE_H), interpolation=cv2.INTER_AREA)
    cv2.rectangle(tile, (0, 0), (TILE_W, 28), (0, 0, 0), -1)
    cv2.putText(tile, label[:78], (8, 20),
                cv2.FONT_HERSHEY_SIMPLEX, 0.55, (255, 255, 255), 1, cv2.LINE_AA)
    return tile


def frames_from_run(run_dir: Path, repo_root: Path) -> list[tuple[Path, str]]:
    diag_py = repo_root / "dev" / "lib" / "run_diag.py"
    out = subprocess.check_output(
        [sys.executable, str(diag_py), str(run_dir), "--json"],
        text=True,
    )
    data = json.loads(out)
    keyframes = data.get("keyframes") or {}
    selected: list[tuple[Path, str]] = []
    for role in ("event_start", "last_moving", "stall_onset", "failure"):
        info = keyframes.get(role)
        rel = (info or {}).get("path") or (info or {}).get("file")
        if not rel:
            continue
        p = run_dir / rel
        t_s = (info.get("t_ms") or 0) / 1000.0
        selected.append((p, f"{role} | t={t_s:.1f}s | {p.name}"))
    # If fewer than 4 keyframes, sample evenly across the frames/ directory
    if len(selected) < 4:
        fdir = run_dir / "frames"
        if fdir.is_dir():
            all_jpgs = sorted(fdir.glob("*.jpg"))
            existing = {p.resolve() for p, _ in selected}
            if all_jpgs:
                idxs = np.linspace(0, len(all_jpgs) - 1, 4, dtype=int)
                for idx in idxs:
                    p = all_jpgs[int(idx)]
                    if p.resolve() not in existing and len(selected) < 4:
                        selected.append((p, f"sample | {p.name}"))
                        existing.add(p.resolve())
    return selected[:4]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", type=Path)
    ap.add_argument("--images", nargs="+", type=Path)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()

    repo_root = Path(__file__).resolve().parents[2]
    items: list[tuple[Path, str]] = []
    if args.run_dir:
        items = frames_from_run(args.run_dir, repo_root)
    elif args.images:
        items = [(p, p.name) for p in args.images[:4]]
    else:
        print("provide --run-dir or --images", file=sys.stderr)
        return 2

    tiles = [render_tile(p, lbl) for p, lbl in items]
    while len(tiles) < 4:
        blank = np.zeros((TILE_H, TILE_W, 3), dtype=np.uint8)
        tiles.append(blank)

    top = np.hstack([tiles[0], tiles[1]])
    bot = np.hstack([tiles[2], tiles[3]])
    sheet = np.vstack([top, bot])
    args.out.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(args.out), sheet, [int(cv2.IMWRITE_JPEG_QUALITY), 85])
    print(f"wrote {args.out} ({len(items)} frames)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

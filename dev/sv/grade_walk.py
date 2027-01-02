#!/usr/bin/env python3
"""Deterministic post-run grader and visual bundle generator for SV leg walks.

Computes per-leg pure-walk timing, battle durations, steering/camera metrics,
first-wrong-decision diagnostics, and enforces strict CLEAN_PASS / DIRTY_PASS /
FAIL postconditions. Optionally writes:
  - contact_sheet.jpg : 4x4 annotated strip (WALL red, RIV cyan, TREE green, lead yellow)
  - first_wrong.jpg   : 2x2 full-res zoom around the first wrong decision
  - map_overlay.png   : dead-reckoned trajectory over station_2_to_3_ground.json
"""

from __future__ import annotations

import argparse
import gzip
import json
import math
import re
import sys
from pathlib import Path
from typing import Any

GOLDEN_HANDRUN = {
    "name": "Golden Handrun (manual)",
    "total_s": 90.5,
    "legs_s": {1: 44.0, 2: 8.5, 3: 12.2, 4: 25.8},
    "left_straight_pct": 74.1,
    "rstick_yaw_active_pct": 4.6,
    "rstick_yaw_reversals_per_min": 7.3,
}

POSTCONDITIONS = {
    "max_pure_stm": 1.60,
    "legs_s": {
        1: (20.0, 65.0),
        2: (3.0, 25.0),
        3: (5.0, 40.0),
        4: (5.0, 45.0),
    },
    "max_blocked_leg1": 0,
    "max_blocked_other_leg": 1,
    "max_backtracks": 0,
    "max_p90_delta": 16.0,
    "max_ge15_pct": 12.0,
    "max_ryaw_pct": 28.0,
    "max_rrev_per_min": 16.0,
    "max_left_cliff_escapes": 0,
}

LEG_RE = re.compile(
    r"leg (\d+) of (\d+), ([^,]+), .*?leads at (-?\d+)"
    r"(?:; at (\d+) ms the camera at (-?\d+)(.*))?"
)
BLOCKED_RE = re.compile(r"blocked \(.*?turning .*? at (-?\d+) deg")
DODGE_RE = re.compile(r"Pokémon dodging: (?:turning|a Pokémon noticed us, running from it at) (-?\d+) deg")
FAIL_RE = re.compile(r"failed:\s*([^:\s]+)(?::\s*(.*))?")
WALL_RE = re.compile(r"\bwall (-?\d+)")
RIVER_RE = re.compile(r"\briverbed (-?\d+)")
TREE_RE = re.compile(r"\btree (-?\d+) to (-?\d+)")


def wrap_deg(d: float) -> float:
    return ((d + 180.0) % 360.0) - 180.0


def percentile(vals: list[float], p: float) -> float:
    if not vals:
        return 0.0
    s = sorted(vals)
    idx = min(len(s) - 1, max(0, int(math.floor(p * (len(s) - 1)))))
    return s[idx]


def parse_story_log(story_path: Path) -> dict[str, Any]:
    if not story_path.is_file():
        return {"error": f"missing {story_path}"}
    lines = story_path.read_text(errors="replace").splitlines()
    samples: list[dict[str, Any]] = []
    blocked_events: list[dict[str, Any]] = []
    sharp_dodges: list[dict[str, Any]] = []
    battles: list[tuple[float, float]] = []
    backtracks: list[dict[str, Any]] = []
    fail_code: str | None = None
    fail_msg: str | None = None
    dialog_end = False

    walk_started = False
    t0: float | None = None
    last_t: float | None = None
    cur_leg = 1
    in_battle = False
    battle_start_t: float | None = None
    prev_leg: int | None = None

    for line in lines:
        if "walk_to_station_3: start" in line:
            walk_started = True
            continue
        if not walk_started:
            continue

        fm = FAIL_RE.search(line)
        if fm and "walk_to_station_3" in line:
            fail_code = fm.group(1)
            fail_msg = (fm.group(2) or "").strip()

        if "a dialog box: the talk starts" in line:
            dialog_end = True

        if "wild battle interrupted" in line:
            in_battle = True
            battle_start_t = last_t
            continue

        m = LEG_RE.search(line)
        if m:
            leg = int(m.group(1))
            lead = float(m.group(4))
            t_ms = float(m.group(5)) if m.group(5) else None
            cam = float(m.group(6)) if m.group(6) else None
            rest = m.group(7) or ""
            if t_ms is not None and cam is not None:
                if t0 is None:
                    t0 = t_ms
                if in_battle and battle_start_t is not None and t_ms > battle_start_t:
                    battles.append((battle_start_t, t_ms))
                    in_battle = False
                    battle_start_t = None
                last_t = t_ms
                cur_leg = leg
                if prev_leg is not None and leg < prev_leg:
                    backtracks.append(
                        {"t_ms": t_ms, "rel_s": (t_ms - t0) / 1000.0, "from": prev_leg, "to": leg}
                    )
                prev_leg = leg
                wm = WALL_RE.search(rest)
                rm = RIVER_RE.search(rest)
                tm = TREE_RE.search(rest)
                samples.append(
                    {
                        "leg": leg,
                        "t_ms": t_ms,
                        "rel_s": (t_ms - t0) / 1000.0,
                        "lead": lead,
                        "cam": cam,
                        "wall": float(wm.group(1)) if wm else None,
                        "river": float(rm.group(1)) if rm else None,
                        "tree": (float(tm.group(1)), float(tm.group(2))) if tm else None,
                    }
                )
            continue

        bm = BLOCKED_RE.search(line)
        if bm and t0 is not None and last_t is not None:
            deg = float(bm.group(1))
            blocked_events.append(
                {
                    "t_ms": last_t,
                    "rel_s": (last_t - t0) / 1000.0,
                    "leg": cur_leg,
                    "turn_deg": deg,
                }
            )
            continue

        dm = DODGE_RE.search(line)
        if dm and t0 is not None and last_t is not None:
            deg = float(dm.group(1))
            if abs(deg) >= 35.0:
                sharp_dodges.append(
                    {
                        "t_ms": last_t,
                        "rel_s": (last_t - t0) / 1000.0,
                        "leg": cur_leg,
                        "deg": deg,
                    }
                )

    if not samples or t0 is None:
        return {"error": "no leg samples"}

    t_end = samples[-1]["t_ms"]
    total_s = (t_end - t0) / 1000.0
    battle_total_s = sum((b1 - b0) / 1000.0 for b0, b1 in battles)
    pure_walk_s = max(0.0, total_s - battle_total_s)

    # Accumulate per-leg wall-clock & pure-walk time across every visit
    leg_total_ms: dict[int, float] = {}
    leg_battle_ms: dict[int, float] = {}
    first_t: dict[int, float] = {}
    for i, s in enumerate(samples):
        leg = s["leg"]
        if leg not in first_t:
            first_t[leg] = s["t_ms"]
        if i > 0:
            prev = samples[i - 1]
            dt = max(0.0, s["t_ms"] - prev["t_ms"])
            pleg = prev["leg"]
            leg_total_ms[pleg] = leg_total_ms.get(pleg, 0.0) + dt

    for b0, b1 in battles:
        # Attribute battle to the leg active at b0
        bleg = 1
        for s in samples:
            if s["t_ms"] <= b0:
                bleg = s["leg"]
            else:
                break
        leg_battle_ms[bleg] = leg_battle_ms.get(bleg, 0.0) + (b1 - b0)

    legs_s = {k: leg_total_ms[k] / 1000.0 for k in sorted(leg_total_ms)}
    legs_pure_s = {
        k: max(0.0, (leg_total_ms[k] - leg_battle_ms.get(k, 0.0)) / 1000.0)
        for k in sorted(leg_total_ms)
    }

    # Heading delta metrics (within same leg, gap <= 2500 ms)
    deltas: list[float] = []
    signed_deltas: list[float] = []
    for i in range(1, len(samples)):
        p, c = samples[i - 1], samples[i]
        if p["leg"] != c["leg"] or c["t_ms"] - p["t_ms"] > 2500.0:
            continue
        d = wrap_deg(c["lead"] - p["lead"])
        deltas.append(abs(d))
        signed_deltas.append(d)

    sig_turns = [d for d in signed_deltas if abs(d) >= 5.0]
    flips = sum(
        1 for i in range(1, len(sig_turns)) if (sig_turns[i] > 0) != (sig_turns[i - 1] > 0)
    )
    dur_min = max(total_s / 60.0, 1e-6)

    blocked_by_leg: dict[int, int] = {}
    left_cliff_escapes = 0
    for ev in blocked_events:
        blocked_by_leg[ev["leg"]] = blocked_by_leg.get(ev["leg"], 0) + 1
        if ev["leg"] == 1 and ev["turn_deg"] <= -90.0:
            left_cliff_escapes += 1

    return {
        "t0_ms": t0,
        "t_end_ms": t_end,
        "leg2_t_ms": first_t.get(2),
        "total_s": total_s,
        "battle_s": battle_total_s,
        "pure_walk_s": pure_walk_s,
        "stm": total_s / GOLDEN_HANDRUN["total_s"],
        "pure_stm": pure_walk_s / GOLDEN_HANDRUN["total_s"],
        "legs_s": legs_s,
        "legs_pure_s": legs_pure_s,
        "leg1_stm": (
            legs_pure_s[1] / GOLDEN_HANDRUN["legs_s"][1] if 1 in legs_pure_s else None
        ),
        "battles": len(battles),
        "blocked_events": blocked_events,
        "blocked_by_leg": blocked_by_leg,
        "left_cliff_escapes": left_cliff_escapes,
        "backtracks": backtracks,
        "sharp_dodges": sharp_dodges,
        "lead_delta_med": percentile(deltas, 0.50),
        "lead_delta_p90": percentile(deltas, 0.90),
        "lead_ge15_pct": (100.0 * sum(1 for d in deltas if d >= 15.0) / len(deltas))
        if deltas
        else 0.0,
        "flips_ge5_per_min": flips / dur_min,
        "fail_code": fail_code,
        "fail_msg": fail_msg,
        "dialog_end": dialog_end,
        "samples": samples,
    }


def open_wire(run_dir: Path):
    p = run_dir / "wire.jsonl"
    if p.exists():
        return p.open("r", errors="replace")
    gz = run_dir / "wire.jsonl.gz"
    if gz.exists():
        return gzip.open(gz, "rt", errors="replace")
    return None


def parse_wire_sticks(run_dir: Path, t0_ms: float, t_end_ms: float) -> dict[str, float]:
    fh = open_wire(run_dir)
    if fh is None:
        return {}
    batches: list[tuple[float, list[dict[str, Any]]]] = []
    with fh:
        for line in fh:
            if '"commands"' not in line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            if obj.get("dir") != "in":
                continue
            t_ms = obj.get("t_ms")
            if t_ms is None or t_ms < t0_ms - 5000 or t_ms > t_end_ms + 5000:
                continue
            msg = obj.get("msg", {})
            method = msg.get("method")
            params = msg.get("params", {})
            cmds = None
            if method == "submit":
                cmds = params.get("commands")
            elif method == "cancel" and isinstance(params.get("then"), dict):
                cmds = params["then"].get("commands")
            if cmds:
                batches.append((float(t_ms), cmds))
    batches.sort(key=lambda x: x[0])

    walk_ms = 0.0
    left_straight_ms = 0.0
    rstick_yaw_ms = 0.0
    yaw_reversals = 0
    last_yaw_sign = 0
    for i, (bt, cmds) in enumerate(batches):
        next_bt = batches[i + 1][0] if i + 1 < len(batches) else t_end_ms
        cur = bt
        for cmd in cmds:
            if cur >= next_bt:
                break
            hold = float(cmd.get("hold_ms", 0))
            cd = float(cmd.get("cooldown_ms", 0))
            end = min(cur + hold, next_bt)
            ls = cmd.get("left_stick") or [0.0, 0.0]
            rs = cmd.get("right_stick") or [0.0, 0.0]
            cs = max(cur, t0_ms)
            ce = min(end, t_end_ms)
            if ce > cs:
                dt = ce - cs
                lx, ly = float(ls[0]), float(ls[1])
                rx = float(rs[0])
                if math.hypot(lx, ly) > 0.2:
                    walk_ms += dt
                    if math.degrees(math.atan2(abs(lx), ly)) <= 15.0:
                        left_straight_ms += dt
                if abs(rx) >= 0.1:
                    rstick_yaw_ms += dt
                    sign = 1 if rx > 0 else -1
                    if last_yaw_sign != 0 and sign != last_yaw_sign:
                        yaw_reversals += 1
                    last_yaw_sign = sign
            cur = min(cur + hold + cd, next_bt)

    total_s = max((t_end_ms - t0_ms) / 1000.0, 1e-6)
    return {
        "left_straight_pct": (100.0 * left_straight_ms / walk_ms) if walk_ms > 0 else 0.0,
        "rstick_yaw_active_pct": 100.0 * (rstick_yaw_ms / 1000.0) / total_s,
        "rstick_yaw_reversals_per_min": yaw_reversals / (total_s / 60.0),
    }


def first_wrong_decision(metrics: dict[str, Any]) -> dict[str, Any] | None:
    """Locate the earliest anomalous event in the run (blocked, backtrack,
    early leg-3 exit, left-cliff escape, or final failure)."""
    candidates: list[tuple[float, str, int, str]] = []
    for ev in metrics.get("blocked_events", []):
        candidates.append(
            (
                ev["t_ms"],
                "blocked",
                ev["leg"],
                f"blocked on L{ev['leg']} at {ev['rel_s']:.1f}s (turn {ev['turn_deg']:+.0f} deg)",
            )
        )
    for bt in metrics.get("backtracks", []):
        candidates.append(
            (
                bt["t_ms"],
                "backtrack",
                bt["from"],
                f"leg backtrack L{bt['from']}->L{bt['to']} at {bt['rel_s']:.1f}s",
            )
        )
    # Check abnormally short Leg 3 (< 5 s) transitioning to Leg 4
    samples = metrics.get("samples", [])
    l3_start = next((s for s in samples if s["leg"] == 3), None)
    l4_start = next((s for s in samples if s["leg"] == 4), None)
    if l3_start and l4_start:
        dt3 = (l4_start["t_ms"] - l3_start["t_ms"]) / 1000.0
        if dt3 < POSTCONDITIONS["legs_s"][3][0]:
            candidates.append(
                (
                    l4_start["t_ms"],
                    "early_leg3",
                    3,
                    f"Leg 3 ended prematurely in {dt3:.1f}s at {l4_start['rel_s']:.1f}s",
                )
            )
    if not candidates and metrics.get("fail_code"):
        last = samples[-1]
        candidates.append(
            (
                last["t_ms"],
                metrics["fail_code"],
                last["leg"],
                f"failed ({metrics['fail_code']}) on L{last['leg']} at {last['rel_s']:.1f}s",
            )
        )
    if not candidates:
        return None
    candidates.sort(key=lambda x: x[0])
    t_ms, kind, leg, desc = candidates[0]
    return {"t_ms": t_ms, "rel_s": (t_ms - metrics["t0_ms"]) / 1000.0, "kind": kind, "leg": leg, "summary": desc}


def evaluate_postconditions(result: str, metrics: dict[str, Any]) -> tuple[str, list[str]]:
    violations: list[str] = []
    passed = result == "pass" or (result == "?" and metrics.get("dialog_end", False))

    if not passed:
        code = metrics.get("fail_code") or result
        violations.append(f"run did not pass ({code})")

    if metrics["pure_stm"] > POSTCONDITIONS["max_pure_stm"]:
        violations.append(
            f"pure STM {metrics['pure_stm']:.2f}x > {POSTCONDITIONS['max_pure_stm']:.2f}x"
        )

    for leg, (lo, hi) in POSTCONDITIONS["legs_s"].items():
        if leg in metrics["legs_pure_s"]:
            dur = metrics["legs_pure_s"][leg]
            # Only enforce min bound if the walk actually moved past this leg
            moved_past = any(s["leg"] > leg for s in metrics["samples"]) or (
                leg == 4 and passed
            )
            if moved_past and dur < lo:
                violations.append(f"L{leg} too short ({dur:.1f}s < {lo:.0f}s — false transition)")
            if dur > hi:
                violations.append(f"L{leg} too slow ({dur:.1f}s > {hi:.0f}s)")
        elif passed:
            violations.append(f"L{leg} missing")

    b_l1 = metrics["blocked_by_leg"].get(1, 0)
    if b_l1 > POSTCONDITIONS["max_blocked_leg1"]:
        violations.append(f"L1 blocked {b_l1}x (limit {POSTCONDITIONS['max_blocked_leg1']})")
    for leg in (2, 3, 4):
        bl = metrics["blocked_by_leg"].get(leg, 0)
        if bl > POSTCONDITIONS["max_blocked_other_leg"]:
            violations.append(
                f"L{leg} blocked {bl}x (limit {POSTCONDITIONS['max_blocked_other_leg']})"
            )

    if len(metrics["backtracks"]) > POSTCONDITIONS["max_backtracks"]:
        violations.append(f"{len(metrics['backtracks'])} leg backtrack(s)")

    if metrics["left_cliff_escapes"] > POSTCONDITIONS["max_left_cliff_escapes"]:
        violations.append(
            f"{metrics['left_cliff_escapes']} blind left turn(s) toward cliff on L1"
        )

    if metrics["lead_delta_p90"] > POSTCONDITIONS["max_p90_delta"]:
        violations.append(
            f"p90Delta {metrics['lead_delta_p90']:.1f} deg > {POSTCONDITIONS['max_p90_delta']:.1f}"
        )
    if metrics["lead_ge15_pct"] > POSTCONDITIONS["max_ge15_pct"]:
        violations.append(
            f">=15 deg turns {metrics['lead_ge15_pct']:.1f}% > {POSTCONDITIONS['max_ge15_pct']:.1f}%"
        )
    if "rstick_yaw_active_pct" in metrics and metrics["rstick_yaw_active_pct"] > POSTCONDITIONS["max_ryaw_pct"]:
        violations.append(
            f"RYaw {metrics['rstick_yaw_active_pct']:.1f}% > {POSTCONDITIONS['max_ryaw_pct']:.1f}%"
        )
    if (
        "rstick_yaw_reversals_per_min" in metrics
        and metrics["rstick_yaw_reversals_per_min"] > POSTCONDITIONS["max_rrev_per_min"]
    ):
        violations.append(
            f"RRev/m {metrics['rstick_yaw_reversals_per_min']:.1f} > {POSTCONDITIONS['max_rrev_per_min']:.1f}"
        )

    if not passed:
        return "FAIL", violations
    if violations:
        return "DIRTY_PASS", violations
    return "CLEAN_PASS", []


def annotate_frame(im, sample: dict[str, Any], rel_s: float, w: int, h: int):
    import cv2

    im = cv2.resize(im, (w, h))
    half_fov = 37.5

    def deg_to_x(deg: float) -> int:
        clamped = max(-60.0, min(60.0, deg))
        frac = 0.5 + 0.5 * (math.tan(math.radians(clamped)) / math.tan(math.radians(half_fov)))
        return int(round(max(0, min(w - 1, frac * w))))

    cam = sample["cam"]
    for y in range(26, h, 12):
        cv2.line(im, (w // 2, y), (w // 2, min(h, y + 6)), (210, 210, 210), 1)

    if sample["wall"] is not None:
        wx = deg_to_x(wrap_deg(sample["wall"] - cam))
        cv2.line(im, (wx, 26), (wx, h), (40, 40, 255), 3)
    if sample["river"] is not None:
        rx = deg_to_x(wrap_deg(sample["river"] - cam))
        cv2.line(im, (rx, 26), (rx, h), (255, 220, 40), 2)
    if sample["tree"] is not None:
        t_mid = 0.5 * (sample["tree"][0] + sample["tree"][1])
        tx = deg_to_x(wrap_deg(t_mid - cam))
        cv2.line(im, (tx, 26), (tx, h), (60, 230, 80), 2)

    lx = deg_to_x(wrap_deg(sample["lead"] - cam))
    cv2.line(im, (lx, 26), (lx, h), (0, 255, 255), 2)

    cv2.rectangle(im, (0, 0), (w, 24), (0, 0, 0), -1)
    w_s = f"w={sample['wall']:.0f}" if sample["wall"] is not None else "w=-"
    r_s = f"r={sample['river']:.0f}" if sample["river"] is not None else "r=-"
    cv2.putText(
        im,
        f"t={rel_s:5.1f}s L{sample['leg']} c={cam:.0f} l={sample['lead']:.0f} {w_s} {r_s}",
        (6, 17),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.42,
        (255, 255, 255),
        1,
        cv2.LINE_AA,
    )
    return im


def write_visual_bundle(run_dir: Path, metrics: dict[str, Any], out_dir: Path, ground_json: Path | None) -> list[str]:
    import cv2
    import numpy as np

    out_dir.mkdir(parents=True, exist_ok=True)
    written: list[str] = []
    idx_path = run_dir / "frames" / "index.jsonl"
    samples = metrics["samples"]
    t0 = metrics["t0_ms"]

    if idx_path.is_file() and samples:
        rows = [json.loads(line) for line in idx_path.read_text().splitlines() if line.strip()]
        t_key = "t_ms" if "t_ms" in rows[0] else ("at_ms" if "at_ms" in rows[0] else "ts_ms")
        f_key = "file" if "file" in rows[0] else ("path" if "path" in rows[0] else "name")
        walk_rows = [r for r in rows if r[t_key] >= t0 - 1000]
        if len(walk_rows) < 16:
            walk_rows = rows

        # 1. 4x4 annotated contact sheet
        picks = [walk_rows[int(i * (len(walk_rows) - 1) / 15)] for i in range(16)]
        tiles = []
        for r in picks:
            im = cv2.imread(str(run_dir / "frames" / r[f_key]))
            if im is None:
                continue
            rd = min(samples, key=lambda s: abs(s["t_ms"] - r[t_key]))
            tiles.append(annotate_frame(im, rd, (r[t_key] - t0) / 1000.0, 480, 270))
        if len(tiles) == 16:
            sheet = np.vstack([np.hstack(tiles[i : i + 4]) for i in range(0, 16, 4)])
            p_sheet = out_dir / "contact_sheet.jpg"
            cv2.imwrite(str(p_sheet), sheet, [cv2.IMWRITE_JPEG_QUALITY, 88])
            written.append(str(p_sheet))

        # 2. 2x2 zoom around first wrong decision
        fwd = metrics.get("first_wrong")
        if fwd is not None:
            center_t = fwd["t_ms"]
            offsets = [-4000.0, -1500.0, 0.0, 2500.0]
            ztiles = []
            for dt in offsets:
                r = min(rows, key=lambda x: abs(x[t_key] - (center_t + dt)))
                im = cv2.imread(str(run_dir / "frames" / r[f_key]))
                if im is None:
                    continue
                rd = min(samples, key=lambda s: abs(s["t_ms"] - r[t_key]))
                ztiles.append(annotate_frame(im, rd, (r[t_key] - t0) / 1000.0, 640, 360))
            if len(ztiles) == 4:
                zsheet = np.vstack([np.hstack(ztiles[:2]), np.hstack(ztiles[2:])])
                p_zoom = out_dir / "first_wrong.jpg"
                cv2.imwrite(str(p_zoom), zsheet, [cv2.IMWRITE_JPEG_QUALITY, 90])
                written.append(str(p_zoom))

    # 3. Top-down map overlay
    if ground_json and ground_json.is_file() and samples:
        d = json.loads(ground_json.read_text())
        g = d["ground"]
        cell, right_of, ahead_of = g["cell"], g["right_of"], g["ahead_of"]
        grid = ["".join(ch * int(cnt) for cnt, ch in re.findall(r"(\d+)([.#DW])", row)) for row in g["rows"]]
        H, W = len(grid), len(grid[0])
        palette = {".": (55, 105, 55), "#": (95, 95, 105), "D": (55, 30, 85), "W": (150, 90, 40)}
        img = np.zeros((H, W, 3), dtype=np.uint8)
        for y, line in enumerate(grid):
            for x, ch in enumerate(line):
                img[y, x] = palette.get(ch, (40, 40, 40))
        scale = 2
        canvas = cv2.flip(cv2.resize(img, (W * scale, H * scale), interpolation=cv2.INTER_NEAREST), 0)
        CH = canvas.shape[0]

        def w2c(r: float, a: float) -> tuple[int, int]:
            px = int(round((r - right_of) / cell))
            py = int(round((a - ahead_of) / cell))
            return px * scale, CH - 1 - py * scale

        w0 = d["walks"][0]
        ref_pts = [w2c(r, a) for r, a in zip(w0["right"], w0["ahead"])]
        for i in range(1, len(ref_pts)):
            cv2.line(canvas, ref_pts[i - 1], ref_pts[i], (185, 185, 185), 1, cv2.LINE_AA)

        r, a = w0["right"][0], w0["ahead"][0]
        pts = [w2c(r, a)]
        speed = 0.62
        for i in range(1, len(samples)):
            dt = min(1.5, (samples[i]["t_ms"] - samples[i - 1]["t_ms"]) / 1000.0)
            rad = math.radians(samples[i]["cam"])
            r += math.sin(rad) * speed * dt
            a += math.cos(rad) * speed * dt
            pts.append(w2c(r, a))
        color = (80, 255, 80) if metrics["verdict"] == "CLEAN_PASS" else ((0, 165, 255) if metrics["verdict"] == "DIRTY_PASS" else (60, 80, 255))
        for i in range(1, len(pts)):
            cv2.line(canvas, pts[i - 1], pts[i], color, 2, cv2.LINE_AA)
        cv2.circle(canvas, w2c(w0["right"][0], w0["ahead"][0]), 7, (255, 255, 255), -1)
        cv2.circle(canvas, w2c(d["huts"][0], d["huts"][1]), 8, (0, 255, 255), -1)
        cv2.rectangle(canvas, (12, 12), (430, 62), (20, 20, 20), -1)
        cv2.putText(
            canvas,
            f"{run_dir.name[-18:]}: {metrics['verdict']} ({metrics['pure_walk_s']:.1f}s pure)",
            (20, 42),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.55,
            color,
            1,
            cv2.LINE_AA,
        )
        p_map = out_dir / "map_overlay.png"
        cv2.imwrite(str(p_map), canvas)
        written.append(str(p_map))

    return written


def grade_run(run_dir: Path, out_dir: Path | None = None, ground_json: Path | None = None) -> dict[str, Any]:
    run_json = run_dir / "run.json"
    meta = json.loads(run_json.read_text()) if run_json.exists() else {}
    raw_result = meta.get("result", "?")
    story = parse_story_log(run_dir / "story.log")
    if "error" in story:
        return {"run": run_dir.name, "verdict": "FAIL", "violations": [story["error"]], "error": story["error"]}

    sticks = parse_wire_sticks(run_dir, story["t0_ms"], story["t_end_ms"])
    metrics = {"run": run_dir.name, "raw_result": raw_result, **story, **sticks}
    metrics["first_wrong"] = first_wrong_decision(metrics)
    verdict, violations = evaluate_postconditions(raw_result, metrics)
    metrics["verdict"] = verdict
    metrics["violations"] = violations

    if out_dir is not None:
        metrics["artifacts"] = write_visual_bundle(run_dir, metrics, out_dir, ground_json)
    return metrics


def default_ground_json() -> Path | None:
    repo = Path(__file__).resolve().parents[2]
    p = repo / "src/games/pokemon/sv/actions/walk/live/test/station_2_to_3_ground.json"
    return p if p.is_file() else None


def print_table(results: list[dict[str, Any]]) -> None:
    hdr = (
        f"{'Run':<16} {'Verdict':<11} {'Pure':>6} {'STM':>5} "
        f"{'L1':>5} {'L2':>5} {'L3':>5} {'L4':>5} "
        f"{'Blk':>3} {'Btk':>3} {'Bat':>3} {'p90':>5} {'RYaw':>5}"
    )
    print(hdr)
    print("-" * len(hdr))
    g = GOLDEN_HANDRUN
    print(
        f"{'Handrun':<16} {'REF':<11} {g['total_s']:>5.1f}s {'1.00x':>5} "
        f"{g['legs_s'][1]:>4.1f}s {g['legs_s'][2]:>4.1f}s {g['legs_s'][3]:>4.1f}s {g['legs_s'][4]:>4.1f}s "
        f"{0:>3} {0:>3} {0:>3} {'-':>5} {g['rstick_yaw_active_pct']:>4.1f}%"
    )
    for m in results:
        tag = m["run"].replace("2027-01-01-99.90-station-2-to-3-by-legs-", "")[:16]
        if "error" in m:
            print(f"{tag:<16} {'FAIL':<11} ERROR: {m['error']}")
            continue
        lp = m["legs_pure_s"]
        f_leg = lambda k: f"{lp[k]:4.1f}s" if k in lp else "    -"
        blk = len(m["blocked_events"])
        btk = len(m["backtracks"])
        ryaw = f"{m['rstick_yaw_active_pct']:4.1f}%" if "rstick_yaw_active_pct" in m else "    -"
        print(
            f"{tag:<16} {m['verdict']:<11} {m['pure_walk_s']:>5.1f}s {m['pure_stm']:>4.2f}x "
            f"{f_leg(1):>5} {f_leg(2):>5} {f_leg(3):>5} {f_leg(4):>5} "
            f"{blk:>3} {btk:>3} {m['battles']:>3} {m['lead_delta_p90']:>4.1f}d {ryaw:>5}"
        )
        if m["violations"]:
            print(f"   violations: {'; '.join(m['violations'])}")
        if m.get("first_wrong"):
            print(f"   first_wrong: {m['first_wrong']['summary']}")


def main() -> int:
    ap = argparse.ArgumentParser(description="Grade SV Area Zero leg-walk runs.")
    ap.add_argument("runs", nargs="+", type=Path, help="One or more run directories")
    ap.add_argument("--out-dir", type=Path, default=None, help="Directory for visual bundle (single run)")
    ap.add_argument("--ground", type=Path, default=default_ground_json(), help="Path to station_2_to_3_ground.json")
    ap.add_argument("--json", action="store_true", help="Print JSON output")
    args = ap.parse_args()

    results = []
    for r in args.runs:
        out = args.out_dir if (args.out_dir and len(args.runs) == 1) else (
            args.out_dir / r.name if args.out_dir else None
        )
        results.append(grade_run(r, out_dir=out, ground_json=args.ground))

    if args.json:
        slim = [{k: v for k, v in m.items() if k != "samples"} for m in results]
        print(json.dumps(slim, indent=2))
    else:
        print_table(results)

    return 0 if all(m.get("verdict") == "CLEAN_PASS" for m in results) else 1


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Offline 40-walk recorded-ground simulator gate for SV leg-walk changes.

Runs walks_on_ground.exe (20 x 0-wild + 20 x 3-wild) on a candidate worktree
and optionally compares seed-by-seed against a baseline worktree (origin/main).
Exits non-zero if any previously passing seed regresses, any new fall appears,
or minimum pass/fall thresholds are not met.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

LINE_RE = re.compile(
    r"^(\d+):\s+(at the huts|fell|off the known ground|[^\n]+?)\s+at\s+"
    r"(-?[\d.]+),\s*(-?[\d.]+)\s+after\s+(\d+)\s*s;\s*"
    r"(\d+)\s+battles,\s*(\d+)\s+dodges,\s*(\d+)\s+sharp"
)

WALK_EXE = "games/pokemon/sv/actions/walk/live/test/walks_on_ground.exe"
GROUND_REL = "games/pokemon/sv/actions/walk/live/test/station_2_to_3_ground.json"
LEGS_REL = "games/pokemon/sv/actions/walk/live/test/station_2_to_3_legs.json"


def parse_sim_output(text: str) -> dict[int, dict[str, Any]]:
    rows: dict[int, dict[str, Any]] = {}
    for line in text.splitlines():
        m = LINE_RE.match(line.strip())
        if not m:
            continue
        seed = int(m.group(1))
        rows[seed] = {
            "seed": seed,
            "ended": m.group(2),
            "x": float(m.group(3)),
            "y": float(m.group(4)),
            "after_s": int(m.group(5)),
            "battles": int(m.group(6)),
            "dodges": int(m.group(7)),
            "sharp": int(m.group(8)),
        }
    return rows


def summarize(rows: dict[int, dict[str, Any]]) -> dict[str, Any]:
    total = len(rows)
    huts = sum(1 for r in rows.values() if r["ended"] == "at the huts")
    falls = sum(1 for r in rows.values() if r["ended"] == "fell")
    off = sum(1 for r in rows.values() if r["ended"] == "off the known ground")
    other = total - huts - falls - off
    mean_s = (
        sum(r["after_s"] for r in rows.values() if r["ended"] == "at the huts") / huts
        if huts
        else 0.0
    )
    return {
        "total": total,
        "huts": huts,
        "falls": falls,
        "off_ground": off,
        "other": other,
        "pass_pct": (100.0 * huts / total) if total else 0.0,
        "mean_pass_s": mean_s,
    }


def diff_runs(
    base: dict[int, dict[str, Any]], cand: dict[int, dict[str, Any]]
) -> dict[str, list[int]]:
    improved: list[int] = []
    regressed: list[int] = []
    new_falls: list[int] = []
    fixed_falls: list[int] = []
    for seed in sorted(set(base) | set(cand)):
        b = base.get(seed, {}).get("ended")
        c = cand.get(seed, {}).get("ended")
        if b != "at the huts" and c == "at the huts":
            improved.append(seed)
        if b == "at the huts" and c != "at the huts":
            regressed.append(seed)
        if b != "fell" and c == "fell":
            new_falls.append(seed)
        if b == "fell" and c != "fell":
            fixed_falls.append(seed)
    return {
        "improved": improved,
        "regressed": regressed,
        "new_falls": new_falls,
        "fixed_falls": fixed_falls,
    }


def run_suite(worktree: Path, walks: int, wild: int, seed: int) -> dict[int, dict[str, Any]]:
    cmd = [
        "opam",
        "exec",
        "--",
        "dune",
        "exec",
        "--",
        WALK_EXE,
        GROUND_REL,
        LEGS_REL,
        str(walks),
        str(wild),
        "2",
        "1.6",
        "90",
        str(seed),
    ]
    proc = subprocess.run(
        cmd, cwd=worktree / "src", capture_output=True, text=True, check=True
    )
    return parse_sim_output(proc.stdout)


def main() -> int:
    ap = argparse.ArgumentParser(description="SV recorded-ground simulator TDD gate.")
    ap.add_argument("--candidate", type=Path, required=True, help="Candidate worktree root")
    ap.add_argument("--baseline", type=Path, default=None, help="Baseline worktree root (e.g. origin/main)")
    ap.add_argument("--walks", type=int, default=20, help="Walks per wild-count suite")
    ap.add_argument("--wilds", type=str, default="0,3", help="Comma-separated wild Pokémon counts")
    ap.add_argument("--seed", type=int, default=1, help="Starting RNG seed")
    ap.add_argument("--min-pass-pct", type=float, default=0.0, help="Optional hard minimum combined pass pct")
    ap.add_argument("--max-falls", type=int, default=None, help="Optional hard maximum total falls")
    ap.add_argument("--json", action="store_true", help="Print JSON summary")
    args = ap.parse_args()

    wild_counts = [int(x) for x in args.wilds.split(",") if x.strip()]
    report: dict[str, Any] = {"suites": {}}
    gate_failed = False
    tot_huts = 0
    tot_walks = 0
    tot_falls = 0

    for w in wild_counts:
        cand_rows = run_suite(args.candidate, args.walks, w, args.seed)
        cand_sum = summarize(cand_rows)
        tot_huts += cand_sum["huts"]
        tot_walks += cand_sum["total"]
        tot_falls += cand_sum["falls"]

        entry: dict[str, Any] = {"candidate": cand_sum, "candidate_rows": cand_rows}
        if args.baseline is not None:
            base_rows = run_suite(args.baseline, args.walks, w, args.seed)
            base_sum = summarize(base_rows)
            d = diff_runs(base_rows, cand_rows)
            entry["baseline"] = base_sum
            entry["diff"] = d
            if d["regressed"] or d["new_falls"]:
                gate_failed = True
        report["suites"][str(w)] = entry

    combined_pct = (100.0 * tot_huts / tot_walks) if tot_walks else 0.0
    if combined_pct < args.min_pass_pct:
        gate_failed = True
    if args.max_falls is not None and tot_falls > args.max_falls:
        gate_failed = True

    report["combined"] = {
        "huts": tot_huts,
        "total": tot_walks,
        "pass_pct": combined_pct,
        "falls": tot_falls,
        "gate_pass": not gate_failed,
    }

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print("| Suite | Baseline | Candidate | Improved | Regressed | New Falls |")
        print("|---|---|---|---|---|---|")
        for w in wild_counts:
            e = report["suites"][str(w)]
            c = e["candidate"]
            c_str = f"{c['huts']}/{c['total']} huts, {c['falls']} fell, {c['off_ground']} off ({c['mean_pass_s']:.0f}s)"
            if "baseline" in e:
                b = e["baseline"]
                d = e["diff"]
                b_str = f"{b['huts']}/{b['total']} huts, {b['falls']} fell, {b['off_ground']} off"
                print(f"| {args.walks} walks, {w} wild | {b_str} | {c_str} | {d['improved']} | {d['regressed']} | {d['new_falls']} |")
            else:
                print(f"| {args.walks} walks, {w} wild | - | {c_str} | - | - | - |")
        print(
            f"\nCombined: {tot_huts}/{tot_walks} ({combined_pct:.1f}%), {tot_falls} falls -> "
            f"{'PASS' if not gate_failed else 'FAIL'}"
        )

    return 0 if not gate_failed else 1


if __name__ == "__main__":
    sys.exit(main())

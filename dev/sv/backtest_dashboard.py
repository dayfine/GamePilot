#!/usr/bin/env python3
"""Generate a self-contained HTML dashboard for SV backtest & simulation results.

Reads:
  - docs/research/sv-walk-tests/README.md (CI/local scenarios and failed walks)
  - $GAMEPILOT_VIDEO_REPLAY/kept-runs/*by-legs*/story.log (console walk swing)
  - $GAMEPILOT_VIDEO_REPLAY/backtest/decisions/* + picsim-full-all8/ (backtest tags)
  - $GAMEPILOT_VIDEO_REPLAY/sim-runs/*.txt (walks_on_ground closed-loop sim logs)
  - src/games/pokemon/sv/actions/walk/live/test/station_2_to_3_ground.json (2D map)

Usage:
  python3 dev/sv/backtest_dashboard.py [--out PATH] [--serve PORT]
"""

from __future__ import annotations

import argparse
import glob
import http.server
import json
import math
import os
import re
import statistics as st
from pathlib import Path

GOLDEN_LINE = [
    (0.0, 0.0),
    (6.94, 2.35),
    (10.19, 2.35),
    (15.69, 0.85),
    (22.44, 1.1),
    (24.69, 2.85),
    (28.44, 4.6),
    (34.69, 9.1),
    (37.94, 12.35),
    (38.69, 14.85),
    (41.19, 17.6),
    (42.44, 20.1),
    (43.44, 25.35),
    (29.2, 50.1),
]


def wrap_deg(angle: float) -> float:
    return (angle + 180.0) % 360.0 - 180.0


def along_golden(x: float, y: float) -> float:
    best = (1e9, 0.0)
    cum = 0.0
    for (ax, ay), (bx, by) in zip(GOLDEN_LINE, GOLDEN_LINE[1:]):
        seg = math.hypot(bx - ax, by - ay)
        frac = max(0.0, min(1.0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / (seg * seg)))
        dist = math.hypot(x - ax - frac * (bx - ax), y - ay - frac * (by - ay))
        if dist < best[0]:
            best = (dist, cum + frac * seg)
        cum += seg
    return best[1]


def parse_markdown_tables(md_path: Path) -> dict[str, list[dict[str, str]]]:
    sections: dict[str, list[dict[str, str]]] = {}
    if not md_path.exists():
        return sections
    current = ""
    headers: list[str] = []
    for raw in md_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line.startswith("## "):
            current = line[3:].strip()
            headers = []
            sections.setdefault(current, [])
        elif line.startswith("|") and line.endswith("|") and current:
            cells = [c.strip() for c in line.strip("|").split("|")]
            if all(set(c) <= {"-", ":"} for c in cells):
                continue
            if not headers:
                headers = cells
            else:
                sections[current].append(dict(zip(headers, cells)))
    return sections


def load_console_walks(video_replay: Path) -> list[dict]:
    kept = video_replay / "kept-runs"
    if not kept.is_dir():
        return []
    pattern = str(kept / "*-99.90-station-2-to-3-by-legs-testing-*")
    rows = []
    for folder_str in sorted(glob.glob(pattern)):
        folder = Path(folder_str)
        log = folder / "story.log"
        if not log.exists():
            continue
        text = log.read_text(encoding="utf-8", errors="replace")
        leads = []
        for m in re.finditer(
            r"leg (\d) of.*leads at (-?\d+); at (\d+) ms the camera at (-?\d+)(.*)", text
        ):
            leads.append((int(m[1]), int(m[2]), int(m[3]), int(m[4]), m[5]))
        deltas = [
            (abs(wrap_deg(b[1] - a[1])), (b[2] - a[2]) / 1000.0)
            for a, b in zip(leads, leads[1:])
            if a[0] == b[0] and 0 < b[2] - a[2] < 3000
        ]
        if not deltas:
            continue
        jumps = [d[0] for d in deltas]
        gaps = [d[1] for d in deltas]
        big25 = sum(1 for x in jumps if x >= 25)
        late = [
            int(m[1]) - int(m[2])
            for m in re.finditer(r"next way at (\d+) ms: -?\d+ late, by the picture of (\d+)", text)
        ]
        m_num = re.search(r"testing-([0-9a-zA-Z]+)$", folder.name)
        walk_id = m_num.group(1) if m_num else folder.name
        m_fail = re.search(r"walk_to_station_3: (failed:.*|done)", text)
        outcome = m_fail.group(1)[:80] if m_fail else "unknown"
        rows.append(
            {
                "id": walk_id,
                "folder": folder.name,
                "looks": len(deltas),
                "median_deg": round(st.median(jumps), 1),
                "p90_deg": round(sorted(jumps)[int(0.9 * len(jumps))], 1),
                "pct_ge_25": round(100.0 * big25 / len(deltas), 1),
                "gap_s": round(st.median(gaps), 2),
                "lag_s": round(st.median(late) / 1000.0, 2) if late else None,
                "outcome": outcome,
            }
        )
    # Sort naturally by numeric prefix of id
    def sort_key(r: dict):
        m = re.match(r"(\d+)(.*)", r["id"])
        return (int(m.group(1)), m.group(2)) if m else (9999, r["id"])

    rows.sort(key=sort_key)
    return rows


def find_picsim_dir(video_replay: Path) -> Path | None:
    durable = video_replay / "picsim-full-all8"
    if durable.is_dir():
        return durable
    return None


def load_passing_meta(picsim_dir: Path | None) -> dict[str, list[tuple[str, float, float]]]:
    if picsim_dir is None:
        return {}
    walks: dict[str, list[tuple[str, float, float]]] = {}
    for entry in sorted(picsim_dir.iterdir()):
        if not entry.is_dir() or "by-legs" in entry.name:
            continue
        meta_path = entry / "meta.tsv"
        if not meta_path.exists():
            continue
        pts = []
        for line in meta_path.read_text(encoding="utf-8").splitlines():
            parts = line.split("\t")
            if len(parts) >= 5:
                pts.append((parts[0], float(parts[3]), float(parts[4])))
        if pts and min(math.hypot(x - 29.2, y - 50.1) for _, x, y in pts) < 5.0:
            walks[entry.name] = pts
    return walks


def load_backtest_tags(video_replay: Path, picsim_dir: Path | None) -> list[dict]:
    dec_dir = video_replay / "backtest" / "decisions"
    if not dec_dir.is_dir():
        return []
    passing = load_passing_meta(picsim_dir)
    # Group decision folders by tag
    tag_walks: dict[str, list[tuple[str, Path]]] = {}
    for entry in sorted(dec_dir.iterdir()):
        if not entry.is_dir():
            continue
        m = re.match(r"^(.+?)-(2026-\d{2}-\d{2}-.+)$", entry.name)
        if not m:
            continue
        tag, walk_name = m.group(1), m.group(2)
        rows_tsv = entry / "rows.tsv"
        if rows_tsv.exists() and walk_name in passing:
            tag_walks.setdefault(tag, []).append((walk_name, rows_tsv))

    results = []
    for tag, items in sorted(tag_walks.items()):
        bins: dict[int, list[tuple[float, float]]] = {}
        jumps: list[float] = []
        total_graded = 0
        within_20 = 0
        left_20 = 0
        right_20 = 0
        mtime = 0.0

        for walk_name, rows_tsv in items:
            mtime = max(mtime, rows_tsv.stat().st_mtime)
            meta = passing[walk_name]
            at_idx = {m[0]: i for i, m in enumerate(meta)}
            prev = None
            for line in rows_tsv.read_text(encoding="utf-8", errors="replace").splitlines():
                parts = line.split("\t")
                if len(parts) < 4 or parts[3] == "-":
                    continue
                t_ms = float(parts[1])
                leg_name = parts[2]
                hdg = float(parts[3])
                if prev is not None and prev[1] == leg_name and 0.0 < t_ms - prev[0] < 1500.0:
                    jumps.append(abs(wrap_deg(hdg - prev[2])))
                prev = (t_ms, leg_name, hdg)

                i = at_idx.get(parts[0])
                if i is None:
                    continue
                x, y = meta[i][1], meta[i][2]
                if leg_name.startswith("along") and y > 13.0:
                    continue
                j = i
                while j < len(meta) and math.hypot(meta[j][1] - x, meta[j][2] - y) < 1.5:
                    j += 1
                if j == len(meta):
                    continue
                went = math.degrees(math.atan2(meta[j][1] - x, meta[j][2] - y))
                err = wrap_deg(hdg - went)
                al = int(along_golden(x, y) // 4 * 4)
                bins.setdefault(al, []).append((err, went))
                total_graded += 1
                if abs(err) <= 20.0:
                    within_20 += 1
                elif err < -20.0:
                    left_20 += 1
                else:
                    right_20 += 1

        if total_graded == 0:
            continue
        jumps_sorted = sorted(jumps)
        stretch = []
        for al in sorted(bins):
            vals = bins[al]
            errs = [v[0] for v in vals]
            n = len(errs)
            stretch.append(
                {
                    "along": al,
                    "went": round(st.median(v[1] for v in vals), 0),
                    "med_err": round(st.median(errs), 1),
                    "within_20": round(100.0 * sum(abs(e) <= 20.0 for e in errs) / n, 1),
                    "left_20": round(100.0 * sum(e < -20.0 for e in errs) / n, 1),
                    "right_20": round(100.0 * sum(e > 20.0 for e in errs) / n, 1),
                    "n": n,
                }
            )
        results.append(
            {
                "tag": tag,
                "walks": len(items),
                "frames": total_graded,
                "within_20": round(100.0 * within_20 / total_graded, 1),
                "left_20": round(100.0 * left_20 / total_graded, 1),
                "right_20": round(100.0 * right_20 / total_graded, 1),
                "swing_med": round(st.median(jumps), 1) if jumps else 0.0,
                "swing_p90": round(jumps_sorted[int(0.9 * len(jumps_sorted))], 1) if jumps else 0.0,
                "swing_ge_15": round(100.0 * sum(x >= 15.0 for x in jumps) / len(jumps), 1)
                if jumps
                else 0.0,
                "swing_ge_25": round(100.0 * sum(x >= 25.0 for x in jumps) / len(jumps), 1)
                if jumps
                else 0.0,
                "mtime": mtime,
                "stretch": stretch,
            }
        )
    results.sort(key=lambda r: r["mtime"], reverse=True)
    return results


def parse_sim_log(name: str, path: Path) -> dict | None:
    if not path.exists():
        return None
    seeds = []
    counts: dict[str, int] = {}
    pat = re.compile(
        r"^(\d+):\s+(.+?)\s+at\s+(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)\s+after\s+(\d+)\s+s;\s+"
        r"(\d+)\s+battles,\s+(\d+)\s+dodges,\s+(\d+)\s+sharp"
    )
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        m = pat.match(line.strip())
        if not m:
            continue
        outcome = m.group(2)
        counts[outcome] = counts.get(outcome, 0) + 1
        seeds.append(
            {
                "seed": int(m.group(1)),
                "outcome": outcome,
                "x": float(m.group(3)),
                "y": float(m.group(4)),
                "after_s": int(m.group(5)),
                "battles": int(m.group(6)),
                "dodges": int(m.group(7)),
                "sharp": int(m.group(8)),
            }
        )
    if not seeds:
        return None
    return {"name": name, "path": str(path), "total": len(seeds), "counts": counts, "seeds": seeds}


def load_sim_runs(video_replay: Path, extra: list[str]) -> list[dict]:
    runs = []
    sim_dir = video_replay / "sim-runs"
    if sim_dir.is_dir():
        for p in sorted(sim_dir.glob("*.txt")):
            parsed = parse_sim_log(p.stem, p)
            if parsed:
                runs.append(parsed)
    for spec in extra:
        if "=" in spec:
            name, path_s = spec.split("=", 1)
        else:
            path_s = spec
            name = Path(path_s).stem
        parsed = parse_sim_log(name, Path(path_s))
        if parsed:
            runs.append(parsed)
    return runs


def load_ground_map(repo_root: Path) -> dict | None:
    path = repo_root / "src/games/pokemon/sv/actions/walk/live/test/station_2_to_3_ground.json"
    if not path.exists():
        return None
    data = json.loads(path.read_text(encoding="utf-8"))
    g = data["ground"]
    rows_raw = [
        "".join(ch * int(n) for n, ch in re.findall(r"(\d+)(.)", r)) for r in g["rows"]
    ]
    # Downsample by 4x (0.4 run-second cells) for crisp, fast canvas rendering
    step = 4
    sampled = [row[::step] for row in rows_raw[::step]]
    return {
        "x0": g["right_of"],
        "y0": g["ahead_of"],
        "cell": g["cell"] * step,
        "huts": data["huts"],
        "rows": sampled,
        "golden": GOLDEN_LINE,
    }


HTML_TEMPLATE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>SV AutoNav Backtest &amp; Simulation Dashboard</title>
<style>
  :root {
    --bg: #0d1117; --panel: #161b22; --border: #30363d; --text: #e6edf3;
    --muted: #8b949e; --accent: #58a6ff; --green: #3fb950; --red: #f85149;
    --amber: #d29922; --purple: #bc8cff;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: var(--bg); color: var(--text); font-size: 14px; line-height: 1.45;
  }
  header {
    padding: 16px 24px; border-bottom: 1px solid var(--border);
    display: flex; justify-content: space-between; align-items: center; gap: 16px;
    background: var(--panel); position: sticky; top: 0; z-index: 10;
  }
  header h1 { margin: 0; font-size: 18px; font-weight: 600; }
  .tabs { display: flex; gap: 8px; }
  .tab {
    background: transparent; color: var(--muted); border: 1px solid var(--border);
    padding: 6px 14px; border-radius: 6px; cursor: pointer; font-size: 13px;
  }
  .tab.active { background: var(--accent); color: #0d1117; border-color: var(--accent); font-weight: 600; }
  main { max-width: 1380px; margin: 0 auto; padding: 20px 24px 48px; }
  .section { display: none; }
  .section.active { display: block; }
  .grid { display: grid; gap: 16px; }
  .grid-4 { grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); }
  .grid-2 { grid-template-columns: repeat(auto-fit, minmax(460px, 1fr)); }
  .card {
    background: var(--panel); border: 1px solid var(--border); border-radius: 8px; padding: 16px;
  }
  .card h2 { margin: 0 0 12px; font-size: 15px; font-weight: 600; }
  .card h3 { margin: 0 0 8px; font-size: 13px; color: var(--muted); font-weight: 500; }
  .kpi { font-size: 28px; font-weight: 700; margin: 4px 0; }
  .delta { font-size: 12px; font-weight: 600; }
  .good { color: var(--green); }
  .bad { color: var(--red); }
  .warn { color: var(--amber); }
  .muted { color: var(--muted); }
  .controls { display: flex; flex-wrap: wrap; gap: 12px; align-items: center; margin-bottom: 16px; }
  select {
    background: var(--bg); color: var(--text); border: 1px solid var(--border);
    padding: 6px 10px; border-radius: 6px; font-size: 13px;
  }
  table { width: 100%; border-collapse: collapse; font-size: 13px; }
  th, td { padding: 7px 10px; border-bottom: 1px solid var(--border); text-align: left; }
  th { color: var(--muted); font-weight: 600; font-size: 12px; }
  td.num, th.num { text-align: right; font-variant-numeric: tabular-nums; }
  tr:hover td { background: rgba(88, 166, 255, 0.06); }
  .pill {
    display: inline-block; padding: 2px 8px; border-radius: 12px; font-size: 11px; font-weight: 600;
  }
  .pill-ok { background: rgba(63,185,80,0.18); color: var(--green); }
  .pill-bad { background: rgba(248,81,73,0.18); color: var(--red); }
  .pill-warn { background: rgba(210,153,34,0.18); color: var(--amber); }
  .pill-info { background: rgba(88,166,255,0.18); color: var(--accent); }
  canvas { width: 100%; display: block; border-radius: 6px; background: #090d13; }
  .legend { display: flex; flex-wrap: wrap; gap: 14px; font-size: 12px; color: var(--muted); margin-top: 8px; }
  .dot { display: inline-block; width: 10px; height: 10px; border-radius: 50%; margin-right: 5px; vertical-align: middle; }
</style>
</head>
<body>
<header>
  <div>
    <h1>SV Area Zero AutoNav — Backtest &amp; Simulation Dashboard</h1>
    <div class="muted" id="meta-line"></div>
  </div>
  <div class="tabs">
    <button class="tab active" data-tab="backtest">Backtest A/B</button>
    <button class="tab" data-tab="sim">Closed-Loop Sim &amp; Map</button>
    <button class="tab" data-tab="console">Console Walks</button>
    <button class="tab" data-tab="scenarios">Scenario Catalog</button>
  </div>
</header>

<main>
  <!-- BACKTEST A/B -->
  <section id="tab-backtest" class="section active">
    <div class="controls">
      <label>Baseline (A): <select id="sel-a"></select></label>
      <label>Candidate (B): <select id="sel-b"></select></label>
    </div>
    <div class="grid grid-4" id="bt-kpis" style="margin-bottom:16px"></div>
    <div class="grid grid-2" style="margin-bottom:16px">
      <div class="card">
        <h2>Within 20° of Golden Route by Distance Along Slope</h2>
        <canvas id="chart-acc" height="260"></canvas>
        <div class="legend">
          <span><span class="dot" style="background:#8b949e"></span>Baseline (A)</span>
          <span><span class="dot" style="background:#58a6ff"></span>Candidate (B)</span>
        </div>
      </div>
      <div class="card">
        <h2>Median Heading Error (+ right / − left) Along Route</h2>
        <canvas id="chart-err" height="260"></canvas>
        <div class="legend">
          <span><span class="dot" style="background:#8b949e"></span>Baseline (A)</span>
          <span><span class="dot" style="background:#3fb950"></span>Candidate (B)</span>
          <span>Dashed = 0° (exact match to golden passing runs)</span>
        </div>
      </div>
    </div>
    <div class="card">
      <h2>All Backtest Tags (sorted by most recent)</h2>
      <table id="tbl-tags">
        <thead>
          <tr>
            <th>Tag</th><th class="num">Walks</th><th class="num">Frames</th>
            <th class="num">Within 20°</th><th class="num">&gt;20° Left</th><th class="num">&gt;20° Right</th>
            <th class="num">Swing Med</th><th class="num">Swing p90</th>
            <th class="num">≥15°</th><th class="num">≥25°</th>
          </tr>
        </thead>
        <tbody></tbody>
      </table>
    </div>
  </section>

  <!-- CLOSED-LOOP SIM & MAP -->
  <section id="tab-sim" class="section">
    <div class="controls">
      <label>Sim Run: <select id="sel-sim"></select></label>
      <span class="muted" id="sim-hint"></span>
    </div>
    <div class="grid grid-4" id="sim-kpis" style="margin-bottom:16px"></div>
    <div class="grid grid-2" style="margin-bottom:16px">
      <div class="card">
        <h2>Station 2 → 3 Ground Map &amp; Sim Endpoints</h2>
        <canvas id="map-canvas" height="420"></canvas>
        <div class="legend">
          <span><span class="dot" style="background:#f85149"></span>Drop (D) / Fell</span>
          <span><span class="dot" style="background:#6e7681"></span>Rock / Wall (#)</span>
          <span><span class="dot" style="background:#1c3d2e"></span>Open Lawn</span>
          <span><span class="dot" style="background:#58a6ff"></span>Golden Route</span>
          <span><span class="dot" style="background:#3fb950"></span>Reached Huts</span>
          <span><span class="dot" style="background:#d29922"></span>Off Known Ground</span>
        </div>
      </div>
      <div class="card" style="max-height:510px; overflow:auto;">
        <h2>Per-Seed Results</h2>
        <table id="tbl-sim">
          <thead>
            <tr>
              <th class="num">Seed</th><th>Outcome</th><th class="num">End (x, y)</th>
              <th class="num">Time</th><th class="num">Battles</th><th class="num">Dodges</th><th class="num">Sharp</th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>
    </div>
  </section>

  <!-- CONSOLE WALKS -->
  <section id="tab-console" class="section">
    <div class="card">
      <h2>Console Walks by Described Legs (99.90-station-2-to-3-by-legs)</h2>
      <table id="tbl-console">
        <thead>
          <tr>
            <th>Walk</th><th class="num">Looks</th><th class="num">Median Jump</th>
            <th class="num">p90 Jump</th><th class="num">≥25°</th>
            <th class="num">Gap (s)</th><th class="num">Pic Lag (s)</th><th>Outcome</th>
          </tr>
        </thead>
        <tbody></tbody>
      </table>
    </div>
  </section>

  <!-- SCENARIO CATALOG -->
  <section id="tab-scenarios" class="section">
    <div class="grid grid-2" style="margin-bottom:16px">
      <div class="card">
        <h2>CI Suites (from docs/research/sv-walk-tests/README.md)</h2>
        <table id="tbl-ci"><thead><tr><th>Suite</th><th>Made from</th><th>Shows</th></tr></thead><tbody></tbody></table>
      </div>
      <div class="card">
        <h2>Local-Only Suites</h2>
        <table id="tbl-local"><thead><tr><th>Case</th><th>Made from</th><th>Must show</th></tr></thead><tbody></tbody></table>
      </div>
    </div>
    <div class="card">
      <h2>Documented Failed Console Walks</h2>
      <table id="tbl-failed"><thead><tr><th>Walk</th><th>What went wrong</th><th>CI Coverage</th></tr></thead><tbody></tbody></table>
    </div>
  </section>
</main>

<script>
const DATA = __DATA_JSON__;

document.getElementById("meta-line").textContent =
  `${DATA.backtest.length} backtest tags · ${DATA.sim.length} sim runs · ${DATA.console.length} console leg walks · generated ${DATA.generated_at}`;

// Tabs
document.querySelectorAll(".tab").forEach(btn => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab").forEach(b => b.classList.remove("active"));
    document.querySelectorAll(".section").forEach(s => s.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById("tab-" + btn.dataset.tab).classList.add("active");
    if (btn.dataset.tab === "sim") renderSim();
    if (btn.dataset.tab === "backtest") renderBacktest();
  });
});

// ---- Backtest ----
const selA = document.getElementById("sel-a");
const selB = document.getElementById("sel-b");
DATA.backtest.forEach((t, i) => {
  selA.add(new Option(`${t.tag} (${t.walks}w, ${t.within_20}%)`, i));
  selB.add(new Option(`${t.tag} (${t.walks}w, ${t.within_20}%)`, i));
});
const idxBase = DATA.backtest.findIndex(t => t.tag === "2far-reach-wide");
const idxCand = DATA.backtest.findIndex(t => t.tag === "road1");
if (idxBase >= 0) selA.value = idxBase;
else if (DATA.backtest.length > 1) selA.value = 1;
if (idxCand >= 0) selB.value = idxCand;
else selB.value = 0;

selA.addEventListener("change", renderBacktest);
selB.addEventListener("change", renderBacktest);

function kpiCard(title, val, sub, cls) {
  return `<div class="card"><h3>${title}</h3><div class="kpi">${val}</div><div class="delta ${cls}">${sub}</div></div>`;
}

function drawLineChart(canvasId, seriesA, seriesB, yMin, yMax, yFmt, zeroLine) {
  const c = document.getElementById(canvasId);
  const ctx = c.getContext("2d");
  const W = c.width = c.clientWidth * 2;
  const H = c.height = 520;
  ctx.clearRect(0, 0, W, H);
  const pad = { l: 76, r: 24, t: 24, b: 56 };
  const pw = W - pad.l - pad.r, ph = H - pad.t - pad.b;
  const xs = Array.from(new Set([...seriesA.map(p => p.x), ...seriesB.map(p => p.x)])).sort((a,b) => a-b);
  if (!xs.length) return;
  const xMin = xs[0], xMax = xs[xs.length - 1] || 1;
  const X = x => pad.l + ((x - xMin) / Math.max(1, xMax - xMin)) * pw;
  const Y = y => pad.t + (1 - (y - yMin) / (yMax - yMin)) * ph;

  ctx.strokeStyle = "#21262d"; ctx.lineWidth = 2; ctx.font = "20px sans-serif"; ctx.fillStyle = "#8b949e";
  for (let i = 0; i <= 4; i++) {
    const yv = yMin + (i / 4) * (yMax - yMin);
    const yp = Y(yv);
    ctx.beginPath(); ctx.moveTo(pad.l, yp); ctx.lineTo(W - pad.r, yp); ctx.stroke();
    ctx.fillText(yFmt(yv), 8, yp + 7);
  }
  if (zeroLine !== null) {
    ctx.save(); ctx.setLineDash([8, 8]); ctx.strokeStyle = "#484f58";
    ctx.beginPath(); ctx.moveTo(pad.l, Y(zeroLine)); ctx.lineTo(W - pad.r, Y(zeroLine)); ctx.stroke();
    ctx.restore();
  }
  xs.forEach((x, i) => {
    if (i % 2 === 0) ctx.fillText(String(x), X(x) - 10, H - 16);
  });

  function plot(pts, color, width) {
    if (!pts.length) return;
    ctx.strokeStyle = color; ctx.lineWidth = width; ctx.beginPath();
    pts.forEach((p, i) => {
      const px = X(p.x), py = Y(Math.max(yMin, Math.min(yMax, p.y)));
      if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
    });
    ctx.stroke();
    ctx.fillStyle = color;
    pts.forEach(p => {
      ctx.beginPath();
      ctx.arc(X(p.x), Y(Math.max(yMin, Math.min(yMax, p.y))), 5, 0, Math.PI * 2);
      ctx.fill();
    });
  }
  plot(seriesA, "#8b949e", 3);
  plot(seriesB, canvasId === "chart-acc" ? "#58a6ff" : "#3fb950", 4);
}

function renderBacktest() {
  if (!DATA.backtest.length) return;
  const a = DATA.backtest[+selA.value];
  const b = DATA.backtest[+selB.value];
  const dAcc = (b.within_20 - a.within_20).toFixed(1);
  const dP90 = (b.swing_p90 - a.swing_p90).toFixed(1);
  const d25 = (b.swing_ge_25 - a.swing_ge_25).toFixed(1);
  const d15 = (b.swing_ge_15 - a.swing_ge_15).toFixed(1);
  document.getElementById("bt-kpis").innerHTML = [
    kpiCard("Within 20° of Golden Route", `${b.within_20}%`, `${dAcc >= 0 ? "+" : ""}${dAcc}% vs ${a.tag} (${a.within_20}%)`, dAcc >= 0 ? "good" : "bad"),
    kpiCard("Swing p90 (deg)", `${b.swing_p90}°`, `${dP90 <= 0 ? "" : "+"}${dP90}° vs ${a.tag} (${a.swing_p90}°)`, dP90 <= 0 ? "good" : "bad"),
    kpiCard("Jumps ≥ 25°", `${b.swing_ge_25}%`, `${d25 <= 0 ? "" : "+"}${d25}% vs ${a.tag} (${a.swing_ge_25}%)`, d25 <= 0 ? "good" : "bad"),
    kpiCard("Jumps ≥ 15°", `${b.swing_ge_15}%`, `${d15 <= 0 ? "" : "+"}${d15}% vs ${a.tag} (${a.swing_ge_15}%)`, d15 <= 0 ? "good" : "bad"),
  ].join("");

  drawLineChart("chart-acc",
    a.stretch.map(s => ({ x: s.along, y: s.within_20 })),
    b.stretch.map(s => ({ x: s.along, y: s.within_20 })),
    0, 100, v => v.toFixed(0) + "%", null
  );
  drawLineChart("chart-err",
    a.stretch.map(s => ({ x: s.along, y: s.med_err })),
    b.stretch.map(s => ({ x: s.along, y: s.med_err })),
    -30, 30, v => (v > 0 ? "+" : "") + v.toFixed(0) + "°", 0
  );

  const tb = document.querySelector("#tbl-tags tbody");
  tb.innerHTML = DATA.backtest.map(t => `
    <tr>
      <td><strong>${t.tag}</strong></td>
      <td class="num">${t.walks}</td><td class="num">${t.frames}</td>
      <td class="num">${t.within_20}%</td><td class="num">${t.left_20}%</td><td class="num">${t.right_20}%</td>
      <td class="num">${t.swing_med}°</td><td class="num">${t.swing_p90}°</td>
      <td class="num">${t.swing_ge_15}%</td><td class="num">${t.swing_ge_25}%</td>
    </tr>`).join("");
}

// ---- Closed-loop Sim & Map ----
const selSim = document.getElementById("sel-sim");
DATA.sim.forEach((s, i) => selSim.add(new Option(`${s.name} (${s.total} seeds)`, i)));
selSim.addEventListener("change", renderSim);

function outcomePill(o) {
  if (o === "at the huts") return `<span class="pill pill-ok">${o}</span>`;
  if (o === "fell") return `<span class="pill pill-bad">${o}</span>`;
  if (o.startsWith("off")) return `<span class="pill pill-warn">${o}</span>`;
  return `<span class="pill pill-info">${o}</span>`;
}

function drawMap(sim) {
  const m = DATA.ground_map;
  if (!m) return;
  const c = document.getElementById("map-canvas");
  const ctx = c.getContext("2d");
  const W = c.width = c.clientWidth * 2;
  const H = c.height = 840;
  ctx.fillStyle = "#090d13"; ctx.fillRect(0, 0, W, H);
  const rows = m.rows, nY = rows.length, nX = rows[0].length;
  const scale = Math.min((W - 40) / nX, (H - 40) / nY);
  const ox = (W - nX * scale) / 2, oy = (H - nY * scale) / 2;
  const toPx = (x, y) => [ox + ((x - m.x0) / m.cell) * scale, oy + (nY - 1 - (y - m.y0) / m.cell) * scale];

  for (let ry = 0; ry < nY; ry++) {
    const row = rows[ry];
    const py = oy + (nY - 1 - ry) * scale;
    for (let rx = 0; rx < nX; rx++) {
      const ch = row[rx];
      if (ch === " ") continue;
      ctx.fillStyle = ch === "D" ? "#4c1a1d" : ch === "#" ? "#30363d" : ch === "." ? "#132a1f" : "#1c2128";
      ctx.fillRect(ox + rx * scale, py, scale + 0.6, scale + 0.6);
    }
  }
  // Golden polyline
  ctx.strokeStyle = "#58a6ff"; ctx.lineWidth = 4; ctx.beginPath();
  m.golden.forEach(([gx, gy], i) => {
    const [px, py] = toPx(gx, gy);
    if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
  });
  ctx.stroke();

  // Huts
  const [hx, hy] = toPx(m.huts[0], m.huts[1]);
  ctx.fillStyle = "#e3b341"; ctx.beginPath(); ctx.arc(hx, hy, 10, 0, Math.PI * 2); ctx.fill();

  // Sim endpoints
  if (sim) {
    sim.seeds.forEach(s => {
      const [px, py] = toPx(s.x, s.y);
      ctx.fillStyle = s.outcome === "at the huts" ? "#3fb950" : s.outcome === "fell" ? "#f85149" : "#d29922";
      ctx.beginPath(); ctx.arc(px, py, 7, 0, Math.PI * 2); ctx.fill();
      ctx.strokeStyle = "#0d1117"; ctx.lineWidth = 2; ctx.stroke();
    });
  }
}

function renderSim() {
  const sim = DATA.sim[+selSim.value];
  drawMap(sim);
  if (!sim) {
    document.getElementById("sim-hint").textContent = "Drop walks_on_ground.exe output into $GAMEPILOT_VIDEO_REPLAY/sim-runs/*.txt";
    return;
  }
  const huts = sim.counts["at the huts"] || 0;
  const fell = sim.counts["fell"] || 0;
  const off = sim.counts["off the known ground"] || 0;
  const other = sim.total - huts - fell - off;
  document.getElementById("sim-kpis").innerHTML = [
    kpiCard("At the Huts", `${huts} / ${sim.total}`, `${(100 * huts / sim.total).toFixed(0)}% arrival`, "good"),
    kpiCard("Fell", `${fell} / ${sim.total}`, `${(100 * fell / sim.total).toFixed(0)}% fall rate (target 0%)`, fell === 0 ? "good" : "bad"),
    kpiCard("Off Known Ground", `${off} / ${sim.total}`, "unknown outcome", off === 0 ? "good" : "warn"),
    kpiCard("Other (Battles / Gave Up)", `${other} / ${sim.total}`, "", other === 0 ? "good" : "bad"),
  ].join("");

  document.querySelector("#tbl-sim tbody").innerHTML = sim.seeds.map(s => `
    <tr>
      <td class="num">${s.seed}</td>
      <td>${outcomePill(s.outcome)}</td>
      <td class="num">(${s.x.toFixed(1)}, ${s.y.toFixed(1)})</td>
      <td class="num">${s.after_s}s</td>
      <td class="num">${s.battles}</td>
      <td class="num">${s.dodges}</td>
      <td class="num">${s.sharp}</td>
    </tr>`).join("");
}

// ---- Console Walks ----
document.querySelector("#tbl-console tbody").innerHTML = DATA.console.map(w => `
  <tr>
    <td><strong>Walk ${w.id}</strong></td>
    <td class="num">${w.looks}</td>
    <td class="num">${w.median_deg}°</td>
    <td class="num">${w.p90_deg}°</td>
    <td class="num ${w.pct_ge_25 >= 20 ? "bad" : ""}">${w.pct_ge_25}%</td>
    <td class="num">${w.gap_s}</td>
    <td class="num">${w.lag_s !== null ? w.lag_s : "—"}</td>
    <td class="muted">${w.outcome}</td>
  </tr>`).join("");

// ---- Scenarios ----
function fillTable(id, rows, keys) {
  document.querySelector(`#${id} tbody`).innerHTML = (rows || []).map(r =>
    `<tr>${keys.map(k => `<td>${r[k] || ""}</td>`).join("")}</tr>`
  ).join("");
}
fillTable("tbl-ci", DATA.scenarios["In CI"], ["Suite", "Made from", "Shows"]);
fillTable("tbl-local", DATA.scenarios["Only on one machine"], ["Case", "Made from", "Must show"]);
fillTable("tbl-failed", DATA.scenarios["The failed walks by legs, Station 2 to 3"], ["Walk", "What went wrong", "Case that covers it in CI"]);

renderBacktest();
</script>
</body>
</html>
"""


def build_html(repo_root: Path, video_replay: Path, extra_sims: list[str]) -> str:
    from datetime import datetime, timezone

    picsim_dir = find_picsim_dir(video_replay)
    payload = {
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        "scenarios": parse_markdown_tables(repo_root / "docs/research/sv-walk-tests/README.md"),
        "console": load_console_walks(video_replay),
        "backtest": load_backtest_tags(video_replay, picsim_dir),
        "sim": load_sim_runs(video_replay, extra_sims),
        "ground_map": load_ground_map(repo_root),
    }
    return HTML_TEMPLATE.replace("__DATA_JSON__", json.dumps(payload))


def main() -> None:
    parser = argparse.ArgumentParser(description="Build SV AutoNav backtest & simulation dashboard")
    parser.add_argument(
        "--video-replay",
        default=os.environ.get(
            "GAMEPILOT_VIDEO_REPLAY",
            os.path.expanduser("~/.local/share/gamepilot/video-replay"),
        ),
        help="Path to video-replay directory (default: $GAMEPILOT_VIDEO_REPLAY or ~/.local/share/gamepilot/video-replay)",
    )
    parser.add_argument("--out", default=None, help="Output HTML file path")
    parser.add_argument("--sim", action="append", default=[], help="Extra sim log as NAME=PATH or PATH")
    parser.add_argument("--serve", type=int, default=0, help="Serve output directory on 127.0.0.1:PORT")
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parents[2]
    video_replay = Path(args.video_replay)
    out_path = Path(args.out) if args.out else video_replay / "dashboard.html"

    html = build_html(repo_root, video_replay, args.sim)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(html, encoding="utf-8")
    print(f"Wrote {out_path} ({len(html):,} bytes)")

    if args.serve:
        os.chdir(out_path.parent)
        url = f"http://127.0.0.1:{args.serve}/{out_path.name}"
        print(f"Serving at {url}")
        server = http.server.ThreadingHTTPServer(("127.0.0.1", args.serve), http.server.SimpleHTTPRequestHandler)
        server.serve_forever()


if __name__ == "__main__":
    main()

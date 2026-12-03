#!/usr/bin/env python3
# harness: project
"""Deterministic run-diagnostic bundle for failed GamePilot runs.

Turns a GamePilot run directory (or the most recent failed run under a runs
directory) into a concise ~25-40 line diagnostic bundle for triage:
  - Run header (folder, outcome/cause, failing step, duration)
  - Targeted keyframes from frames/index.jsonl (event_start, last_moving,
    stall_onset, failure)
  - Wire summary from wire.jsonl / wire.jsonl.gz in the failing step's window
    (recent controller commands, core.motion_flow@1 stats, key probe transitions)
  - Recent story.log tail for the failing step

Usage:
  python3 dev/lib/run_diag.py <run-dir> [--step <event_id>] [--json]
  python3 dev/lib/run_diag.py --runs-dir <dir> --latest-fail [--step <event_id>] [--json]
"""
from __future__ import annotations

import argparse
from collections import deque
import gzip
import json
import math
import os
from pathlib import Path
import re
import statistics
import sys
from typing import Any
import zlib

DEFAULT_LAST_CMDS = 8
DEFAULT_STORY_TAIL = 10
DEFAULT_MAX_TRANSITIONS = 6
DEFAULT_R_MIN = 0.25
DEFAULT_V_MIN = 0.02
MIN_VECTOR_NORM = 1e-9

BRIGHTNESS_DARK_THRESHOLD = 15.0
FRACTION_HIGH_THRESHOLD = 0.5
SCORE_MATCH_THRESHOLD = 0.75

KEY_PROBE_KEYWORDS = (
    "dialog",
    "fade",
    "black",
    "battle",
    "menu",
    "overworld",
    "title",
    "home",
    "prompt",
    "cursor",
    "textbox",
    "loading",
    "screen",
)

SUMMARY_FAIL_RE = re.compile(
    r"^FAIL\s+(?P<name>.+?)\s+at\s+(?P<at>[^:]+?):\s*(?P<reason>.*)$"
)
STEP_NUMBER_RE = re.compile(r"^#(\d+)\s+(.+)$")
STORY_STEP_RE = re.compile(r"^\[Run\]\s+\S+\s+(#\d+\s+\S+?)(?::|\s|$)")


def read_json_file(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            data = json.load(fh)
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def read_text_lines(path: Path) -> list[str]:
    if not path.is_file():
        return []
    try:
        with path.open("r", encoding="utf-8", errors="replace") as fh:
            return [line.rstrip("\r\n") for line in fh]
    except OSError:
        return []


def normalize_step_id(raw: str | None) -> str | None:
    if not raw:
        return None
    text = raw.strip()
    if not text:
        return None
    match = STEP_NUMBER_RE.match(text)
    if match:
        return match.group(2).strip()
    return text


def step_matches(candidate: str | None, target: str | None) -> bool:
    if not candidate or not target:
        return False
    cand = candidate.strip()
    tgt = target.strip()
    if cand == tgt:
        return True
    norm_cand = normalize_step_id(cand)
    norm_tgt = normalize_step_id(tgt)
    return bool(norm_cand and norm_tgt and norm_cand == norm_tgt)


def is_failed_run_dir(run_dir: Path) -> bool:
    summary_lines = read_text_lines(run_dir / "summary.txt")
    for line in summary_lines:
        stripped = line.strip()
        if stripped:
            return stripped.startswith("FAIL")
    run_json = read_json_file(run_dir / "run.json")
    if run_json is not None:
        return str(run_json.get("result", "")).lower() == "fail"
    return False


def run_sort_key(run_dir: Path) -> tuple[int, str]:
    run_json = read_json_file(run_dir / "run.json")
    ts_ms: int | None = None
    if run_json is not None:
        for key in ("ended_ms", "started_ms"):
            val = run_json.get(key)
            if isinstance(val, (int, float)) and val > 0:
                ts_ms = int(val)
                break
    if ts_ms is None:
        try:
            ts_ms = int(run_dir.stat().st_mtime * 1000)
        except OSError:
            ts_ms = 0
    return (ts_ms, run_dir.name)


def find_latest_failed_run(runs_dir: Path) -> Path | None:
    if not runs_dir.is_dir():
        return None
    failed = [
        entry
        for entry in runs_dir.iterdir()
        if entry.is_dir() and is_failed_run_dir(entry)
    ]
    if not failed:
        return None
    return max(failed, key=run_sort_key)


def parse_summary(run_dir: Path) -> dict[str, Any]:
    lines = read_text_lines(run_dir / "summary.txt")
    first_line = next((line.strip() for line in lines if line.strip()), "")
    run_json = read_json_file(run_dir / "run.json") or {}

    outcome = "UNKNOWN"
    step_raw: str | None = None
    cause = ""

    if first_line:
        match = SUMMARY_FAIL_RE.match(first_line)
        if match:
            outcome = "FAIL"
            step_raw = match.group("at").strip()
            cause = match.group("reason").strip()
        elif first_line.startswith("FAIL"):
            outcome = "FAIL"
            cause = first_line[4:].strip()
        elif first_line.startswith("PASS"):
            outcome = "PASS"
            cause = first_line[4:].strip()
        else:
            cause = first_line

    if outcome == "UNKNOWN" and run_json.get("result"):
        outcome = str(run_json["result"]).upper()
    if not step_raw and run_json.get("at"):
        step_raw = str(run_json["at"]).strip()
    if not cause and run_json.get("reason"):
        cause = str(run_json["reason"]).strip()

    duration_ms: float | None = None
    started_ms = run_json.get("started_ms")
    ended_ms = run_json.get("ended_ms")
    if (
        isinstance(started_ms, (int, float))
        and isinstance(ended_ms, (int, float))
        and ended_ms >= started_ms
    ):
        duration_ms = float(ended_ms - started_ms)

    return {
        "outcome": outcome,
        "cause": cause,
        "step_raw": step_raw,
        "summary_line": first_line,
        "duration_ms": duration_ms,
    }


def parse_frames_index(run_dir: Path) -> list[dict[str, Any]]:
    index_path = run_dir / "frames" / "index.jsonl"
    if not index_path.is_file():
        return []
    frames: list[dict[str, Any]] = []
    try:
        with index_path.open("r", encoding="utf-8", errors="replace") as fh:
            for line in fh:
                stripped = line.strip()
                if not stripped:
                    continue
                try:
                    item = json.loads(stripped)
                except json.JSONDecodeError:
                    continue
                if isinstance(item, dict):
                    frames.append(item)
    except OSError:
        return []
    return frames


def parse_story_log(run_dir: Path) -> tuple[list[str], list[tuple[str | None, list[str]]]]:
    lines = read_text_lines(run_dir / "story.log")
    if not lines:
        return [], []
    sections: list[tuple[str | None, list[str]]] = []
    current_step: str | None = None
    current_lines: list[str] = []
    for line in lines:
        match = STORY_STEP_RE.match(line.strip())
        if match:
            if current_lines:
                sections.append((current_step, current_lines))
            current_step = match.group(1).strip()
            current_lines = [line]
        else:
            current_lines.append(line)
    if current_lines:
        sections.append((current_step, current_lines))
    return lines, sections


def resolve_failing_step(
    override: str | None,
    summary_info: dict[str, Any],
    frames: list[dict[str, Any]],
    story_sections: list[tuple[str | None, list[str]]],
) -> tuple[str | None, str | None]:
    if override:
        raw = override.strip()
        return raw, normalize_step_id(raw)

    if summary_info.get("step_raw"):
        raw = str(summary_info["step_raw"]).strip()
        return raw, normalize_step_id(raw)

    for frame in reversed(frames):
        if frame.get("why") == "failure" and frame.get("step"):
            raw = str(frame["step"]).strip()
            return raw, normalize_step_id(raw)

    for step_name, _ in reversed(story_sections):
        if step_name:
            return step_name, normalize_step_id(step_name)

    for frame in reversed(frames):
        if frame.get("step"):
            raw = str(frame["step"]).strip()
            return raw, normalize_step_id(raw)

    return None, None


def extract_story_tail(
    all_lines: list[str],
    sections: list[tuple[str | None, list[str]]],
    step_target: str | None,
    limit: int = DEFAULT_STORY_TAIL,
) -> list[str]:
    if not all_lines:
        return []
    if step_target:
        matched: list[str] = []
        for step_name, lines in sections:
            if step_matches(step_name, step_target):
                matched.extend(lines)
        if matched:
            return matched[-limit:]
    return all_lines[-limit:]


def compute_step_window(
    frames: list[dict[str, Any]],
    step_target: str | None,
) -> tuple[float | None, float | None]:
    if not frames or not step_target:
        return None, None
    matching_indices = [
        idx for idx, frame in enumerate(frames) if step_matches(frame.get("step"), step_target)
    ]
    if not matching_indices:
        return None, None

    first_idx = matching_indices[0]
    last_idx = matching_indices[-1]
    start_val = frames[first_idx].get("t_ms")
    start_t_ms = float(start_val) if isinstance(start_val, (int, float)) else None

    end_t_ms: float | None = None
    for frame in frames[last_idx + 1 :]:
        other_step = frame.get("step")
        if other_step and not step_matches(other_step, step_target):
            val = frame.get("t_ms")
            if isinstance(val, (int, float)):
                end_t_ms = float(val)
            break
    return start_t_ms, end_t_ms


def circular_median_deg(angles_deg: list[float]) -> float | None:
    if not angles_deg:
        return None
    sin_sum = sum(math.sin(math.radians(a)) for a in angles_deg)
    cos_sum = sum(math.cos(math.radians(a)) for a in angles_deg)
    if math.hypot(sin_sum, cos_sum) < MIN_VECTOR_NORM:
        return round(statistics.median(angles_deg) % 360.0, 1)
    mean_deg = math.degrees(math.atan2(sin_sum, cos_sum)) % 360.0
    unwrapped = []
    for a in angles_deg:
        diff = ((a - mean_deg + 180.0) % 360.0) - 180.0
        unwrapped.append(mean_deg + diff)
    med = statistics.median(unwrapped) % 360.0
    return round(0.0 if med >= 360.0 else med, 1)


def format_command(cmd: dict[str, Any]) -> str:
    parts: list[str] = []
    if "macro" in cmd:
        parts.append(f"macro={cmd['macro']}")
    press = cmd.get("press")
    if isinstance(press, list) and press:
        parts.append("press=[" + ",".join(str(b) for b in press) + "]")
    elif isinstance(press, str) and press:
        parts.append(f"press=[{press}]")
    if "left_stick" in cmd and isinstance(cmd["left_stick"], list) and len(cmd["left_stick"]) == 2:
        lx, ly = cmd["left_stick"]
        parts.append(f"lstick=[{lx:.2f},{ly:.2f}]")
    if "right_stick" in cmd and isinstance(cmd["right_stick"], list) and len(cmd["right_stick"]) == 2:
        rx, ry = cmd["right_stick"]
        parts.append(f"rstick=[{rx:.2f},{ry:.2f}]")
    if "stick" in cmd:
        parts.append(f"stick={cmd['stick']}")
    if "hold_ms" in cmd:
        parts.append(f"hold={cmd['hold_ms']}ms")
    if "cooldown_ms" in cmd and cmd["cooldown_ms"]:
        parts.append(f"cd={cmd['cooldown_ms']}ms")
    if "wait_ms" in cmd:
        parts.append(f"wait={cmd['wait_ms']}ms")
    if not parts:
        return json.dumps(cmd, separators=(",", ":"))
    return " ".join(parts)


def classify_probe_state(probe_val: dict[str, Any]) -> tuple[str, str] | None:
    kind = probe_val.get("kind")
    if kind == "core.color_stats@1":
        mean = probe_val.get("mean")
        if isinstance(mean, list) and len(mean) == 3 and all(isinstance(v, (int, float)) for v in mean):
            brightness = sum(mean) / 3.0
            state = "dark" if brightness < BRIGHTNESS_DARK_THRESHOLD else "lit"
            return state, f"{state}({brightness:.0f})"
    elif kind == "core.color_count@1":
        frac = probe_val.get("fraction")
        if isinstance(frac, (int, float)):
            state = "high" if frac >= FRACTION_HIGH_THRESHOLD else "low"
            return state, f"{state}({frac:.2f})"
    elif kind in ("core.template_match@1", "core.template_ncc@1"):
        score = probe_val.get("score")
        if isinstance(score, (int, float)):
            state = "match" if score >= SCORE_MATCH_THRESHOLD else "no_match"
            return state, f"{state}({score:.2f})"
    return None


def analyze_wire(
    run_dir: Path,
    window: tuple[float | None, float | None],
    *,
    last_cmds: int = DEFAULT_LAST_CMDS,
    r_min: float = DEFAULT_R_MIN,
    v_min: float = DEFAULT_V_MIN,
    max_transitions: int = DEFAULT_MAX_TRANSITIONS,
) -> dict[str, Any]:
    wire_path = run_dir / "wire.jsonl"
    if not wire_path.is_file():
        gz_path = run_dir / "wire.jsonl.gz"
        wire_path = gz_path if gz_path.is_file() else wire_path

    if not wire_path.is_file():
        return {
            "source": None,
            "truncated": False,
            "window_ms": [window[0], window[1]],
            "first_t_ms": None,
            "last_t_ms": None,
            "commands": [],
            "motion_flow": None,
            "transitions": [],
        }

    start_ms, end_ms = window
    first_t_ms: float | None = None
    last_t_ms: float | None = None
    truncated = False

    recent_cmds: deque[dict[str, Any]] = deque(maxlen=max(1, last_cmds))

    mf_probe_ids: set[str] = set()
    mf_valid = 0
    mf_invalid = 0
    mf_speeds: list[float] = []
    mf_headings: list[float] = []
    mf_responses: list[float] = []
    mf_all_responses: list[float] = []

    current_slow_ms = 0.0
    current_slow_start_t: float | None = None
    longest_slow_ms = 0.0
    final_slow_start_t: float | None = None
    last_moving_t_overall: float | None = None
    last_moving_before_final_stall_t: float | None = None

    probe_states: dict[str, tuple[str, str]] = {}
    all_transitions: list[dict[str, Any]] = []

    opener = gzip.open if wire_path.name.endswith(".gz") else open
    try:
        with opener(wire_path, "rt", encoding="utf-8", errors="replace") as fh:
            for raw_line in fh:
                line = raw_line.strip()
                if not line:
                    continue
                try:
                    rec = json.loads(line)
                except json.JSONDecodeError:
                    truncated = True
                    continue
                if not isinstance(rec, dict):
                    continue

                rec_t = rec.get("t_ms")
                msg = rec.get("msg")
                if not isinstance(msg, dict):
                    continue
                params = msg.get("params") if isinstance(msg.get("params"), dict) else {}

                t_ms: float | None = None
                if isinstance(params.get("t_ms"), (int, float)):
                    t_ms = float(params["t_ms"])
                elif isinstance(rec_t, (int, float)):
                    t_ms = float(rec_t)

                if t_ms is not None:
                    if first_t_ms is None:
                        first_t_ms = t_ms
                    last_t_ms = t_ms

                if t_ms is not None:
                    if start_ms is not None and t_ms < start_ms:
                        continue
                    if end_ms is not None and t_ms > end_ms:
                        continue

                direction = rec.get("dir")
                method = msg.get("method")

                if direction == "in" and method == "submit":
                    cmds = params.get("commands")
                    if isinstance(cmds, list):
                        for cmd in cmds:
                            if isinstance(cmd, dict):
                                recent_cmds.append(
                                    {
                                        "t_ms": round(t_ms, 1) if t_ms is not None else None,
                                        "text": format_command(cmd),
                                    }
                                )
                    continue

                if direction == "out" and method == "frame":
                    probes = params.get("probes")
                    if not isinstance(probes, dict):
                        continue
                    for probe_id, probe_val in probes.items():
                        if not isinstance(probe_val, dict):
                            continue
                        if probe_val.get("kind") == "core.motion_flow@1":
                            mf_probe_ids.add(probe_id)
                            dt_ms = probe_val.get("dt_ms", 0.0)
                            resp = probe_val.get("response", 0.0)
                            speed = probe_val.get("speed", 0.0)
                            dx = probe_val.get("dx", 0.0)
                            dy = probe_val.get("dy", 0.0)
                            if isinstance(resp, (int, float)) and math.isfinite(resp):
                                mf_all_responses.append(float(resp))
                            if (
                                not isinstance(dt_ms, (int, float))
                                or not math.isfinite(dt_ms)
                                or dt_ms <= 0.0
                            ):
                                mf_invalid += 1
                                current_slow_ms = 0.0
                                current_slow_start_t = None
                                continue
                            if isinstance(resp, (int, float)) and math.isfinite(resp):
                                mf_responses.append(float(resp))
                            if (
                                not isinstance(resp, (int, float))
                                or not math.isfinite(resp)
                                or resp < r_min
                            ):
                                mf_invalid += 1
                                current_slow_ms = 0.0
                                current_slow_start_t = None
                                continue

                            mf_valid += 1
                            speed_per_s = float(speed) * (1000.0 / float(dt_ms))
                            mf_speeds.append(speed_per_s)
                            if math.hypot(float(dx), float(dy)) >= MIN_VECTOR_NORM:
                                heading = math.degrees(math.atan2(-float(dx), float(dy))) % 360.0
                                mf_headings.append(heading)

                            if speed_per_s < v_min:
                                if current_slow_start_t is None:
                                    current_slow_start_t = t_ms
                                    final_slow_start_t = t_ms
                                    last_moving_before_final_stall_t = last_moving_t_overall
                                current_slow_ms += float(dt_ms)
                                if current_slow_ms > longest_slow_ms:
                                    longest_slow_ms = current_slow_ms
                            else:
                                current_slow_ms = 0.0
                                current_slow_start_t = None
                                last_moving_t_overall = t_ms
                        else:
                            classified = classify_probe_state(probe_val)
                            if classified is None:
                                continue
                            prev = probe_states.get(probe_id)
                            if prev is not None and prev[0] != classified[0]:
                                all_transitions.append(
                                    {
                                        "t_ms": round(t_ms, 1) if t_ms is not None else None,
                                        "probe": probe_id,
                                        "from": prev[1],
                                        "to": classified[1],
                                    }
                                )
                            probe_states[probe_id] = classified
    except (EOFError, OSError, zlib.error):
        truncated = True

    motion_flow: dict[str, Any] | None = None
    if mf_probe_ids:
        resp_pool = mf_responses or mf_all_responses
        motion_flow = {
            "probes": sorted(mf_probe_ids),
            "valid_frames": mf_valid,
            "invalid_frames": mf_invalid,
            "median_speed_per_s": round(statistics.median(mf_speeds), 4) if mf_speeds else None,
            "median_heading_deg": circular_median_deg(mf_headings),
            "min_response": round(min(resp_pool), 3) if resp_pool else None,
            "max_response": round(max(resp_pool), 3) if resp_pool else None,
            "longest_slow_streak_ms": round(longest_slow_ms, 1),
            "stall_onset_t_ms": round(final_slow_start_t, 1)
            if final_slow_start_t is not None
            else None,
            "last_moving_t_ms": round(last_moving_before_final_stall_t, 1)
            if last_moving_before_final_stall_t is not None
            else None,
        }

    key_transitions = [
        tr
        for tr in all_transitions
        if any(kw in tr["probe"].lower() for kw in KEY_PROBE_KEYWORDS)
    ]
    selected_transitions = (key_transitions or all_transitions)[-max_transitions:]

    return {
        "source": wire_path.name,
        "truncated": truncated,
        "window_ms": [
            round(start_ms, 1) if start_ms is not None else None,
            round(end_ms, 1) if end_ms is not None else None,
        ],
        "first_t_ms": round(first_t_ms, 1) if first_t_ms is not None else None,
        "last_t_ms": round(last_t_ms, 1) if last_t_ms is not None else None,
        "commands": list(recent_cmds),
        "motion_flow": motion_flow,
        "transitions": selected_transitions,
    }


def frame_entry_dict(frame: dict[str, Any]) -> dict[str, Any]:
    file_name = str(frame.get("file", ""))
    rel_path = f"frames/{file_name}" if file_name and not file_name.startswith("frames/") else file_name
    t_val = frame.get("t_ms")
    return {
        "path": rel_path,
        "t_ms": round(float(t_val), 1) if isinstance(t_val, (int, float)) else None,
        "why": str(frame.get("why", "")),
    }


def nearest_frame(
    frames: list[dict[str, Any]],
    target_t_ms: float,
    *,
    prefer: str,
) -> dict[str, Any] | None:
    timed = [f for f in frames if isinstance(f.get("t_ms"), (int, float))]
    if not timed:
        return None
    if prefer == "before":
        before = [f for f in timed if float(f["t_ms"]) <= target_t_ms]
        if before:
            return before[-1]
    elif prefer == "after":
        after = [f for f in timed if float(f["t_ms"]) >= target_t_ms]
        if after:
            return after[0]
    return min(timed, key=lambda f: abs(float(f["t_ms"]) - target_t_ms))


def select_keyframes(
    run_dir: Path,
    frames: list[dict[str, Any]],
    step_target: str | None,
    motion_flow: dict[str, Any] | None,
) -> dict[str, dict[str, Any] | None]:
    step_frames = (
        [f for f in frames if step_matches(f.get("step"), step_target)]
        if step_target
        else list(frames)
    )

    event_start = frame_entry_dict(step_frames[0]) if step_frames else None

    last_moving: dict[str, Any] | None = None
    stall_onset: dict[str, Any] | None = None
    if motion_flow and step_frames:
        lm_t = motion_flow.get("last_moving_t_ms")
        if isinstance(lm_t, (int, float)):
            chosen = nearest_frame(step_frames, float(lm_t), prefer="before")
            if chosen is not None:
                last_moving = frame_entry_dict(chosen)
        so_t = motion_flow.get("stall_onset_t_ms")
        if isinstance(so_t, (int, float)):
            chosen = nearest_frame(step_frames, float(so_t), prefer="after")
            if chosen is not None:
                stall_onset = frame_entry_dict(chosen)

    failure_frame: dict[str, Any] | None = None
    marked_failures = [f for f in step_frames if f.get("why") == "failure"]
    if not marked_failures:
        marked_failures = [f for f in frames if f.get("why") == "failure"]

    failure_png = run_dir / "failure.png"
    if failure_png.is_file():
        fail_t = None
        if marked_failures and isinstance(marked_failures[-1].get("t_ms"), (int, float)):
            fail_t = round(float(marked_failures[-1]["t_ms"]), 1)
        elif step_frames and isinstance(step_frames[-1].get("t_ms"), (int, float)):
            fail_t = round(float(step_frames[-1]["t_ms"]), 1)
        failure_frame = {"path": "failure.png", "t_ms": fail_t, "why": "failure"}
    elif marked_failures:
        failure_frame = frame_entry_dict(marked_failures[-1])
    elif step_frames:
        failure_frame = frame_entry_dict(step_frames[-1])

    return {
        "event_start": event_start,
        "last_moving": last_moving,
        "stall_onset": stall_onset,
        "failure": failure_frame,
    }


def format_duration(duration_ms: float | None) -> str:
    if duration_ms is None:
        return "n/a"
    sec = duration_ms / 1000.0
    if sec < 60.0:
        return f"{sec:.1f}s"
    mins = int(sec // 60)
    rem = sec - mins * 60
    return f"{mins}m{rem:04.1f}s"


def build_diagnostic(
    run_dir: Path,
    *,
    step_override: str | None = None,
    last_cmds: int = DEFAULT_LAST_CMDS,
    r_min: float = DEFAULT_R_MIN,
    v_min: float = DEFAULT_V_MIN,
) -> dict[str, Any]:
    summary_info = parse_summary(run_dir)
    frames = parse_frames_index(run_dir)
    story_lines, story_sections = parse_story_log(run_dir)
    step_raw, event_id = resolve_failing_step(
        step_override, summary_info, frames, story_sections
    )

    window = compute_step_window(frames, step_raw or event_id)
    wire = analyze_wire(
        run_dir,
        window,
        last_cmds=last_cmds,
        r_min=r_min,
        v_min=v_min,
    )
    keyframes = select_keyframes(
        run_dir, frames, step_raw or event_id, wire.get("motion_flow")
    )
    story_tail = extract_story_tail(story_lines, story_sections, step_raw or event_id)

    duration_ms = summary_info.get("duration_ms")
    if duration_ms is None and wire["first_t_ms"] is not None and wire["last_t_ms"] is not None:
        duration_ms = max(0.0, float(wire["last_t_ms"]) - float(wire["first_t_ms"]))
    if duration_ms is None and len(frames) >= 2:
        t_vals = [float(f["t_ms"]) for f in frames if isinstance(f.get("t_ms"), (int, float))]
        if len(t_vals) >= 2:
            duration_ms = max(0.0, t_vals[-1] - t_vals[0])

    return {
        "run_dir": str(run_dir),
        "folder": run_dir.name,
        "outcome": summary_info["outcome"],
        "cause": summary_info["cause"],
        "step": step_raw,
        "event_id": event_id,
        "duration_ms": round(duration_ms, 1) if duration_ms is not None else None,
        "keyframes": keyframes,
        "wire": wire,
        "story_tail": story_tail,
    }


def format_human(diag: dict[str, Any]) -> str:
    lines: list[str] = []
    lines.append(f"=== Run Diagnostic: {diag['folder']} ===")

    outcome_str = diag["outcome"]
    if diag["cause"]:
        outcome_str = f"{outcome_str} — {diag['cause']}"
    lines.append(f"Outcome:  {outcome_str}")

    step_disp = diag["step"] or "unknown"
    if diag["event_id"] and diag["event_id"] != diag["step"]:
        step_disp = f"{step_disp} (event_id: {diag['event_id']})"
    lines.append(f"Step:     {step_disp} | Duration: {format_duration(diag['duration_ms'])}")

    lines.append("")
    lines.append("Keyframes:")
    kf = diag["keyframes"]
    any_kf = False
    for label in ("event_start", "last_moving", "stall_onset", "failure"):
        entry = kf.get(label)
        if entry is None:
            continue
        any_kf = True
        t_str = f"t={entry['t_ms']:.1f}ms" if entry["t_ms"] is not None else "t=n/a"
        why_str = entry["why"] or "n/a"
        lines.append(f"  {label:<11}: {entry['path']:<20} {t_str:<13} why={why_str}")
    if not any_kf:
        lines.append("  (none — frames/index.jsonl and failure.png missing)")

    lines.append("")
    wire = diag["wire"]
    if not wire["source"]:
        lines.append("Wire summary: (no wire.jsonl or wire.jsonl.gz found)")
    else:
        w0, w1 = wire["window_ms"]
        if w0 is not None and w1 is not None:
            win_str = f"window {w0}..{w1}ms"
        elif w0 is not None:
            win_str = f"window {w0}ms..end"
        else:
            win_str = "full log"
        trunc_str = ", truncated" if wire["truncated"] else ""
        lines.append(f"Wire summary ({wire['source']}, {win_str}{trunc_str}):")

        mf = wire["motion_flow"]
        if mf is not None:
            probes_str = ",".join(mf["probes"])
            spd = f"{mf['median_speed_per_s']:.3f}/s" if mf["median_speed_per_s"] is not None else "n/a"
            hdg = f"{mf['median_heading_deg']:.1f}deg" if mf["median_heading_deg"] is not None else "n/a"
            resp = (
                f"[{mf['min_response']:.2f}..{mf['max_response']:.2f}]"
                if mf["min_response"] is not None and mf["max_response"] is not None
                else "n/a"
            )
            lines.append(
                f"  Motion flow ({probes_str}): valid={mf['valid_frames']} invalid={mf['invalid_frames']} "
                f"med_speed={spd} med_heading={hdg} resp={resp} max_slow={mf['longest_slow_streak_ms']:.0f}ms"
            )

        cmds = wire["commands"]
        if cmds:
            lines.append(f"  Last commands ({len(cmds)}):")
            for c in cmds:
                t_prefix = f"t={c['t_ms']:.0f}ms " if c["t_ms"] is not None else ""
                lines.append(f"    {t_prefix}{c['text']}")
        else:
            lines.append("  Last commands: (none)")

        transitions = wire["transitions"]
        if transitions:
            lines.append(f"  Probe transitions ({len(transitions)}):")
            for tr in transitions:
                t_prefix = f"t={tr['t_ms']:.0f}ms " if tr["t_ms"] is not None else ""
                lines.append(f"    {t_prefix}{tr['probe']}: {tr['from']} -> {tr['to']}")

    lines.append("")
    story = diag["story_tail"]
    if story:
        lines.append(f"Story log tail ({len(story)} lines):")
        for line in story:
            lines.append(f"  {line}")
    else:
        lines.append("Story log tail: (no story.log found)")

    return "\n".join(lines)


def default_runs_dir() -> Path:
    env_dir = os.environ.get("GAMEPILOT_RUNS")
    if env_dir:
        return Path(env_dir)
    return Path.home() / ".local" / "share" / "gamepilot" / "runs"


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Produce a deterministic diagnostic bundle for a failed GamePilot run."
    )
    parser.add_argument(
        "run_dir",
        nargs="?",
        help="Path to a single run directory.",
    )
    parser.add_argument(
        "--runs-dir",
        help="Directory containing run folders (used with --latest-fail).",
    )
    parser.add_argument(
        "--latest-fail",
        action="store_true",
        help="Select the most recent failed run folder under --runs-dir (or $GAMEPILOT_RUNS).",
    )
    parser.add_argument(
        "--step",
        help="Override the target step / event_id to diagnose.",
    )
    parser.add_argument(
        "--last-cmds",
        type=int,
        default=DEFAULT_LAST_CMDS,
        help=f"Number of recent controller commands to show (default: {DEFAULT_LAST_CMDS}).",
    )
    parser.add_argument(
        "--r-min",
        type=float,
        default=DEFAULT_R_MIN,
        help=f"Minimum core.motion_flow@1 response for a valid sample (default: {DEFAULT_R_MIN}).",
    )
    parser.add_argument(
        "--v-min",
        type=float,
        default=DEFAULT_V_MIN,
        help=f"Minimum speed_per_s below which motion_flow counts as slow/stalled (default: {DEFAULT_V_MIN}).",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        dest="as_json",
        help="Emit machine-readable JSON instead of human-readable text.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)

    if args.latest_fail:
        runs_root = Path(args.runs_dir) if args.runs_dir else default_runs_dir()
        target_dir = find_latest_failed_run(runs_root)
        if target_dir is None:
            print(f"error: no failed run found under {runs_root}", file=sys.stderr)
            return 1
    elif args.run_dir:
        target_dir = Path(args.run_dir)
        if not target_dir.is_dir():
            print(f"error: run directory not found: {target_dir}", file=sys.stderr)
            return 1
    else:
        print("error: provide <run-dir> or --latest-fail", file=sys.stderr)
        return 2

    diag = build_diagnostic(
        target_dir,
        step_override=args.step,
        last_cmds=args.last_cmds,
        r_min=args.r_min,
        v_min=args.v_min,
    )
    if args.as_json:
        print(json.dumps(diag, indent=2))
    else:
        print(format_human(diag))
    return 0


if __name__ == "__main__":
    sys.exit(main())

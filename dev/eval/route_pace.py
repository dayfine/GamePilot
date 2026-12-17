#!/usr/bin/env python3
"""Pace of a route checkpoint's run against the user's hand run of the same stretch.

Reads a run folder (watch_plan.json, watch_log.jsonl, daemon.json and wire.jsonl or
wire.jsonl.gz) and prints one row per event:
  wall      the event's start to its end (an unfinished run ends at its last log line)
  battle    wild battles inside it: "wild battle interrupted" to "back in the overworld"
  holds     left-stick holds, joined when the stick rests under JOIN_GAP_MS between them:
            each one is a stop and a start
  moving    ms the left stick is held (a hold cut by a cancel counts up to the cancel)
  stopped   wall - battle - moving: camera turns, minimap reads, menus, loads
  dash      whether any command pressed LStick (dash on the ride)
  ideal     a walk event: its route's length (the first leg's start, then each leg's target,
            from the "<leg> walk from (x, y) -> (x, y)" lines; rejoin "(line)" legs left out)
            at the dash's speed, DASH_PX_PER_S as Map_walk.dash_physics; any other event
            (menus, fly, heal, talks): its wall time as run, a fixed cost
then the total from the reference's from_event to the end against the reference seconds,
PASS within TARGET_RATIO of it, else SLOW, and the total against the ideal.

The reference comes from pace_reference.json beside the program's plans (the checkpoint's
reference_s, from_event and the recording window it was measured on), or --reference-s.
A padbridge recording (TSV: t_ms lx ly rx ry buttons) with --tsv and --window adds the hand
run's own row, measured the same way. Recordings live outside the repo; the reference file
keeps only their seconds and window.

  python3 dev/eval/route_pace.py RUN_DIR [--reference FILE | --reference-s S]
                                 [--tsv FILE --window START_MS END_MS] [--json]
"""
from __future__ import annotations

import argparse
from dataclasses import asdict, dataclass, field
import gzip
import json
import math
from pathlib import Path
import re
import sys

JOIN_GAP_MS = 250
STICK_DEADZONE = 0.2
DASH_BUTTON = "LStick"
BATTLE_START = "wild battle interrupted"
BATTLE_END = "back in the overworld"
TARGET_RATIO = 1.5  # the user: 1.5x the hand run is ok
DASH_PX_PER_S = 20.0  # src/games/pokemon/sv/actions/walk/lib/map_walk.ml, dash_physics
WALK_RE = re.compile(r"^SV (\S+): (.+?) walk from \(([-\d.]+), ([-\d.]+)\) -> "
                     r"\(([-\d.]+), ([-\d.]+)\)")
DEFAULT_REFERENCE = Path("src/games/pokemon/sv/programs/autostory/plans/pace_reference.json")


@dataclass
class Event:
    id: str
    start_ms: float
    end_ms: float


@dataclass
class Pace:
    name: str
    wall_ms: float = 0.0
    battle_ms: float = 0.0
    holds: int = 0
    moving_ms: float = 0.0
    dashes: int = 0
    battles: int = 0
    ideal_ms: float = 0.0

    @property
    def stopped_ms(self) -> float:
        return max(0.0, self.wall_ms - self.battle_ms - self.moving_ms)


@dataclass
class Report:
    checkpoint: str
    complete: bool
    result: str = ""
    events: list[Pace] = field(default_factory=list)
    total: Pace | None = None
    compared: Pace | None = None
    from_event: str | None = None
    reference_s: float | None = None
    reference_holds: int | None = None
    hand: Pace | None = None


# ---- run folder ---------------------------------------------------------------------------


def read_jsonl(path: Path) -> list[dict]:
    rows = []
    with path.open(encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def battle_spans(log: list[dict]) -> list[tuple[float, float]]:
    """(start, end) unix ms of each wild battle in watch_log rows."""
    spans = []
    start = None
    for row in log:
        line = row.get("line", "")
        if BATTLE_START in line and start is None:
            start = row["unix_ms"]
        elif BATTLE_END in line and start is not None:
            spans.append((start, row["unix_ms"]))
            start = None
    if start is not None and log:
        spans.append((start, log[-1]["unix_ms"]))
    return spans


def run_result(run: Path) -> str:
    """run.json's result (pass, fail) once the run ended, else empty."""
    path = run / "run.json"
    if not path.exists():
        return ""
    return json.loads(path.read_text(encoding="utf-8")).get("result", "")


def plan_events(plan: dict, last_ms: float) -> tuple[list[Event], bool]:
    """Events that started, in order; an unfinished one ends at last_ms."""
    events = []
    complete = True
    for e in plan.get("events", []):
        if "started_ms" not in e:
            complete = False
            continue
        end = e.get("ended_ms")
        if end is None:
            complete = False
            end = last_ms
        events.append(Event(e["id"], float(e["started_ms"]), float(end)))
    return events, complete


def open_wire(run: Path):
    plain = run / "wire.jsonl"
    if plain.exists():
        return plain.open(encoding="utf-8")
    packed = run / "wire.jsonl.gz"
    if packed.exists():
        return gzip.open(packed, "rt", encoding="utf-8")
    return None


def stick_moving(cmd: dict) -> bool:
    x, y = cmd.get("left_stick", (0.0, 0.0))
    return math.hypot(x, y) >= STICK_DEADZONE


def wire_motion(lines, clock_zero_ms: float) -> tuple[list[tuple[float, float]], list[float]]:
    """Left-stick holds as (start, end) unix ms, cut at a later cancel, and LStick press times.

    A batch's commands run one after another from its submit time."""
    holds: list[tuple[float, float]] = []
    dashes: list[float] = []
    for line in lines:
        if '"submit"' not in line and '"cancel"' not in line:
            continue
        row = json.loads(line)
        msg = row.get("msg", {})
        t = clock_zero_ms + row["t_ms"]
        if msg.get("method") == "cancel":
            holds = [(s, min(e, t)) for s, e in holds if s <= t]  # queued commands drop
            continue
        if msg.get("method") != "submit":
            continue
        for cmd in msg.get("params", {}).get("commands", []):
            hold = float(cmd.get("hold_ms", 0))
            if DASH_BUTTON in cmd.get("press", []):
                dashes.append(t)
            if "left_stick" in cmd and stick_moving(cmd) and hold > 0:
                holds.append((t, t + hold))
            t += hold + float(cmd.get("cooldown_ms", 0)) + float(cmd.get("wait_ms", 0))
    return holds, dashes


def join_holds(holds: list[tuple[float, float]]) -> list[tuple[float, float]]:
    joined: list[tuple[float, float]] = []
    for s, e in sorted(holds):
        if joined and s - joined[-1][1] < JOIN_GAP_MS:
            joined[-1] = (joined[-1][0], max(joined[-1][1], e))
        else:
            joined.append((s, e))
    return joined


def overlap(a: tuple[float, float], start: float, end: float) -> float:
    return max(0.0, min(a[1], end) - max(a[0], start))


def pace_in(name, start, end, holds, dashes, battles) -> Pace:
    """Pace of the window [start, end): holds and battles are cut to it."""
    inside = [h for h in holds if overlap(h, start, end) > 0]
    return Pace(
        name=name,
        wall_ms=end - start,
        battle_ms=sum(overlap(b, start, end) for b in battles),
        battles=sum(1 for b in battles if start <= b[0] < end),
        holds=len(inside),
        moving_ms=sum(overlap(h, start, end) for h in inside),
        dashes=sum(1 for d in dashes if start <= d < end),
    )


def run_pace(run: Path) -> tuple[str, list[Event], bool, list, list, list]:
    plan = json.loads((run / "watch_plan.json").read_text(encoding="utf-8"))
    log = read_jsonl(run / "watch_log.jsonl")
    last_ms = float(log[-1]["unix_ms"]) if log else 0.0
    events, complete = plan_events(plan, last_ms)
    battles = battle_spans(log)
    holds: list = []
    dashes: list = []
    daemon = run / "daemon.json"
    wire = open_wire(run)
    if wire is not None and daemon.exists():
        zero = float(json.loads(daemon.read_text(encoding="utf-8"))["clock_zero_unix_ms"])
        with wire:
            holds, dashes = wire_motion(wire, zero)
    return (plan.get("checkpoint", run.name), events, complete, join_holds(holds), dashes,
            battles, route_px(log))


def route_px(log: list[dict]) -> dict[str, float]:
    """Each walk event's route length in map px, from its walk lines."""
    points: dict[str, list[tuple[float, float]]] = {}
    seen: dict[str, set[str]] = {}
    for row in log:
        m = WALK_RE.match(row.get("line", ""))
        if not m:
            continue
        event, leg = m.group(1), m.group(2)
        if leg.endswith("(line)"):
            continue
        start = (float(m.group(3)), float(m.group(4)))
        target = (float(m.group(5)), float(m.group(6)))
        legs = seen.setdefault(event, set())
        path = points.setdefault(event, [start])
        if leg not in legs:
            legs.add(leg)
            path.append(target)
    return {event: sum(math.dist(a, b) for a, b in zip(path, path[1:]))
            for event, path in points.items()}


# ---- hand recording -----------------------------------------------------------------------


def tsv_pace(lines, start_ms: float, end_ms: float) -> Pace:
    """The hand run in a padbridge TSV's window [start_ms, end_ms], measured as a run is.

    Each row holds until the next row."""
    rows = []
    for line in lines:
        if not line.strip() or line.startswith("#"):
            continue
        cols = line.rstrip("\n").split("\t")
        rows.append((float(cols[0]), float(cols[1]), float(cols[2]),
                     cols[5].split(",") if len(cols) > 5 and cols[5] else []))
    holds = []
    dashes = []
    for i, (t, lx, ly, buttons) in enumerate(rows):
        nxt = rows[i + 1][0] if i + 1 < len(rows) else t
        if math.hypot(lx, ly) >= STICK_DEADZONE and nxt > t:
            holds.append((t, nxt))
        prev = rows[i - 1][3] if i > 0 else []
        if DASH_BUTTON in buttons and DASH_BUTTON not in prev:
            dashes.append(t)
    return pace_in("hand", start_ms, end_ms, join_holds(holds), dashes, [])


# ---- report -------------------------------------------------------------------------------


def load_reference(path: Path, checkpoint: str) -> dict | None:
    if not path.exists():
        return None
    refs = json.loads(path.read_text(encoding="utf-8")).get("checkpoints", {})
    return refs.get(checkpoint)


def build_report(run: Path, reference: dict | None, hand: Pace | None) -> Report:
    checkpoint, events, complete, holds, dashes, battles, routes = run_pace(run)
    report = Report(checkpoint=checkpoint, complete=complete, hand=hand,
                    result=run_result(run))
    for e in events:
        p = pace_in(e.id, e.start_ms, e.end_ms, holds, dashes, battles)
        p.ideal_ms = (routes[e.id] / DASH_PX_PER_S * 1000) if e.id in routes else p.wall_ms
        report.events.append(p)
    if events:
        report.total = pace_in("total", events[0].start_ms, events[-1].end_ms,
                               holds, dashes, battles)
        report.total.ideal_ms = sum(p.ideal_ms for p in report.events)
    if reference:
        report.reference_s = reference.get("reference_s")
        report.reference_holds = reference.get("reference_holds")
        report.from_event = reference.get("from_event")
        starts = [e for e in events if e.id == report.from_event]
        if starts and events:
            report.compared = pace_in("from " + starts[0].id, starts[0].start_ms,
                                      events[-1].end_ms, holds, dashes, battles)
            first = events.index(starts[0])
            report.compared.ideal_ms = sum(p.ideal_ms for p in report.events[first:])
    if report.compared is None:
        report.compared = report.total
    return report


def seconds(ms: float) -> str:
    return f"{ms / 1000:.1f}"


def row(p: Pace) -> str:
    return (f"| {p.name} | {seconds(p.wall_ms)} | {seconds(p.battle_ms)} ({p.battles}) | "
            f"{p.holds} | {seconds(p.moving_ms)} | {seconds(p.stopped_ms)} | "
            f"{'yes' if p.dashes else 'no'} | {seconds(p.ideal_ms) if p.ideal_ms else '-'} |")


def markdown(report: Report) -> str:
    state = report.result or ("ran to its end" if report.complete else "unfinished run")
    out = [f"{report.checkpoint} ({state})", "",
           "| event | wall s | battle s (n) | holds | moving s | stopped s | dash | ideal s |",
           "|---|---|---|---|---|---|---|---|"]
    out += [row(p) for p in report.events]
    if report.total:
        out.append(row(report.total))
    if report.compared and report.compared is not report.total:
        out.append(row(report.compared))
    if report.hand:
        out.append(row(report.hand))
    c = report.compared
    if c and report.reference_s:
        ref_ms = report.reference_s * 1000
        ratio = c.wall_ms / ref_ms
        holds_note = ""
        if report.reference_holds:
            holds_note = f", holds x{c.holds / report.reference_holds:.2f} ({c.holds} vs {report.reference_holds})"
        out += ["", f"{verdict(ratio)} {c.name}: {seconds(c.wall_ms)} s against the hand run's "
                    f"{report.reference_s:.1f} s: x{ratio:.2f} "
                    f"(x{(c.wall_ms - c.battle_ms) / ref_ms:.2f} without battles{holds_note}), "
                    f"target x{TARGET_RATIO:.1f}"]
    if c and c.ideal_ms:
        out += ["", f"{c.name}: x{c.wall_ms / c.ideal_ms:.2f} the ideal {seconds(c.ideal_ms)} s "
                    f"(walks at {DASH_PX_PER_S:.0f} px/s, other events as run)"]
    return "\n".join(out)


def verdict(ratio: float) -> str:
    return "PASS" if ratio <= TARGET_RATIO else "SLOW"


def to_json(report: Report) -> dict:
    def pace(p):
        return None if p is None else {**asdict(p), "stopped_ms": p.stopped_ms}
    return {
        "checkpoint": report.checkpoint,
        "complete": report.complete,
        "result": report.result,
        "events": [pace(p) for p in report.events],
        "total": pace(report.total),
        "compared": pace(report.compared),
        "from_event": report.from_event,
        "reference_s": report.reference_s,
        "hand": pace(report.hand),
        "target_ratio": TARGET_RATIO,
        "verdict": (verdict(report.compared.wall_ms / (report.reference_s * 1000))
                    if report.compared and report.reference_s else None),
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("run_dir", type=Path)
    ap.add_argument("--reference", type=Path, default=DEFAULT_REFERENCE,
                    help="pace_reference.json (default: SV AutoStory's, from the repo root)")
    ap.add_argument("--reference-s", type=float, help="the hand run's seconds, instead of the file")
    ap.add_argument("--from-event", help="with --reference-s: the event the hand run starts at")
    ap.add_argument("--tsv", type=Path, help="a padbridge recording of the hand run")
    ap.add_argument("--window", type=float, nargs=2, metavar=("START_MS", "END_MS"),
                    help="the hand run's stretch in the TSV (default: the reference's window_ms)")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)

    run = args.run_dir
    plan = json.loads((run / "watch_plan.json").read_text(encoding="utf-8"))
    if args.reference_s is not None:
        reference = {"reference_s": args.reference_s, "from_event": args.from_event}
    else:
        reference = load_reference(args.reference, plan.get("checkpoint", ""))
    hand = None
    if args.tsv:
        window = args.window or (reference or {}).get("window_ms")
        if not window:
            print("--tsv needs --window or a reference with window_ms", file=sys.stderr)
            return 2
        with args.tsv.open(encoding="utf-8") as fh:
            hand = tsv_pace(fh, float(window[0]), float(window[1]))
    report = build_report(run, reference, hand)
    print(json.dumps(to_json(report), indent=1) if args.json else markdown(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())

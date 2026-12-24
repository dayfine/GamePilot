#!/usr/bin/env python3
"""Turn a recorded console run into the files a hand drive has: inputs TSV and frames.

A run folder's wire.jsonl logs every command sent to the daemon; its frames are listed with
their times, on the same clock, in frames/index.jsonl. The daemon's own rules
(daemon/src/live_schedule.cpp) say when each command holds the sticks: a batch starts when
it arrives or when the batches before it end, whichever is later, each command holds its
sticks for hold_ms and lets go for cooldown_ms, and a cancel drops everything at once.

Writes OUT.tsv and OUT-frames/, links to the run's frames named by their time in ms, so
score_inputs.py and frame_matches.py read a run like a hand drive. The run is not changed.
"""

import argparse
import json
import os
from typing import Dict, Iterable, Iterator, List, NamedTuple, Tuple

# The method's name comes within this much of a line's start; probe frames, nearly all of the log,
# are skipped without parsing.
HEAD_CHARS = 300
METHODS = ('"method":"submit"', '"method":"cancel"')


class Hold(NamedTuple):
    """Sticks and buttons held from `start` to `end`, ms on the run's clock."""

    start: float
    end: float
    sticks: Tuple[float, float, float, float]
    buttons: str


def input_messages(lines: Iterable[str]) -> Iterator[Tuple[float, str, Dict]]:
    """(time in ms, method, params) of the commands that reach the controller."""
    for line in lines:
        if any(m in line[:HEAD_CHARS] for m in METHODS):
            row = json.loads(line)
            if row.get("dir") == "in":
                yield float(row["t_ms"]), row["msg"]["method"], row["msg"].get("params", {})


def scheduled(batch: Dict, now: float, busy_until: float) -> List[Hold]:
    t = max(now, busy_until, float(batch.get("start_at_t_ms", 0.0)))
    out = []
    for c in batch["commands"]:
        if "wait_ms" in c:
            t += c["wait_ms"]
            continue
        end = t + c.get("hold_ms", 0)
        sticks = (*c.get("left_stick", (0.0, 0.0)), *c.get("right_stick", (0.0, 0.0)))
        out.append(Hold(t, end, sticks, "+".join(c.get("press", []))))
        t = end + c.get("cooldown_ms", 0)
    out.append(Hold(t, t, (0.0, 0.0, 0.0, 0.0), ""))  # marks when the batch is over
    return out


def holds(messages: Iterable[Tuple[float, str, Dict]]) -> List[Hold]:
    """What was really held, in order: a cancel cuts what it interrupts."""
    out: List[Hold] = []
    for now, method, params in messages:
        batch = params
        if method == "cancel":
            out = [h._replace(end=min(h.end, now)) for h in out if h.start < now]
            batch = params.get("then")
            if not batch:
                continue
        out += scheduled(batch, now, out[-1].end if out else 0.0)
    return [h for h in out if h.end > h.start]


def rows(held: List[Hold]) -> List[Tuple[int, Tuple[float, float, float, float], str]]:
    """TSV rows: the state from each time on."""
    out: List[Tuple[int, Tuple[float, float, float, float], str]] = []
    rest = (0.0, 0.0, 0.0, 0.0)
    for k, h in enumerate(held):
        out.append((round(h.start), h.sticks, h.buttons))
        if k + 1 == len(held) or held[k + 1].start > h.end:
            out.append((round(h.end), rest, ""))
    return out


def write_inputs(run: str, path: str) -> Tuple[int, List[Dict]]:
    """Write the run's inputs TSV; the number of its rows, and the run's frames."""
    with open(os.path.join(run, "frames", "index.jsonl"), encoding="utf-8") as fh:
        frames = [json.loads(line) for line in fh]
    with open(os.path.join(run, "wire.jsonl"), encoding="utf-8") as fh:
        table = rows(holds(input_messages(fh)))
    clock_start = round(frames[0]["unix_ms"] - frames[0]["t_ms"])
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(f"# t_ms\tleft_x\tleft_y\tright_x\tright_y\tbuttons (unix start {clock_start})\n")
        for t, sticks, buttons in table:
            fh.write("\t".join([str(t), *(f"{v:.4f}" for v in sticks), buttons]) + "\n")
    return len(table), frames


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--run", required=True, help="run folder with wire.jsonl and frames/index.jsonl")
    p.add_argument("--out", required=True, help="writes OUT.tsv and OUT-frames/")
    args = p.parse_args()
    count, frames = write_inputs(args.run, args.out + ".tsv")
    os.makedirs(args.out + "-frames", exist_ok=True)
    for f in frames:
        link = os.path.join(args.out + "-frames", f"{round(f['t_ms'])}.jpg")
        if not os.path.lexists(link):
            os.symlink(os.path.abspath(os.path.join(args.run, "frames", f["file"])), link)
    print(f"rows={count} frames={len(frames)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

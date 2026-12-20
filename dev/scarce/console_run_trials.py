#!/usr/bin/env python3
"""The trials of one console launch, for the scarce-run gate (.agents/rules/scarce-runs.md).

dev/lib/scarce-run.sh runs this when a launch's command has exited (SCARCE_RESULT_CMD in
dev/scarce-run.conf). It reads the rows the launch added to RESULTS.tsv in the runs folder
(Run_record: time, run, checkpoint, mode, result, at, reason; one row per finished attempt)
and prints one line per trial for the gate's ledger:

    target <TAB> pass|fail|aborted <TAB> step <TAB> measure <TAB> reason

Which rows are the launch's. RESULTS.tsv has no backend column, and emulator runs, the other
console's runs and the hub's runs write to it at the same time, so a row counts only when
both of these hold:

  - its time is between SCARCE_STARTED_EPOCH and SCARCE_ENDED_EPOCH (the row's time is local,
    as Run_record.time writes it);
  - its run folder is one the launch's own output names: every run prints "[Run] <folder>"
    (Daemon_run.finish, Attached_run.start), and the gate keeps the output in SCARCE_LOG. When
    the log names no run folder at all, the row's run.json must say backend switch and a
    start inside the window instead.

Which target a row is a trial of (SCARCE_TARGETS, as dev/scarce/console_run.sh names them):

  PROGRAM/CHECKPOINT            that checkpoint's attempts (modes testing, verification and
                                from-event), one trial each. The checkpoint may be named by
                                its leading part, 05.21 for 05.21-atticus, as the runner allows.
  PROGRAM/CHECKPOINT:preflight  its pre-flight (mode preflight).
  PROGRAM                       a launch with no range: one trial for the whole launch. It
                                fails at CHECKPOINT/step of the first checkpoint whose last
                                attempt failed. One trial, so that the passes of the
                                checkpoints before the failing one do not reset its streak.

A --from-event attempt runs part of a checkpoint. Its failure is the checkpoint's failure at
that step. Its pass is no pass of the checkpoint (the runner never verifies with one either),
so it is recorded on the target PROGRAM/CHECKPOINT:part, which the checkpoint's streak and
acceptance do not read.

step is the row's `at` made stable, because the gate's streak rule compares it exactly. `at`
is "#3 talk_clerk" (the event's place in the plan, then its id) or a name of the runner's
(start, session, save, raised). The place changes whenever an event is added to the plan in
front of it, so it is dropped and the id is kept whole, digits included (station_3_scene and
grind_to_lv40 are ids).

A failed row is `aborted`, which the streak rule skips, when the checkpoint was not tried or
the run was stopped on request: at `daemon` (no daemon came up, so nothing reached the
console), at `stop`, or the reason "stopped by user". A launch that wrote no row is `aborted`
for every target, and so is a target of a range that the series never reached. When the
launch wrote rows but none for a declared target (a launch started through the gate itself,
with targets of another shape), nothing is printed and the gate reads the exit code.

measure is how far the attempt got: the events of the checkpoint that were done (or skipped
by their own flag) in the run folder's watch_plan.json, which the daemon writes from the
runner's progress. Empty when the folder has no such file; the gate then asks for an amend.
For a PROGRAM target it is the checkpoints passed, for a pre-flight 1 or 0.

The runs folder is the runner's: $GAMEPILOT_RUNS, else <home>/.local/share/gamepilot/runs
(Repo_files.data_dir). console_run.sh exports a run's --runs-dir as GAMEPILOT_RUNS.
"""

import json
import os
import re
import sys
import time

PART_MODE = "from-event"
PREFLIGHT_MODE = "preflight"
CHECKPOINT_MODES = ("testing", "verification", PART_MODE)
PART_SUFFIX = ":part"
PREFLIGHT_SUFFIX = ":preflight"
ROW_NAMES = ("time", "run", "checkpoint", "mode", "result", "at", "reason")
RUN_LINE = "[Run] "
RUN_FOLDER_NAME = re.compile(r"^\d{4}-\d{2}-\d{2}-.+-\d+$")
EVENT_PLACE = re.compile(r"^#\d+\s+")
NOT_TRIED_AT = ("daemon", "stop")
STOPPED_REASONS = ("stopped by user", "stopped (gamepilot stop)")
EVENTS_DONE_STATES = ("done", "skipped")
REASON_MAX = 200
MS_PER_S = 1000


def runs_folder(env):
    """Where the runner writes: $GAMEPILOT_RUNS, else under the home folder."""
    if env.get("GAMEPILOT_RUNS"):
        return env["GAMEPILOT_RUNS"]
    home = env.get("HOME") or env.get("USERPROFILE") or "."
    return os.path.join(home, ".local", "share", "gamepilot", "runs")


def read_rows(results_file):
    """RESULTS.tsv's rows, oldest first; a line of another shape is skipped."""
    try:
        with open(results_file, encoding="utf-8", errors="replace") as table:
            lines = table.read().splitlines()
    except OSError:
        return []
    rows = [dict(zip(ROW_NAMES, line.split("\t"))) for line in lines
            if line.count("\t") == len(ROW_NAMES) - 1]
    return [row for row in rows if row["time"] != "time"]


def row_epoch(row):
    """The row's local time as Unix seconds; None when it is no time."""
    try:
        return time.mktime(time.strptime(row["time"], "%Y-%m-%dT%H:%M:%S"))
    except (ValueError, OverflowError):
        return None


def folders_named_in(log_file):
    """The run folders a launch's output names in its "[Run] <folder>[: summary]" lines."""
    try:
        with open(log_file, encoding="utf-8", errors="replace") as log:
            lines = log.read().splitlines()
    except OSError:
        return set()
    named = set()
    for line in lines:
        if line.startswith(RUN_LINE):
            folder = line[len(RUN_LINE):].split(": ", 1)[0].strip().rstrip("/\\")
            name = re.split(r"[/\\]", folder)[-1]
            if RUN_FOLDER_NAME.match(name):
                named.add(name)
    return named


def started_on_console(run_dir, started):
    """Whether run.json says a Switch run that started at or after `started`."""
    try:
        with open(os.path.join(run_dir, "run.json"), encoding="utf-8") as record:
            run = json.load(record)
        return run.get("backend") == "switch" and run.get("started_ms", 0) >= started * MS_PER_S
    except (OSError, ValueError, AttributeError, TypeError):
        return False


def launch_rows(rows, runs_dir, started, ended, named):
    """The rows this launch wrote: in its time window and from its own run folders."""
    mine = []
    for row in rows:
        at = row_epoch(row)
        if at is None or not started <= at <= ended:
            continue
        if named:
            ours = row["run"] in named
        else:
            ours = started_on_console(os.path.join(runs_dir, row["run"]), started)
        if ours:
            mine.append(row)
    return mine


def checkpoint_of(target):
    """A target's checkpoint (None for a whole program) and whether it is a pre-flight."""
    preflight = target.endswith(PREFLIGHT_SUFFIX)
    body = target[: -len(PREFLIGHT_SUFFIX)] if preflight else target
    checkpoint = body.rsplit("/", 1)[1] if "/" in body else None
    return checkpoint, preflight


def target_of(row, targets):
    """The declared target a row is a trial of, or None: the one naming its checkpoint in
    full, else the longest leading part, else the whole program."""
    best, best_length = None, -1
    for target in targets:
        checkpoint, preflight = checkpoint_of(target)
        modes = (PREFLIGHT_MODE,) if preflight else CHECKPOINT_MODES
        if row["mode"] not in modes:
            continue
        if checkpoint is None:
            length = 0
        elif row["checkpoint"] == checkpoint:
            return target
        elif row["checkpoint"].startswith(checkpoint + "-"):
            length = len(checkpoint)
        else:
            continue
        if length > best_length:
            best, best_length = target, length
    return best


def stable_step(at):
    """`at` without the event's place in the plan: "#3 talk_clerk" is talk_clerk."""
    return " ".join(EVENT_PLACE.sub("", at.strip()).split())


def events_done(run_dir):
    """How many of the checkpoint's events the attempt got through, "" when not recorded."""
    try:
        with open(os.path.join(run_dir, "watch_plan.json"), encoding="utf-8") as plan:
            events = json.load(plan)["events"]
        return str(sum(1 for event in events if event.get("state") in EVENTS_DONE_STATES))
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return ""


def clean(text):
    return " ".join(text.split())[:REASON_MAX]


def outcome(row):
    """A row as (result, step, reason): pass, fail at its stable step, or aborted."""
    reason = clean(row["reason"])
    if row["result"] == "pass":
        return "pass", "", reason
    if row["at"].strip() in NOT_TRIED_AT or reason.startswith(STOPPED_REASONS):
        return "aborted", "", clean("%s: %s" % (row["at"].strip(), reason))
    return "fail", stable_step(row["at"]), reason


def checkpoint_trial(row, target, runs_dir):
    """The trial line of one attempt at a checkpoint, or of its pre-flight."""
    result, step, reason = outcome(row)
    if result == "aborted":
        return (target, result, "", "", reason)
    if row["mode"] == PREFLIGHT_MODE:
        return (target, result, step, "1" if result == "pass" else "0", reason)
    if row["mode"] == PART_MODE and result == "pass":
        target += PART_SUFFIX
    return (target, result, step, events_done(os.path.join(runs_dir, row["run"])), reason)


def program_trial(target, rows):
    """The one trial line of a launch with no range: how its series of checkpoints ended."""
    last = {}
    for row in rows:
        last[row["checkpoint"]] = row
    passed = str(sum(1 for row in last.values() if row["result"] == "pass"))
    for checkpoint, row in last.items():
        result, step, reason = outcome(row)
        if result == "aborted":
            return (target, result, "", "", clean("%s: %s" % (checkpoint, reason)))
        if result == "fail":
            return (target, result, "%s/%s" % (checkpoint, step), passed, reason)
    return (target, "pass", "", passed, "")


def trials(env):
    """Every trial line of the launch the environment describes."""
    targets = env.get("SCARCE_TARGETS", "").split()
    try:
        started = int(env["SCARCE_STARTED_EPOCH"])
        ended = int(env["SCARCE_ENDED_EPOCH"])
    except (KeyError, ValueError):
        return [(target, "aborted", "", "", "no launch window: SCARCE_STARTED_EPOCH and "
                 "SCARCE_ENDED_EPOCH are not set") for target in targets]
    runs_dir = runs_folder(env)
    named = folders_named_in(env.get("SCARCE_LOG", ""))
    rows = launch_rows(read_rows(os.path.join(runs_dir, "RESULTS.tsv")), runs_dir, started, ended, named)
    rows = [row for row in rows if row["mode"] in CHECKPOINT_MODES + (PREFLIGHT_MODE,)]
    if not rows:
        why = "the launch wrote no row to RESULTS.tsv (exit %s)" % env.get("SCARCE_EXIT", "?")
        return [(target, "aborted", "", "", why) for target in targets]
    lines, of_program = [], {}
    for row in rows:
        target = target_of(row, targets)
        if target is not None and checkpoint_of(target)[0] is None:
            of_program.setdefault(target, []).append(row)
        elif target is not None:
            lines.append((target, checkpoint_trial(row, target, runs_dir)))
    lines += [(target, program_trial(target, its)) for target, its in of_program.items()]
    if not lines:
        return []
    reached = {target for target, _ in lines}
    not_reached = "not reached: the launch wrote no row for it"
    return [line for _, line in lines] + [
        (target, "aborted", "", "", not_reached) for target in targets if target not in reached]


def main():
    lines = trials(os.environ)
    if not lines:
        print("console_run_trials: the launch's rows are of no declared target: the gate reads "
              "the exit code", file=sys.stderr)
    for line in lines:
        print("\t".join(line))


if __name__ == "__main__":
    main()

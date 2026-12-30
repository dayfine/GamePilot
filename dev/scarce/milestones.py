"""The project's milestone counter for the team report (dev/harness-contract.conf).

It prints the lines the report reads, KEY<TAB>LABEL<TAB>COUNT[<TAB>DETAIL], for the report's
window [REPORT_SINCE_EPOCH, REPORT_UNTIL_EPOCH). DETAIL names the items counted, as many as
COUNT; a count of nothing prints no line. Nothing here is what an agent said it did: every item
is a run folder's name or a gate launch's id, and every rule reads only what a program wrote.

  REPORT_SINCE_EPOCH=... REPORT_UNTIL_EPOCH=... python3 dev/scarce/milestones.py

The whole project (key *), from the rows the runner wrote to RESULTS.tsv:

  checkpoint runs passed  rows of mode testing, verification or from-event that passed;
                          bring-up and preflight rows are not progress. RESULTS.tsv has no
                          backend column, so emulator and console runs both count.
  verification passes     the passes of those rows that accept a checkpoint (mode verification).

Each lane of dev/harness-contract.conf (key lane:<name>). A row is counted by its RESULTS.tsv
time only, and what it counts for comes from its run folder's run.json (program, backend,
options, started_ms, ended_ms, kept_frames). A row whose run.json is missing or unreadable is
left out of every lane line; the * lines still count it.

  lane:frlg-dex           programs frlg.dex_collection, frlg.egg_rng and frlg.link_trade on
                          backend switch. The first four labels are the dex program's.
    shinies caught        rows (testing, verification, from-event) whose run kept a
                          kept-shiny-<species>-summary frame: the program keeps it only when
                          the caught Pokemon's summary shows the shiny star
                          (Summary_shiny_check). A pass with no such frame is no shiny caught.
    shiny attempts        rows that reached a real try at a shiny: a kept shiny frame (summary
                          or encounter), a failure whose code says the timed encounter
                          happened (TRY_CODES below, from the failure codes of Wild_rng,
                          Static_rng and Gift_rng), or watch_counters.json showing attempt 2
                          or later or a phase past the reset (a run that missed three
                          intros, then found no encounter, fails wild_rng_no_encounter). A
                          run that tried several times counts once. Not with shiny=false.
    setup runs            the other rows of the program, pass or fail, that are no catch run
                          or had the option shiny=false. A catch run is one whose
                          watch_plan.json (the events the runner ran, written by the daemon)
                          holds an event named as a catch event is named: the last part of the
                          id (after a fragment call's prefix) of an event whose action is in
                          CATCH_ACTIONS, in the program's plan files or the game's fragments
                          on this checkout ("catch", "claim", ...). Matched by name because
                          the dex series runs plans written for the run (47-switch-gastly),
                          not only the checked-in ones. A catch run that failed before its try
                          (a missed fly, a short walk) is neither an attempt nor setup.
    console minutes       every row of the three programs, preflight too: ended_ms -
                          started_ms, rounded to whole minutes run by run so that a window is
                          the sum of its halves. No DETAIL.
    shiny eggs picked up  frlg.egg_rng rows whose run kept a kept-shiny-<species>-summary
                          frame (the pickup checks the hatchling's summary as a catch does).
    egg seed checks       frlg.egg_rng rows whose last watch counters show a counter named
                          "... off by": the run read the seed it hit against its target
                          (held or pickup). A run that checked several times counts once.
                          The program's other rows count under setup runs.
    trades done           frlg.link_trade rows: one for each "trade_done" barrier both
                          consoles reached, from the run's coord.jsonl (the coordinator
                          releases it only when both sides finished the trade). DETAIL names
                          them <run>#1, <run>#2, ... A run that failed later keeps its
                          trades.
  lane:frlg-leafgreen     program frlg.autostory on backend switch with the option
    checkpoint runs passed  game=leafgreen: passed rows of mode testing, verification or
                          from-event. A run with no game option is not counted (nothing it
                          wrote says which game it played).
  lane:sv-autostory       program sv.autostory.
    checkpoint runs passed  passed rows of mode testing, verification or from-event.
    verification passes   passed rows of mode verification.
    checkpoints verified  a checkpoint's third verification pass in a row for one game (the
                          option game), counted at that row's time; a failed verification
                          run starts the count again, testing runs do not. DETAIL names them
                          <checkpoint>@<game>. Earlier rows are read for the count so far.
    new furthest steps    a run that got further into its checkpoint, for its game, than any
                          row before it that ran the same events: a pass, or a failure at a
                          later event of the run's own watch_plan.json than every earlier
                          row's failing step. A plan whose events changed starts again, and
                          a first run counts unless it failed at the first event. DETAIL names them
                          <checkpoint>@<game>:<step> (step "pass" for a pass). This is the
                          graded progress of a checkpoint that does not pass yet.
    baseline runs         from the scarce-run gate's ledger (SCARCE_LEDGER in
    recording runs        dev/scarce-run.conf): launches of kind baseline or recording on a
                          target sv.autostory or sv.autostory/..., counted by the time of
                          their open line, each launch once. A launch the gate refused at once
                          (its close note starts "refused:") is left out.

The runs folder is the runner's: $GAMEPILOT_RUNS, else <home>/.local/share/gamepilot/runs.
"""

import calendar
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import console_run_trials  # noqa: E402

PROJECT_KEY = "*"
RUNS_PASSED = "checkpoint runs passed"
VERIFICATION_PASSES = "verification passes"
VERIFICATION_MODE = "verification"
PREFLIGHT_MODE = "preflight"
PASS = "pass"
SWITCH = "switch"

DEX_LANE = "lane:frlg-dex"
LEAFGREEN_LANE = "lane:frlg-leafgreen"
SV_LANE = "lane:sv-autostory"
SHINIES_CAUGHT = "shinies caught"
SHINY_ATTEMPTS = "shiny attempts"
SETUP_RUNS = "setup runs"
CONSOLE_MINUTES = "console minutes"
SHINY_EGGS = "shiny eggs picked up"
EGG_SEED_CHECKS = "egg seed checks"
TRADES_DONE = "trades done"
CHECKPOINTS_VERIFIED = "checkpoints verified"
FURTHEST_STEPS = "new furthest steps"
BASELINE_RUNS = "baseline runs"
RECORDING_RUNS = "recording runs"

DEX_PROGRAM = "frlg.dex_collection"
EGG_PROGRAM = "frlg.egg_rng"
TRADE_PROGRAM = "frlg.link_trade"
FRLG_STORY_PROGRAM = "frlg.autostory"
SV_PROGRAM = "sv.autostory"
LEAFGREEN = "leafgreen"
# Where the dex program's plans and the game's fragments are (program registry's checkpoints
# folder; Plan_file.fragments_asset).
DEX_PLANS = os.path.join(REPO, "src", "games", "pokemon", "frlg", "programs", "dex", "collection", "plans")
FRLG_FRAGMENTS = os.path.join(REPO, "src", "games", "pokemon", "frlg", "fragments", "fragments.json")
PLAN_SUFFIX = ".plan.json"
GAME_ACTION = "game_action"
# The plan actions whose pass is a shiny caught or claimed (with the option shiny=true).
CATCH_ACTIONS = ("wild_rng", "static_rng", "gift_rng")
# Failure codes that come after the timed encounter (or claim) happened: Wild_rng.failure_code
# and Static_rng.failure_code (not_shiny, not_shiny_intro, shiny_lost, catch_paused, and
# Capture.end_name of a battle that started), Gift_rng.failure_code (not_shiny), and
# Pokemon_engine.needs_takeover_code (a shiny left for a person). Not a try: no_encounter,
# no_target, party_full, claim_failed and the reset or walk failures before the encounter.
TRY_ENDS = ("not_shiny", "not_shiny_intro", "shiny_lost", "catch_paused", "out_of_balls",
            "player_fainted", "failed", "out_of_encounters")
TRY_CODES = frozenset(["%s_rng_%s" % (kind, end) for kind in ("wild", "static") for end in TRY_ENDS]
                      + ["gift_rng_not_shiny", "needs_takeover"])
SHINY_FRAME = re.compile(r"^kept-shiny-.+-(summary|encounter)-\d+\.png$")
SUMMARY = "summary"
# Wild_rng.watch_counters, the last the run showed: "attempt" n/total and "phase". Its loop
# starts attempt n+1 only after a miss (Wild_rng.is_miss), and every phase after "reset" comes
# after the encounter was found.
TRY_PHASES = ("encounter", "catch", "summary", "shiny")
ATTEMPT_COUNTER = re.compile(r"^(\d+)/\d+$")

SCARCE_CONF = os.path.join(REPO, "dev", "scarce-run.conf")
LEDGER_TIME = "%Y-%m-%dT%H:%M:%SZ"
LEDGER_KINDS = {"baseline": BASELINE_RUNS, "recording": RECORDING_RUNS}
REFUSED_NOTE = "refused:"
LEDGER_COLUMNS = 15  # time event id resource target kind result at measure cwd session question prediction change note
MS_PER_MINUTE = 60000
SEED_CHECK_COUNTER = " off by"  # Egg_rng's "held off by" and "pickup off by" counters
TRADE_DONE_PHASE = "trade_done"
BARRIER_RELEASE = "barrier_release"
VERIFIED_AFTER = 3  # console passes in a row that accept a checkpoint (AGENTS.md)
PASS_STEP = "pass"


def in_window(when, since, until):
    return when is not None and since <= when < until


def project_counts(rows):
    """[(label, [run, ...])] for the passed checkpoint rows of the window."""
    passed, verified = [], []
    for row in rows:
        if row["result"] != PASS or row["mode"] not in console_run_trials.CHECKPOINT_MODES:
            continue
        passed.append(row["run"])
        if row["mode"] == VERIFICATION_MODE:
            verified.append(row["run"])
    return [(RUNS_PASSED, passed), (VERIFICATION_PASSES, verified)]


def read_run(runs_dir, run):
    """The run folder's run.json as a dict, None when it is missing or no JSON object."""
    try:
        with open(os.path.join(runs_dir, run, "run.json"), encoding="utf-8") as record:
            found = json.load(record)
    except (OSError, ValueError):
        return None
    return found if isinstance(found, dict) else None


def options_of(record):
    options = record.get("options")
    return options if isinstance(options, dict) else {}


def failure_code(reason):
    """A failed row's code: its reason up to the first colon ("wild_rng_no_encounter: ...")."""
    return reason.split(":", 1)[0].strip()


def shiny_frames(record):
    """The moments (summary, encounter) of the shiny frames the run kept."""
    frames = record.get("kept_frames")
    if not isinstance(frames, list):
        return set()
    return {SHINY_FRAME.match(frame).group(1) for frame in frames
            if isinstance(frame, str) and SHINY_FRAME.match(frame)}


def catch_event_ids(value, found):
    """Adds to `found` the ids (last part, after the call's prefix) of the catch events."""
    if isinstance(value, list):
        for item in value:
            catch_event_ids(item, found)
    elif isinstance(value, dict):
        if value.get("kind") == GAME_ACTION and value.get("action") in CATCH_ACTIONS:
            found.add(str(value.get("id", "")).rsplit(".", 1)[-1])
        for item in value.values():
            catch_event_ids(item, found)
    return found


def read_json(path):
    try:
        with open(path, encoding="utf-8") as source:
            return json.load(source)
    except (OSError, ValueError):
        return None


class CatchEvents:
    """Tells a catch run: its watch_plan.json holds an event named as a catch event is named
    in the dex program's plans or the game's fragments. Those files are read once, on first
    use."""

    def __init__(self, plans_dir, fragments_file):
        self.plans_dir, self.fragments_file, self.ids = plans_dir, fragments_file, None

    def names(self):
        if self.ids is None:
            found = catch_event_ids(read_json(self.fragments_file), set())
            try:
                plans = sorted(os.listdir(self.plans_dir))
            except OSError:
                plans = []
            for plan in plans:
                if plan.endswith(PLAN_SUFFIX):
                    catch_event_ids(read_json(os.path.join(self.plans_dir, plan)), found)
            self.ids = found - {""}
        return self.ids

    def in_run(self, run_dir):
        plan = read_json(os.path.join(run_dir, "watch_plan.json"))
        events = plan.get("events") if isinstance(plan, dict) else None
        if not isinstance(events, list):
            return False
        return any(isinstance(event, dict) and
                   str(event.get("id", "")).rsplit(".", 1)[-1] in self.names() for event in events)


def counters_show_try(run_dir):
    """Whether the run's last watch counters show a try: attempt 2 or later, or a phase past
    the reset."""
    shown = read_json(os.path.join(run_dir, "watch_counters.json"))
    items = shown.get("items") if isinstance(shown, dict) else None
    values = {item.get("label"): str(item.get("value")) for item in items or [] if isinstance(item, dict)}
    attempt = ATTEMPT_COUNTER.match(values.get("attempt", ""))
    return bool(attempt and (int(attempt.group(1)) >= 2 or values.get("phase") in TRY_PHASES))


def run_minutes(record):
    started, ended = record.get("started_ms"), record.get("ended_ms")
    if not isinstance(started, int) or not isinstance(ended, int) or ended < started:
        return 0
    return int((ended - started) / MS_PER_MINUTE + 0.5)


def dex_row(row, record, run_dir, catch, counts):
    """Adds one dex row on the console to the lane's counts."""
    counts[CONSOLE_MINUTES] += run_minutes(record)
    if row["mode"] not in console_run_trials.CHECKPOINT_MODES:
        return
    frames = shiny_frames(record)
    shiny_off = options_of(record).get("shiny") == "false"
    tried = bool(frames) or not shiny_off and (
        (row["result"] != PASS and failure_code(row["reason"]) in TRY_CODES) or counters_show_try(run_dir))
    if SUMMARY in frames:
        counts[SHINIES_CAUGHT].append(row["run"])
    if tried:
        counts[SHINY_ATTEMPTS].append(row["run"])
    elif shiny_off or not catch.in_run(run_dir):
        counts[SETUP_RUNS].append(row["run"])


def watch_counter_labels(run_dir):
    shown = read_json(os.path.join(run_dir, "watch_counters.json"))
    items = shown.get("items") if isinstance(shown, dict) else None
    return [str(item.get("label")) for item in items or [] if isinstance(item, dict)]


def egg_row(row, record, run_dir, counts):
    """Adds one egg row on the console to the lane's counts."""
    counts[CONSOLE_MINUTES] += run_minutes(record)
    if row["mode"] not in console_run_trials.CHECKPOINT_MODES:
        return
    if SUMMARY in shiny_frames(record):
        counts[SHINY_EGGS].append(row["run"])
    if any(label.endswith(SEED_CHECK_COUNTER) for label in watch_counter_labels(run_dir)):
        counts[EGG_SEED_CHECKS].append(row["run"])
    else:
        counts[SETUP_RUNS].append(row["run"])


def trades_done(run_dir):
    """How many trades both consoles finished, from the coordinator's coord.jsonl."""
    try:
        with open(os.path.join(run_dir, "coord.jsonl"), encoding="utf-8", errors="replace") as log:
            entries = log.read().splitlines()
    except OSError:
        return 0
    done = 0
    for entry in entries:
        try:
            event = json.loads(entry)
        except ValueError:
            continue
        if isinstance(event, dict) and event.get("kind") == BARRIER_RELEASE and event.get("phase") == TRADE_DONE_PHASE:
            done += 1
    return done


def trade_row(row, record, run_dir, counts):
    counts[CONSOLE_MINUTES] += run_minutes(record)
    if row["mode"] in console_run_trials.CHECKPOINT_MODES:
        counts[TRADES_DONE] += ["%s#%d" % (row["run"], n + 1) for n in range(trades_done(run_dir))]


def step_rank(row, run_dir):
    """(the run's event ids, how far it got): the number of its events for a pass, the place
    of its failing step among them for a failure; None when the run's events do not say."""
    plan = read_json(os.path.join(run_dir, "watch_plan.json"))
    events = plan.get("events") if isinstance(plan, dict) else None
    if not isinstance(events, list):
        return None
    ids = [str(event.get("id", "")) for event in events if isinstance(event, dict)]
    if row["result"] == PASS:
        return tuple(ids), len(ids)
    return (tuple(ids), ids.index(row["at"])) if row["at"] in ids else None


def sv_progress(all_rows, runs_dir, since, until):
    """{label: [name, ...]} of the SV checkpoints verified and the new furthest steps in the
    window. Reads every earlier row of the window's checkpoints for the count so far."""
    wanted = {row["checkpoint"] for row in all_rows
              if in_window(console_run_trials.row_epoch(row), since, until)}
    streak, best, verified, further = {}, {}, [], []
    for row in all_rows:
        if row["checkpoint"] not in wanted or row["mode"] not in console_run_trials.CHECKPOINT_MODES:
            continue
        record = read_run(runs_dir, row["run"])
        if record is None or record.get("program") != SV_PROGRAM:
            continue
        key = (row["checkpoint"], str(options_of(record).get("game", "")))
        name = "%s@%s" % key
        now = in_window(console_run_trials.row_epoch(row), since, until)
        if row["mode"] == VERIFICATION_MODE:
            streak[key] = streak.get(key, 0) + 1 if row["result"] == PASS else 0
            if streak[key] == VERIFIED_AFTER and now:
                verified.append(name)
        ranked = step_rank(row, os.path.join(runs_dir, row["run"]))
        if ranked is not None and ranked[1] > best.get(key + (ranked[0],), 0):
            best[key + (ranked[0],)] = ranked[1]
            if now:
                further.append("%s:%s" % (name, PASS_STEP if row["result"] == PASS else row["at"]))
    return {CHECKPOINTS_VERIFIED: verified, FURTHEST_STEPS: further}


def lane_counts(rows, runs_dir, catch):
    """{lane key: {label: [run, ...] or minutes}} for the window's rows."""
    dex = {SHINIES_CAUGHT: [], SHINY_ATTEMPTS: [], SETUP_RUNS: [], CONSOLE_MINUTES: 0,
           SHINY_EGGS: [], EGG_SEED_CHECKS: [], TRADES_DONE: []}
    leafgreen, sv = {RUNS_PASSED: []}, {RUNS_PASSED: [], VERIFICATION_PASSES: []}
    for row in rows:
        if row["mode"] not in console_run_trials.CHECKPOINT_MODES + (PREFLIGHT_MODE,):
            continue
        record = read_run(runs_dir, row["run"])
        if record is None:
            continue
        program, passed = record.get("program"), row["result"] == PASS
        checkpoint_pass = passed and row["mode"] in console_run_trials.CHECKPOINT_MODES
        if program == DEX_PROGRAM and record.get("backend") == SWITCH:
            dex_row(row, record, os.path.join(runs_dir, row["run"]), catch, dex)
        elif program == EGG_PROGRAM and record.get("backend") == SWITCH:
            egg_row(row, record, os.path.join(runs_dir, row["run"]), dex)
        elif program == TRADE_PROGRAM and record.get("backend") == SWITCH:
            trade_row(row, record, os.path.join(runs_dir, row["run"]), dex)
        elif program == FRLG_STORY_PROGRAM and record.get("backend") == SWITCH:
            if checkpoint_pass and options_of(record).get("game") == LEAFGREEN:
                leafgreen[RUNS_PASSED].append(row["run"])
        elif program == SV_PROGRAM and checkpoint_pass:
            sv[RUNS_PASSED].append(row["run"])
            if row["mode"] == VERIFICATION_MODE:
                sv[VERIFICATION_PASSES].append(row["run"])
    return {DEX_LANE: dex, LEAFGREEN_LANE: leafgreen, SV_LANE: sv}


def ledger_path(env):
    """SCARCE_LEDGER as dev/scarce-run.conf sets it, read by sourcing the file; None if not."""
    script = 'SCARCE_REPO_ROOT=$1; . "$2" && printf %s "$SCARCE_LEDGER"'
    try:
        done = subprocess.run(["sh", "-c", script, "sh", REPO, SCARCE_CONF], env=dict(env),
                              capture_output=True, text=True, timeout=5, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    return done.stdout if done.returncode == 0 and done.stdout else None


def ledger_epoch(text):
    try:
        return calendar.timegm(time.strptime(text, LEDGER_TIME))
    except (ValueError, OverflowError):
        return None


def is_sv_target(target):
    return target == SV_PROGRAM or target.startswith(SV_PROGRAM + "/")


def ledger_counts(ledger_file, since, until):
    """{label: [launch id, ...]} of the SV launches of kind baseline or recording in the window."""
    try:
        with open(ledger_file, encoding="utf-8", errors="replace") as ledger:
            entries = ledger.read().splitlines()
    except (OSError, TypeError):
        return {}
    opened, refused = {}, set()
    for line in entries:
        cells = line.split("\t")
        if len(cells) < LEDGER_COLUMNS:
            continue
        when, event, launch, target, kind, note = cells[0], cells[1], cells[2], cells[4], cells[5], cells[14]
        if event == "close" and note.startswith(REFUSED_NOTE):
            refused.add(launch)
        elif event == "open" and launch and kind in LEDGER_KINDS and is_sv_target(target):
            if launch not in opened:
                opened[launch] = (ledger_epoch(when), LEDGER_KINDS[kind])
    counts = {}
    for launch, (when, label) in opened.items():
        if launch not in refused and in_window(when, since, until):
            counts.setdefault(label, []).append(launch)
    return counts


def lines(counts, key=PROJECT_KEY):
    return ["%s\t%s\t%d\t%s" % (key, label, len(runs), ",".join(runs)) for label, runs in counts if runs]


def lane_lines(lanes):
    """The lane lines, in a fixed order: lists with their DETAIL, minutes without."""
    out = []
    for key, labels in lanes.items():
        for label, value in labels.items():
            if isinstance(value, int):
                if value:
                    out.append("%s\t%s\t%d" % (key, label, value))
            else:
                out += lines([(label, value)], key)
    return out


def main(env):
    try:
        since, until = int(env["REPORT_SINCE_EPOCH"]), int(env["REPORT_UNTIL_EPOCH"])
    except (KeyError, ValueError):
        print("milestones.py: REPORT_SINCE_EPOCH and REPORT_UNTIL_EPOCH must be whole numbers", file=sys.stderr)
        return 4
    runs_dir = console_run_trials.runs_folder(env)
    all_rows = console_run_trials.read_rows(os.path.join(runs_dir, "RESULTS.tsv"))
    rows = [row for row in all_rows if in_window(console_run_trials.row_epoch(row), since, until)]
    lanes = lane_counts(rows, runs_dir, CatchEvents(DEX_PLANS, FRLG_FRAGMENTS))
    lanes[SV_LANE].update(sv_progress(all_rows, runs_dir, since, until))
    sv_launches = ledger_counts(ledger_path(env), since, until) if since < until else {}
    for label in (BASELINE_RUNS, RECORDING_RUNS):
        lanes[SV_LANE][label] = sv_launches.get(label, [])
    for line in lines(project_counts(rows)) + lane_lines(lanes):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(os.environ))

"""milestones.py on a made-up results table, run folders and gate ledger. Every row and name
here is invented.

  python3 -m unittest dev/scarce/test_milestones.py
"""

import json
import os
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import milestones  # noqa: E402

START = 1_800_000_000
HEADER = "time\trun\tcheckpoint\tmode\tresult\tat\treason\n"


def local(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(epoch))


def row(ago, run, mode, result):
    return "%s\t%s\tmade-up\t%s\t%s\t\t\n" % (local(START + ago), run, mode, result)


TABLE = HEADER + "".join([
    row(10, "run-a", "testing", "pass"),
    row(20, "run-b", "testing", "fail"),
    row(30, "run-c", "verification", "pass"),
    row(40, "run-d", "bring-up", "pass"),
    row(50, "run-e", "preflight", "pass"),
    row(60, "run-f", "from-event", "pass"),
    "not a row\n",
    row(700, "run-g", "verification", "pass"),
])


class CounterCase(unittest.TestCase):
    """A runs folder holding TABLE and an empty state folder for the gate's ledger."""

    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.state = tempfile.TemporaryDirectory()
        with open(os.path.join(self.folder.name, "RESULTS.tsv"), "w", encoding="utf-8") as table:
            table.write(TABLE)

    def tearDown(self):
        self.folder.cleanup()
        self.state.cleanup()

    def run_counter(self, since, until):
        env = dict(os.environ, GAMEPILOT_RUNS=self.folder.name, XDG_STATE_HOME=self.state.name,
                   REPORT_SINCE_EPOCH=str(since), REPORT_UNTIL_EPOCH=str(until))
        done = subprocess.run([sys.executable, os.path.join(HERE, "milestones.py")], env=env,
                              capture_output=True, text=True, check=False)
        return done.returncode, done.stdout.splitlines()


class Milestones(CounterCase):
    def test_counts_passed_checkpoint_rows_in_the_window(self):
        code, out = self.run_counter(START, START + 600)
        self.assertEqual(code, 0)
        self.assertEqual(out, ["*\tcheckpoint runs passed\t3\trun-a,run-c,run-f",
                               "*\tverification passes\t1\trun-c"])

    def test_the_window_is_half_open_and_sums_over_its_halves(self):
        whole = self.run_counter(START, START + 800)[1]
        first = self.run_counter(START, START + 30)[1]
        second = self.run_counter(START + 30, START + 800)[1]
        self.assertEqual(first, ["*\tcheckpoint runs passed\t1\trun-a"])
        self.assertEqual(second, ["*\tcheckpoint runs passed\t3\trun-c,run-f,run-g",
                                  "*\tverification passes\t2\trun-c,run-g"])
        self.assertEqual(whole[0].split("\t")[2], "4")

    def test_a_window_of_no_time_and_a_missing_table_count_nothing(self):
        self.assertEqual(self.run_counter(START + 10, START + 10), (0, []))
        os.remove(os.path.join(self.folder.name, "RESULTS.tsv"))
        self.assertEqual(self.run_counter(START, START + 800), (0, []))

    def test_a_window_that_is_no_number_is_a_usage_error(self):
        env = dict(os.environ, REPORT_SINCE_EPOCH="soon", REPORT_UNTIL_EPOCH="1")
        done = subprocess.run([sys.executable, os.path.join(HERE, "milestones.py")], env=env,
                              capture_output=True, text=True, check=False)
        self.assertEqual(done.returncode, 4)



def utc(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(epoch))


def lane_row(ago, run, checkpoint, mode, result, at="", reason=""):
    return "%s\t%s\t%s\t%s\t%s\t%s\t%s\n" % (local(START + ago), run, checkpoint, mode, result, at, reason)


DEX = {"program": "frlg.dex_collection", "backend": "switch", "options": {"shiny": "true"}}
# "catch" is how the game's fragments name their wild_rng event (src/games/pokemon/frlg/fragments).
CATCH_PLAN = ["made-up.fly", "made-up.save_before", "made-up.catch", "made-up.to_pc"]
SETUP_PLAN = ["made-up.fly", "made-up.deposit"]
NOT_SHINY = "wild_rng_not_shiny_intro: Wild RNG: battle intro was not shiny; skipped catch."
NO_ENCOUNTER = "wild_rng_no_encounter: Wild RNG: the capture ended no_encounter."
SHINY_FRAMES = ["kept-shiny-madeup-encounter-1.png", "kept-shiny-madeup-summary-1.png"]

# (row, run.json fields beside DEX's or None for no run.json, watch plan, watch counters)
LANE_RUNS = [
    (lane_row(10, "dex-shiny", "c1", "testing", "pass"),
     dict(DEX, started_ms=0, ended_ms=600_000, kept_frames=SHINY_FRAMES), CATCH_PLAN, None),
    (lane_row(20, "dex-intro", "c1", "testing", "fail", "#3 made-up.catch", NOT_SHINY),
     dict(DEX, started_ms=0, ended_ms=90_000), CATCH_PLAN, None),
    (lane_row(30, "dex-tried-then-none", "c1", "testing", "fail", "#3 made-up.catch", NO_ENCOUNTER),
     dict(DEX, started_ms=0, ended_ms=29_000), CATCH_PLAN, ("3/8", "reset")),
    (lane_row(40, "dex-none", "c1", "testing", "fail", "#3 made-up.catch", NO_ENCOUNTER),
     dict(DEX), CATCH_PLAN, ("1/8", "reset")),
    (lane_row(50, "dex-fly", "c1", "testing", "fail", "#1 made-up.fly", "fly_unavailable: made up"),
     dict(DEX), CATCH_PLAN, None),
    (lane_row(60, "dex-store", "c2", "testing", "pass"), dict(DEX), SETUP_PLAN, None),
    (lane_row(70, "dex-not-shiny", "c1", "testing", "pass"),
     dict(DEX, options={"shiny": "false"}), CATCH_PLAN, None),
    (lane_row(80, "dex-preflight", "c1", "preflight", "pass"),
     dict(DEX, started_ms=0, ended_ms=120_000), None, None),
    (lane_row(90, "dex-emulator", "c1", "testing", "pass"),
     dict(DEX, backend="mgba", kept_frames=SHINY_FRAMES), CATCH_PLAN, None),
    (lane_row(100, "dex-no-record", "c2", "testing", "pass"), None, None, None),
    (lane_row(110, "leaf-pass", "01.01-made-up", "testing", "pass"),
     {"program": "frlg.autostory", "backend": "switch", "options": {"game": "leafgreen"}}, None, None),
    (lane_row(120, "fire-pass", "01.01-made-up", "testing", "pass"),
     {"program": "frlg.autostory", "backend": "switch", "options": {"game": "firered"}}, None, None),
    (lane_row(130, "unknown-game-pass", "01.01-made-up", "testing", "pass"),
     {"program": "frlg.autostory", "backend": "switch", "options": {}}, None, None),
    (lane_row(140, "sv-verified", "20.01-made-up", "verification", "pass"),
     {"program": "sv.autostory", "backend": "switch"}, None, None),
    (lane_row(150, "sv-tested", "20.01-made-up", "testing", "pass"),
     {"program": "sv.autostory", "backend": "switch"}, None, None),
]

LEDGER_HEADER = "time\tevent\tid\tresource\ttarget\tkind\tresult\tat\tmeasure\tcwd\tsession\tquestion\t" \
    "prediction\tchange\tnote\n"


def ledger_line(ago, event, launch, target="", kind="", note=""):
    cells = [utc(START + ago), event, launch, "made-up-console" if event == "open" else "", target, kind,
             "", "", "", "", "", "", "", "", note]
    return "\t".join(cells) + "\n"


LEDGER = LEDGER_HEADER + "".join([
    ledger_line(15, "open", "launch-base", "sv.autostory/20.01-made-up", "baseline"),
    ledger_line(15, "open", "launch-base", "sv.autostory/20.02-made-up", "baseline"),
    ledger_line(25, "close", "launch-base", note="exit=0"),
    ledger_line(35, "open", "launch-rec", "sv.autostory", "recording"),
    ledger_line(45, "open", "launch-probe", "sv.autostory/20.01-made-up", "probe"),
    ledger_line(55, "open", "launch-frlg", "frlg.dex_collection/c1", "recording"),
    ledger_line(65, "open", "launch-refused", "sv.autostory/20.01-made-up", "baseline"),
    ledger_line(65, "close", "launch-refused", note="refused: launch launch-base opened first"),
    ledger_line(900, "open", "launch-late", "sv.autostory/20.01-made-up", "recording"),
])


def parsed(out):
    """{(key, label): (count, detail items)} of the counter's lines."""
    found = {}
    for line in out:
        cells = line.split("\t")
        detail = cells[3].split(",") if len(cells) > 3 and cells[3] else []
        found[(cells[0], cells[1])] = (int(cells[2]), detail)
    return found


class LaneMilestones(CounterCase):
    def setUp(self):
        super().setUp()
        with open(os.path.join(self.folder.name, "RESULTS.tsv"), "w", encoding="utf-8") as table:
            table.write(HEADER + "".join(entry[0] for entry in LANE_RUNS))
        for row_text, record, plan, counters in LANE_RUNS:
            run_dir = os.path.join(self.folder.name, row_text.split("\t")[1])
            os.makedirs(run_dir)
            if record is not None:
                self.write_json(run_dir, "run.json", record)
            if plan is not None:
                self.write_json(run_dir, "watch_plan.json", {"events": [{"id": event} for event in plan]})
            if counters is not None:
                items = [{"label": "attempt", "value": counters[0]}, {"label": "phase", "value": counters[1]}]
                self.write_json(run_dir, "watch_counters.json", {"items": items})
        ledger_dir = os.path.join(self.state.name, "agent-harness", "GamePilot")
        os.makedirs(ledger_dir)
        with open(os.path.join(ledger_dir, "scarce-runs.tsv"), "w", encoding="utf-8") as ledger:
            ledger.write(LEDGER)

    @staticmethod
    def write_json(run_dir, name, value):
        with open(os.path.join(run_dir, name), "w", encoding="utf-8") as out:
            json.dump(value, out)

    def test_counts_each_lane_from_its_runs_records_and_the_ledger(self):
        code, out = self.run_counter(START, START + 600)
        self.assertEqual(code, 0)
        found = parsed(out)
        self.assertEqual(found[("lane:frlg-dex", "shinies caught")], (1, ["dex-shiny"]))
        self.assertEqual(found[("lane:frlg-dex", "shiny attempts")],
                         (3, ["dex-shiny", "dex-intro", "dex-tried-then-none"]))
        self.assertEqual(found[("lane:frlg-dex", "setup runs")], (2, ["dex-store", "dex-not-shiny"]))
        # 10 min + 1.5 min (rounds up) + 29 s (rounds down) + 2 min of preflight; no time for
        # runs whose record has none.
        self.assertEqual(found[("lane:frlg-dex", "console minutes")], (14, []))
        self.assertEqual(found[("lane:frlg-leafgreen", "checkpoint runs passed")], (1, ["leaf-pass"]))
        self.assertEqual(found[("lane:sv-autostory", "verification passes")], (1, ["sv-verified"]))
        self.assertEqual(found[("lane:sv-autostory", "baseline runs")], (1, ["launch-base"]))
        self.assertEqual(found[("lane:sv-autostory", "recording runs")], (1, ["launch-rec"]))
        self.assertIn("dex-no-record", found[("*", "checkpoint runs passed")][1])

    def test_the_contract_rules_hold_for_every_line(self):
        whole = parsed(self.run_counter(START, START + 1000)[1])
        self.assertEqual(whole, parsed(self.run_counter(START, START + 1000)[1]))
        for cut in (10, 30, 45, 65, 100, 135):
            first = parsed(self.run_counter(START, START + cut)[1])
            second = parsed(self.run_counter(START + cut, START + 1000)[1])
            for key, (number, detail) in whole.items():
                halves = first.get(key, (0, [])), second.get(key, (0, []))
                self.assertEqual(number, halves[0][0] + halves[1][0], (cut, key))
                self.assertEqual(detail, halves[0][1] + halves[1][1], (cut, key))
        for key, (number, detail) in whole.items():
            if key[1] != "console minutes":
                self.assertEqual(number, len(detail), key)
        self.assertEqual(self.run_counter(START + 50, START + 50), (0, []))

    def test_an_unreadable_record_is_left_out_of_the_lanes(self):
        with open(os.path.join(self.folder.name, "dex-shiny", "run.json"), "w", encoding="utf-8") as bad:
            bad.write("{not json")
        with open(os.path.join(self.folder.name, "dex-store", "run.json"), "w", encoding="utf-8") as bad:
            bad.write("[]")
        code, out = self.run_counter(START, START + 600)
        self.assertEqual(code, 0)
        found = parsed(out)
        self.assertNotIn(("lane:frlg-dex", "shinies caught"), found)
        self.assertEqual(found[("lane:frlg-dex", "setup runs")], (1, ["dex-not-shiny"]))
        self.assertEqual(found[("*", "checkpoint runs passed")][0], 10)

EGG = {"program": "frlg.egg_rng", "backend": "switch", "started_ms": 0, "ended_ms": 60_000}
TRADE = {"program": "frlg.link_trade", "backend": "switch", "started_ms": 0, "ended_ms": 120_000}
SV = {"program": "sv.autostory", "backend": "switch", "options": {"game": "violet"}}
WALK = ["start", "leg_1", "leg_2", "talk"]
SHINY_EGG = ["kept-shiny-madeup-summary-1.png"]


def release(phase):
    return json.dumps({"kind": "barrier_release", "phase": phase, "slots": ["left", "right"]})


# (row, run.json, event ids or None, counter labels or None, coord.jsonl lines or None)
MORE_RUNS = [
    (lane_row(10, "egg-in", "e0", "testing", "pass"), EGG, None, None, None),
    (lane_row(20, "egg-held", "e2", "testing", "fail", "held"), EGG, None, ["phase", "held off by"], None),
    (lane_row(30, "egg-shiny", "e3", "testing", "pass"), dict(EGG, kept_frames=SHINY_EGG), None,
     ["pickup off by"], None),
    (lane_row(40, "trade-two", "t", "testing", "fail", "stand_up"), TRADE, None, None,
     [release("seated"), release("trade_done"), "not json", release("trade_done"),
      json.dumps({"kind": "barrier_arrive", "phase": "trade_done"})]),
    (lane_row(50, "trade-none", "t", "testing", "pass"), TRADE, None, None, None),
    (lane_row(100, "sv-leg-1", "20.01-made-up", "testing", "fail", "leg_1"), SV, WALK, None, None),
    (lane_row(110, "sv-start", "20.01-made-up", "testing", "fail", "start"), SV, WALK, None, None),
    (lane_row(120, "sv-leg-2", "20.01-made-up", "testing", "fail", "leg_2"), SV, WALK, None, None),
    (lane_row(130, "sv-leg-1-again", "20.01-made-up", "testing", "fail", "leg_1"), SV, WALK, None, None),
    (lane_row(140, "sv-other-game", "20.01-made-up", "testing", "fail", "leg_1"),
     dict(SV, options={"game": "scarlet"}), WALK, None, None),
    (lane_row(150, "sv-new-plan", "20.01-made-up", "testing", "fail", "leg_1"), SV, WALK + ["end"], None, None),
    (lane_row(160, "sv-pass", "20.01-made-up", "testing", "pass"), SV, WALK, None, None),
    (lane_row(200, "sv-v1", "20.01-made-up", "verification", "pass"), SV, WALK, None, None),
    (lane_row(210, "sv-v2", "20.01-made-up", "verification", "fail", "leg_2"), SV, WALK, None, None),
    (lane_row(220, "sv-v3", "20.01-made-up", "verification", "pass"), SV, WALK, None, None),
    (lane_row(230, "sv-t", "20.01-made-up", "testing", "fail", "leg_1"), SV, WALK, None, None),
    (lane_row(240, "sv-v4", "20.01-made-up", "verification", "pass"), SV, WALK, None, None),
    (lane_row(250, "sv-v5", "20.01-made-up", "verification", "pass"), SV, WALK, None, None),
    (lane_row(260, "sv-v6", "20.01-made-up", "verification", "pass"), SV, WALK, None, None),
]


class EggTradeSvMilestones(CounterCase):
    def setUp(self):
        super().setUp()
        with open(os.path.join(self.folder.name, "RESULTS.tsv"), "w", encoding="utf-8") as table:
            table.write(HEADER + "".join(entry[0] for entry in MORE_RUNS))
        for row_text, record, plan, labels, coord in MORE_RUNS:
            run_dir = os.path.join(self.folder.name, row_text.split("\t")[1])
            os.makedirs(run_dir)
            LaneMilestones.write_json(run_dir, "run.json", record)
            if plan is not None:
                LaneMilestones.write_json(run_dir, "watch_plan.json", {"events": [{"id": event} for event in plan]})
            if labels is not None:
                LaneMilestones.write_json(run_dir, "watch_counters.json",
                                          {"items": [{"label": label, "value": "made up"} for label in labels]})
            if coord is not None:
                with open(os.path.join(run_dir, "coord.jsonl"), "w", encoding="utf-8") as log:
                    log.write("\n".join(coord) + "\n")

    def test_counts_eggs_and_trades_from_what_the_runs_wrote(self):
        found = parsed(self.run_counter(START, START + 90)[1])
        self.assertEqual(found[("lane:frlg-dex", "shiny eggs picked up")], (1, ["egg-shiny"]))
        self.assertEqual(found[("lane:frlg-dex", "egg seed checks")], (2, ["egg-held", "egg-shiny"]))
        self.assertEqual(found[("lane:frlg-dex", "setup runs")], (1, ["egg-in"]))
        self.assertEqual(found[("lane:frlg-dex", "trades done")], (2, ["trade-two#1", "trade-two#2"]))
        self.assertEqual(found[("lane:frlg-dex", "console minutes")], (7, []))

    def test_counts_sv_progress_against_the_rows_before(self):
        found = parsed(self.run_counter(START, START + 1000)[1])
        name = "20.01-made-up@violet"
        self.assertEqual(found[("lane:sv-autostory", "new furthest steps")][1],
                         [name + ":leg_1", name + ":leg_2", "20.01-made-up@scarlet:leg_1",
                          name + ":leg_1", name + ":pass"])
        # v1 pass, v2 fail, v3 pass, a failed testing run, v4, v5: the third in a row is v5.
        self.assertEqual(found[("lane:sv-autostory", "checkpoints verified")], (1, [name]))
        self.assertEqual(found[("lane:sv-autostory", "checkpoint runs passed")][0], 6)
        late = parsed(self.run_counter(START + 245, START + 1000)[1])
        self.assertEqual(late[("lane:sv-autostory", "checkpoints verified")], (1, [name]))
        self.assertNotIn(("lane:sv-autostory", "new furthest steps"), late)

    def test_the_new_lines_sum_over_a_window_s_halves(self):
        whole = parsed(self.run_counter(START, START + 1000)[1])
        for cut in (25, 45, 115, 155, 215, 255):
            first = parsed(self.run_counter(START, START + cut)[1])
            second = parsed(self.run_counter(START + cut, START + 1000)[1])
            for key, (number, detail) in whole.items():
                halves = first.get(key, (0, [])), second.get(key, (0, []))
                self.assertEqual(number, halves[0][0] + halves[1][0], (cut, key))
                self.assertEqual(detail, halves[0][1] + halves[1][1], (cut, key))


if __name__ == "__main__":
    unittest.main()

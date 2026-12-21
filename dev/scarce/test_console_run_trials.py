"""console_run_trials.py on made-up runs folders: a results table written beside run folders
(run.json, watch_plan.json) and a launch log that names the launch's folders. Every row and
name here is invented; none is copied from a real run.

  python3 -m unittest dev/scarce/test_console_run_trials.py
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

import console_run_trials  # noqa: E402

STARTED = 1_800_000_000  # the launch's window: STARTED .. STARTED + 600
ENDED = STARTED + 600
HEADER = "time\trun\tcheckpoint\tmode\tresult\tat\treason\n"


def local(epoch):
    """An epoch as Run_record.time writes it: local, to the second."""
    return time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(epoch))


class RunsFolder(unittest.TestCase):
    """A runs folder to fill, and the launch's environment over it."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.runs = os.path.join(self.tmp.name, "runs")
        os.makedirs(self.runs)
        self.log = os.path.join(self.tmp.name, "launch.log")
        self.table = HEADER
        self.logged = ["=== scarce-run made-up-launch", "=== command: gamepilot run ..."]
        self.count = 0

    def run_folder(self, checkpoint, mode="testing", result="pass", at="", reason="", after=60,
                   backend="switch", events=None, in_log=True, run_json=True):
        """One finished attempt: its folder, its row, and its "[Run]" line in the log."""
        self.count += 1
        name = "2027-01-15-%s-%s-%d" % (checkpoint, mode, self.count)
        folder = os.path.join(self.runs, name)
        os.makedirs(folder)
        if run_json:
            record = {"run": name, "checkpoint": checkpoint, "backend": backend, "mode": mode,
                      "started_ms": (STARTED + after - 30) * 1000, "result": result}
            with open(os.path.join(folder, "run.json"), "w", encoding="utf-8") as out:
                json.dump(record, out)
        if events is not None:
            plan = {"checkpoint": checkpoint, "events": [{"id": "e%d" % i, "state": state}
                                                         for i, state in enumerate(events)]}
            with open(os.path.join(folder, "watch_plan.json"), "w", encoding="utf-8") as out:
                json.dump(plan, out)
        self.table += "\t".join([local(STARTED + after), name, checkpoint, mode, result, at, reason]) + "\n"
        if in_log:
            self.logged.append("[Run] %s: %s %s" % (folder, result.upper(), checkpoint))
        return name

    def trials(self, targets, **extra):
        with open(os.path.join(self.runs, "RESULTS.tsv"), "w", encoding="utf-8") as out:
            out.write(self.table)
        with open(self.log, "w", encoding="utf-8") as out:
            out.write("\n".join(self.logged) + "\n")
        env = {"SCARCE_TARGETS": targets, "SCARCE_STARTED_EPOCH": str(STARTED),
               "SCARCE_ENDED_EPOCH": str(ENDED), "SCARCE_EXIT": "1", "SCARCE_LOG": self.log,
               "GAMEPILOT_RUNS": self.runs}
        env.update(extra)
        return console_run_trials.trials(env)


class Results(RunsFolder):
    def test_a_pass_is_one_passing_trial_with_its_events_done(self):
        self.run_folder("05-open-door", events=["done", "done", "skipped", "done"])
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "pass", "", "4", "")])

    def test_a_fail_gives_the_step_without_its_place_and_the_events_done(self):
        self.run_folder("05-open-door", result="fail", at="#7 push_door",
                        reason="no_fade: no fade within 3000 ms of the push",
                        events=["done"] * 6 + ["failed", "pending", "pending"])
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "fail", "push_door", "6",
                           "no_fade: no fade within 3000 ms of the push")])

    def test_the_step_is_the_same_when_the_plan_gained_an_event(self):
        self.run_folder("05-open-door", result="fail", at="#7 push_door", reason="no_fade")
        first = self.trials("game.story/05-open-door")[0][2]
        self.run_folder("05-open-door", result="fail", at="#9 push_door", reason="no_fade", after=120)
        self.assertEqual([line[2] for line in self.trials("game.story/05-open-door")], [first, first])

    def test_stable_step_keeps_the_digits_of_an_id(self):
        step = console_run_trials.stable_step
        self.assertEqual(step("#12 station_3_scene"), "station_3_scene")
        self.assertEqual(step("grind_to_lv40"), "grind_to_lv40")
        self.assertEqual(step("#3  oddish.catch "), "oddish.catch")
        self.assertEqual(step("start"), "start")
        self.assertEqual(step(""), "")

    def test_no_row_is_aborted_with_the_exit_code(self):
        self.assertEqual(self.trials("game.story/05-open-door", SCARCE_EXIT="2"),
                         [("game.story/05-open-door", "aborted", "", "",
                           "the launch wrote no row to RESULTS.tsv (exit 2)")])

    def test_no_results_table_is_aborted(self):
        env = {"SCARCE_TARGETS": "game.story/05-open-door", "SCARCE_STARTED_EPOCH": str(STARTED),
               "SCARCE_ENDED_EPOCH": str(ENDED), "GAMEPILOT_RUNS": os.path.join(self.tmp.name, "none")}
        self.assertEqual(console_run_trials.trials(env)[0][1], "aborted")

    def test_rows_outside_the_window_are_not_the_launch_s(self):
        self.run_folder("05-open-door", result="fail", at="#1 early", reason="before", after=-5)
        self.run_folder("05-open-door", result="fail", at="#1 late", reason="after", after=601)
        self.run_folder("05-open-door", events=["done"], after=600)
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "pass", "", "1", "")])

    def test_an_emulator_row_for_another_checkpoint_is_not_the_launch_s(self):
        self.run_folder("06-next-room", backend="mgba", in_log=False, result="fail", at="#2 walk",
                        reason="emulator")
        self.run_folder("05-open-door", events=["done", "done"])
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "pass", "", "2", "")])

    def test_an_emulator_row_for_the_same_checkpoint_is_not_the_launch_s(self):
        self.run_folder("05-open-door", backend="mgba", in_log=False, result="fail", at="#2 walk",
                        reason="emulator")
        self.run_folder("05-open-door", events=["done"])
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "pass", "", "1", "")])

    def test_another_console_s_row_for_the_same_checkpoint_is_not_the_launch_s(self):
        self.run_folder("05-open-door", in_log=False, result="fail", at="#2 walk", reason="other console")
        self.run_folder("05-open-door", events=["done"], after=90)
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "pass", "", "1", "")])

    def test_with_no_folder_named_in_the_log_run_json_decides(self):
        self.run_folder("05-open-door", backend="mgba", in_log=False, result="fail", at="#2 walk",
                        reason="emulator")
        self.run_folder("05-open-door", in_log=False, result="fail", at="#4 push_door", reason="console",
                        after=90)
        self.run_folder("05-open-door", in_log=False, run_json=False, after=120)
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "fail", "push_door", "", "console")])

    def test_no_watch_plan_leaves_the_measure_empty(self):
        self.run_folder("05-open-door", result="fail", at="#4 push_door", reason="no_fade")
        self.assertEqual(self.trials("game.story/05-open-door")[0][3], "")

    def test_each_attempt_is_a_trial_in_the_order_written(self):
        self.run_folder("05-open-door", result="fail", at="#4 push_door", reason="first", events=["done"])
        self.run_folder("05-open-door", events=["done", "done"], after=200)
        self.assertEqual([line[1:4] for line in self.trials("game.story/05-open-door")],
                         [("fail", "push_door", "1"), ("pass", "", "2")])

    def test_a_range_s_checkpoint_the_series_never_reached_is_aborted(self):
        self.run_folder("05-open-door", result="fail", at="#4 push_door", reason="no_fade")
        lines = self.trials("game.story/05-open-door game.story/06-next-room")
        self.assertEqual(lines[1], ("game.story/06-next-room", "aborted", "", "",
                                    "not reached: the launch wrote no row for it"))

    def test_a_target_may_name_a_checkpoint_by_its_leading_part(self):
        self.run_folder("05.21-open-door", events=["done"])
        self.run_folder("05.21-open-door-again", events=["done", "done"], after=90)
        lines = self.trials("game.story/05.21-open-door-again game.story/05.21")
        self.assertEqual([(line[0], line[3]) for line in lines],
                         [("game.story/05.21", "1"), ("game.story/05.21-open-door-again", "2")])

    def test_a_program_target_is_one_trial_that_fails_at_the_checkpoint_s_step(self):
        self.run_folder("switch", mode="bring-up", after=30)
        self.run_folder("01-first", events=["done"])
        self.run_folder("02-second", result="fail", at="#3 talk_clerk", reason="no_text", after=90)
        self.assertEqual(self.trials("game.story"),
                         [("game.story", "fail", "02-second/talk_clerk", "1", "no_text")])

    def test_a_program_target_passes_when_each_checkpoint_s_last_attempt_passed(self):
        self.run_folder("01-first", events=["done"])
        self.run_folder("02-second", result="fail", at="#3 talk_clerk", reason="no_text", after=90)
        self.run_folder("02-second", after=120)
        self.assertEqual(self.trials("game.story"), [("game.story", "pass", "", "2", "")])

    def test_a_preflight_is_its_own_target(self):
        self.run_folder("05-open-door", mode="preflight", result="fail", at="preflight", reason="mismatch")
        self.assertEqual(self.trials("game.story/05-open-door:preflight"),
                         [("game.story/05-open-door:preflight", "fail", "preflight", "0", "mismatch")])
        self.run_folder("05-open-door", mode="preflight", after=90)
        self.assertEqual(self.trials("game.story/05-open-door:preflight")[1][1:4], ("pass", "", "1"))

    def test_rows_of_no_declared_target_leave_the_verdict_to_the_exit_code(self):
        self.run_folder("05-open-door", mode="preflight", result="fail", at="preflight", reason="mismatch")
        self.run_folder("07-elsewhere", result="fail", at="#1 walk", reason="lost", after=90)
        self.assertEqual(self.trials("game.story/05-open-door"), [])
        self.assertEqual(self.trials("game.story/07-elsewhere:preflight"), [])

    def test_a_bring_up_row_alone_is_no_trial(self):
        self.run_folder("switch", mode="bring-up", result="fail", at="capture", reason="no frame")
        self.assertEqual(self.trials("game.story/05-open-door")[0][1], "aborted")

    def test_a_part_of_a_checkpoint_fails_for_it_and_passes_beside_it(self):
        self.run_folder("05-open-door", mode="from-event", result="fail", at="#7 push_door",
                        reason="no_fade", events=["pending"] * 6 + ["failed"])
        self.run_folder("05-open-door", mode="from-event", events=["pending"] * 6 + ["done"], after=90)
        self.assertEqual(self.trials("game.story/05-open-door"),
                         [("game.story/05-open-door", "fail", "push_door", "0", "no_fade"),
                          ("game.story/05-open-door:part", "pass", "", "1", "")])

    def test_a_stop_or_a_missing_daemon_is_aborted_not_failed(self):
        self.run_folder("05-open-door", result="fail", at="raised", reason="stopped by user")
        self.run_folder("05-open-door", result="fail", at="stop", reason="stopped (gamepilot stop)", after=70)
        self.run_folder("05-open-door", result="fail", at="daemon", reason="the daemon exited", after=80)
        self.run_folder("05-open-door", result="fail", at="raised", reason="Sys_error(\"made up\")", after=90)
        self.assertEqual([line[1:3] for line in self.trials("game.story/05-open-door")],
                         [("aborted", ""), ("aborted", ""), ("aborted", ""), ("fail", "raised")])

    def test_a_long_reason_is_cut_and_keeps_no_tab(self):
        self.run_folder("05-open-door", result="fail", at="#1 walk", reason="x" * 500)
        self.assertEqual(len(self.trials("game.story/05-open-door")[0][4]), 200)

    def test_no_window_is_aborted(self):
        lines = console_run_trials.trials({"SCARCE_TARGETS": "game.story/05-open-door"})
        self.assertEqual(lines[0][1], "aborted")


class RunsFolderPlace(unittest.TestCase):
    def test_gamepilot_runs_wins_else_under_home(self):
        folder = console_run_trials.runs_folder
        self.assertEqual(folder({"GAMEPILOT_RUNS": "/made/up/runs", "HOME": "/made/up/home"}),
                         "/made/up/runs")
        self.assertEqual(folder({"GAMEPILOT_RUNS": "", "HOME": "/made/up/home"}),
                         os.path.join("/made/up/home", ".local", "share", "gamepilot", "runs"))


class AsTheGateRunsIt(RunsFolder):
    def test_the_command_prints_tab_separated_lines(self):
        self.run_folder("05-open-door", result="fail", at="#7 push_door", reason="no_fade: late",
                        events=["done", "failed"])
        self.trials("game.story/05-open-door")  # writes the table and the log
        env = dict(os.environ, SCARCE_TARGETS="game.story/05-open-door", SCARCE_STARTED_EPOCH=str(STARTED),
                   SCARCE_ENDED_EPOCH=str(ENDED), SCARCE_EXIT="1", SCARCE_LOG=self.log,
                   GAMEPILOT_RUNS=self.runs)
        out = subprocess.run([sys.executable, os.path.join(HERE, "console_run_trials.py")], env=env,
                             capture_output=True, text=True, check=True).stdout
        self.assertEqual(out, "game.story/05-open-door\tfail\tpush_door\t1\tno_fade: late\n")


if __name__ == "__main__":
    unittest.main()

"""milestones.py on a made-up results table. Every row and name here is invented.

  python3 -m unittest dev/scarce/test_milestones.py
"""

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


class Milestones(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        with open(os.path.join(self.folder.name, "RESULTS.tsv"), "w", encoding="utf-8") as table:
            table.write(TABLE)

    def tearDown(self):
        self.folder.cleanup()

    def run_counter(self, since, until):
        env = dict(os.environ, GAMEPILOT_RUNS=self.folder.name,
                   REPORT_SINCE_EPOCH=str(since), REPORT_UNTIL_EPOCH=str(until))
        done = subprocess.run([sys.executable, os.path.join(HERE, "milestones.py")], env=env,
                              capture_output=True, text=True, check=False)
        return done.returncode, done.stdout.splitlines()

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


if __name__ == "__main__":
    unittest.main()

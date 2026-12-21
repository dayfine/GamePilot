"""The project's milestone counter for the team report (dev/harness-contract.conf).

It counts the rows the runner wrote to RESULTS.tsv in the runs folder whose time is in the
report's window, [REPORT_SINCE_EPOCH, REPORT_UNTIL_EPOCH), and prints the lines the report
reads, for the whole project (key *):

  *<TAB>checkpoint runs passed<TAB>COUNT<TAB>run,run,...
  *<TAB>verification passes<TAB>COUNT<TAB>run,run,...

A checkpoint run is a row of mode testing, verification or from-event; bring-up and
preflight rows are not progress and are left out. A verification pass is one of the passes
that accept a checkpoint. RESULTS.tsv has no backend column, so emulator and console runs
both count. Nothing here is what an agent said it did: every item is a run folder's name.

The runs folder is the runner's: $GAMEPILOT_RUNS, else <home>/.local/share/gamepilot/runs.

  REPORT_SINCE_EPOCH=... REPORT_UNTIL_EPOCH=... python3 dev/scarce/milestones.py
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import console_run_trials  # noqa: E402

RUNS_PASSED = "checkpoint runs passed"
VERIFICATION_PASSES = "verification passes"
VERIFICATION_MODE = "verification"


def count(rows, since, until):
    """[(label, [run, ...])] for the passed checkpoint rows whose time is in [since, until)."""
    passed, verified = [], []
    for row in rows:
        when = console_run_trials.row_epoch(row)
        if when is None or not since <= when < until:
            continue
        if row["result"] != "pass" or row["mode"] not in console_run_trials.CHECKPOINT_MODES:
            continue
        passed.append(row["run"])
        if row["mode"] == VERIFICATION_MODE:
            verified.append(row["run"])
    return [(RUNS_PASSED, passed), (VERIFICATION_PASSES, verified)]


def lines(counts):
    return ["*\t%s\t%d\t%s" % (label, len(runs), ",".join(runs)) for label, runs in counts if runs]


def main(env):
    try:
        since, until = int(env["REPORT_SINCE_EPOCH"]), int(env["REPORT_UNTIL_EPOCH"])
    except (KeyError, ValueError):
        print("milestones.py: REPORT_SINCE_EPOCH and REPORT_UNTIL_EPOCH must be whole numbers", file=sys.stderr)
        return 4
    table = os.path.join(console_run_trials.runs_folder(env), "RESULTS.tsv")
    for line in lines(count(console_run_trials.read_rows(table), since, until)):
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(os.environ))

#!/usr/bin/env python3
"""The PR label gates (.agents/rules/operating-rules.md, "Keep at most fifteen open PRs per game,
and label every PR"):

  scope  every open PR carries exactly one scope label: a game:<game> label (game code, plans,
         maps) or core (engine, base, core, tooling: no single game).
  cap    at most CAP (15) open PRs per game label, drafts included. The open PRs with the label
         are ranked by creation time (then number); the ones past the cap fail. core has no cap.

  python3 -I dev/review/pr_labels.py N                 check PR N; exit 1 with the reason
  python3 -I dev/review/pr_labels.py --check-new LABEL before `gh pr create --label LABEL`:
                                                       exit 1 if LABEL is not a scope label or
                                                       its game already has CAP open PRs
  python3 -I dev/review/pr_labels.py --short N...      one line per PR, tab-separated: N and
                                                       ok / add label / over cap (LABEL #k);
                                                       always exit 0 (dev/review/pr_gate_status.sh)

The open PRs come from one `gh pr list --state open` (number, title, createdAt, labels), or with
--open FILE from that command's JSON saved in FILE. A PR that is not open passes: there is
nothing to gate. GAMEPILOT_REPO overrides the repository (default dayfine/GamePilot), and GAMEPILOT_PR_CAP the cap
(dev/review/test_pr_labels.sh's small fixtures). The
`PR labels` workflow runs the first form on each PR; a PR over the cap passes once an older one
merges or closes and the check reruns (a push, or the label removed and added again)."""
import json
import os
import subprocess
import sys

GAMES = ("game:frlg", "game:bdsp", "game:sv", "game:plza", "game:swsh")
CORE = "core"
# Raised from 5 (user, 2026-12-20: "can we bump the limit to 15 now?"), with 27 FRLG PRs open
# across lanes.
CAP = int(os.environ.get("GAMEPILOT_PR_CAP", "15"))
LIST_LIMIT = "300"
ORDINALS = {1: "st", 2: "nd", 3: "rd"}


def is_scope(label):
    return label == CORE or label.startswith("game:")


def scope_labels(pr):
    return sorted(l["name"] for l in pr.get("labels") or [] if is_scope(l["name"]))


def pick_message():
    games = ", ".join(GAMES)
    return (f"pick exactly one of {games} (game code, plans, maps) or {CORE} "
            "(engine, base, core, tooling: no single game)")


def ordinal(n):
    suffix = "th" if 10 <= n % 100 <= 20 else ORDINALS.get(n % 10, "th")
    return f"{n}{suffix}"


def with_label(open_prs, label):
    """The open PRs carrying label, oldest first."""
    prs = [p for p in open_prs if label in scope_labels(p)]
    return sorted(prs, key=lambda p: (p.get("createdAt") or "", p["number"]))


def describe(prs):
    return "; ".join(f"#{p['number']} {p.get('title', '')}" for p in prs)


def check(number, open_prs):
    """(short status, message): status ok / add label / over cap (LABEL #k)."""
    pr = next((p for p in open_prs if p["number"] == number), None)
    if pr is None:
        return "ok", f"#{number} is not open: nothing to check"
    scopes = scope_labels(pr)
    if not scopes:
        return "add label", (f"#{number} has no scope label: {pick_message()}, e.g. "
                             f"gh api -X POST repos/{repo()}/issues/{number}/labels "
                             "-f 'labels[]=game:sv'")
    if len(scopes) > 1:
        return "add label", (f"#{number} has {len(scopes)} scope labels ({', '.join(scopes)}): "
                             f"keep exactly one; {pick_message()}")
    label = scopes[0]
    if label == CORE:
        return "ok", f"#{number}: {CORE} (no cap)"
    ranked = with_label(open_prs, label)
    rank = ranked.index(pr) + 1
    if rank <= CAP:
        return "ok", f"#{number}: {label}, {ordinal(rank)} of {len(ranked)} open (cap {CAP})"
    older = ranked[:CAP]
    return f"over cap ({label} #{rank})", (
        f"#{number} is the {ordinal(rank)} open PR labelled {label} (cap {CAP}, drafts count). "
        f"The {CAP} older ones: {describe(older)}. Merge, finish or close one of them, then rerun "
        "this check (push, or remove and add the label again).")


def check_new(label, open_prs):
    """(ok, message) for a PR about to be opened with label."""
    if not is_scope(label):
        return False, f"{label} is not a scope label: {pick_message()}"
    if label == CORE:
        return True, f"{CORE}: no cap"
    ranked = with_label(open_prs, label)
    if len(ranked) >= CAP:
        return False, (f"{label} already has {len(ranked)} open PRs (cap {CAP}, drafts count): "
                       f"{describe(ranked)}. Merge, finish or close one before opening another.")
    return True, f"{label}: {len(ranked)} open, room for {CAP - len(ranked)} more"


def repo():
    return os.environ.get("GAMEPILOT_REPO", "dayfine/GamePilot")


def open_prs_from_gh():
    out = subprocess.run(
        ["gh", "pr", "list", "--repo", repo(), "--state", "open", "--limit", LIST_LIMIT,
         "--json", "number,title,createdAt,labels"],
        check=False, capture_output=True, text=True)
    if out.returncode != 0:
        return None, out.stderr.strip() or "gh pr list failed"
    return json.loads(out.stdout or "[]"), None


USAGE = ("usage: python3 -I dev/review/pr_labels.py [--open FILE] "
         "(N | --check-new LABEL | --short N...)")


def usage():
    print(USAGE, file=sys.stderr)
    return 2


def main(argv):
    open_file = None
    if argv[:1] == ["--open"]:
        if len(argv) < 2:
            return usage()
        open_file, argv = argv[1], argv[2:]
    if not argv:
        return usage()
    mode, args = (argv[0], argv[1:]) if argv[0].startswith("--") else ("", argv)
    if mode not in ("", "--check-new", "--short") or not args:
        return usage()
    if mode != "--check-new" and not all(a.isdigit() for a in args):
        return usage()
    if mode != "--short" and len(args) != 1:
        return usage()
    if open_file:
        with open(open_file) as f:
            open_prs = json.load(f)
    else:
        open_prs, error = open_prs_from_gh()
        if error:
            print(f"cannot list open PRs: {error}", file=sys.stderr)
            return 2
    if mode == "--check-new":
        ok, message = check_new(args[0], open_prs)
        print(message, file=sys.stdout if ok else sys.stderr)
        return 0 if ok else 1
    if mode == "--short":
        for a in args:
            print(f"{a}\t{check(int(a), open_prs)[0]}")
        return 0
    status, message = check(int(args[0]), open_prs)
    print(message, file=sys.stdout if status == "ok" else sys.stderr)
    return 0 if status == "ok" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

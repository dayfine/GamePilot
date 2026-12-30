#!/usr/bin/env python3
"""Reads one PR as `gh pr view N --json number,title,headRefOid,reviews,statusCheckRollup,mergeable`
prints on stdin and prints its gate row: NUMBER CI STRUCT NEXT DRAFT, tab-separated, then the title. An
optional argument names a file of the PR's changed files, one REST `{path, status, additions,
deletions, commentOnly, codeRenameOnly}` object per line (pr_gate_status.sh pages them, since
`--json files` stops at 100); it replaces any `files` on stdin.

CI is pass / fail / pending / none, over the checks at the PR's tip; for a PR of prose only (every
file a .md added or modified outside docs/guide/), over the review-tools check alone, and over
check-harness too when a file is under .agents/, when they ran. STRUCT is the qc-structural verdict at the tip: ok (APPROVED), rework (NEEDS_REWORK),
stale(<sha>) when the latest verdict was given at an older commit, none, or skip for a Tier 0 PR
(docs-only, unless it has a design doc marked codeRenameOnly; .ml comment-only within <= 20 files /
<= 400 lines; or waiver-shrink-only).
NEXT is the one next step: "merge main" first when the PR conflicts with main; once CI is green and
the verdict is ok (or skip), "merge" (Tier 1 or docs-only), "merge (tier 0: <reason>)" (non-docs
Tier 0), "merge (structural: <reason>)" (Tier 2), or "user review (<reason>)" (Tier 3: reworked
twice, design doc (unless only code names were renamed in it: annotate_doc_renames.py), gate/policy,
or review:user label; AGENTS.md, "PR gate loop", and .agents/rules/autosubmission-policy.md). A PR reworked twice with the console:tested label (its body
links a console run of the change) is Tier 2 instead: "merge (structural: reworked twice, console
tested)", unless another Tier 3 reason holds. Before a merge or the user's review, any
unresolved review thread (unresolvedThreads, from dev/review/add_unresolved_threads.py) makes NEXT
"answer comments (<n>)". DRAFT is what the PR's draft flag should be: ready when NEXT
is a merge or the user's review (the gate is through, or only the user is left), else draft.
Structure, read off the file list: a library module or dune file added, deleted or renamed under
src/; a changed .mli of a library shared across games (src/base, src/core, src/engine, src/pokemon);
a changed format (protocol/, a *_decode.ml); or a large diff (> 15 files or > 400 changed lines).
The reason printed is the first that holds, in the order: reworked twice, design doc, gate/policy,
review:user label, structure.

A qc-structural verdict is a COMMENT review (GitHub refuses self-approval, so the review state
says nothing) whose body has a "## Structural QC" heading, a "Reviewed SHA: <sha>" line and a
"## Verdict" heading followed by APPROVED or NEEDS_REWORK. Text inside ``` fences is ignored, so
a review that quotes another one is not read as that one. For a merged PR read with `mergedAt`,
the reviews posted after the merge are left out, so the row is the gate as it stood at the merge
(dev/review/ungated_merges.sh). Used by dev/review/pr_gate_status.sh and dev/review/merge_pr.sh."""
import json
import re
import sys

PASSING = {"SUCCESS", "SKIPPED", "NEUTRAL"}
PENDING = {"PENDING", "EXPECTED", "QUEUED", "IN_PROGRESS", "WAITING", "REQUESTED"}
SHORT_SHA = 8


def unfenced(body):
    """The body without its ``` fenced blocks."""
    out, fenced = [], False
    for line in body.replace("\r", "").split("\n"):
        if line.lstrip().startswith("```"):
            fenced = not fenced
        elif not fenced:
            out.append(line)
    return "\n".join(out)


def verdict(review):
    """(sha, APPROVED | NEEDS_REWORK) for a qc-structural review, else None."""
    text = unfenced(review.get("body") or "")
    if not re.search(r"(?mi)^#+ *Structural QC\b", text):
        return None
    found = re.findall(r"(?mi)^#+ *Verdict[ :*`]*\n*\s*\**(APPROVED|NEEDS_REWORK)", text)
    if not found:
        return None
    sha = re.search(r"(?i)Reviewed SHA:?[ `*]*([0-9a-f]{7,40})", text)
    sha = sha.group(1) if sha else (review.get("commit") or {}).get("oid", "")
    return sha, found[-1].upper()


SHARED = ("src/base/", "src/core/", "src/engine/", "src/pokemon/")
MOVED = {"ADDED", "DELETED", "RENAMED"}

TIER0_MAX_FILES = 20
TIER0_MAX_LINES = 400
TIER1_MAX_FILES = 15
TIER1_MAX_LINES = 400

WAIVER_FILE = "dev/lint/ocaml_lint_exceptions.conf"

GATE_POLICY_FILES = (
    "AGENTS.md",
    ".agents/rules/autosubmission-policy.md",
    ".agents/rules/qc-structural-authority.md",
    ".agents/rules/operating-rules.md",
    ".agents/agents/qc-structural.md",
    "dev/lint/lib/comment_only.ml",
    "dev/lint/lib/comment_only.mli",
)
GATE_POLICY_PREFIXES = (
    "dev/review/",
    ".agents/checks/",
    ".github/workflows/",
)


def total_changed_lines(files):
    return sum((f.get("additions") or 0) + (f.get("deletions") or 0) for f in files)


def comment_only(files):
    """True when every file is a modified .ml annotated commentOnly within Tier 0 bounds."""
    if not files or len(files) > TIER0_MAX_FILES:
        return False
    if total_changed_lines(files) > TIER0_MAX_LINES:
        return False
    return all(
        f["path"].endswith(".ml")
        and f.get("changeType", "MODIFIED") == "MODIFIED"
        and f.get("commentOnly") is True
        for f in files
    )


def waiver_shrink_only(files):
    """True when the PR only deletes lines from the OCaml lint waiver file."""
    if len(files) != 1:
        return False
    f = files[0]
    return (
        f["path"] == WAIVER_FILE
        and f.get("changeType", "MODIFIED") == "MODIFIED"
        and f.get("additions") == 0
        and (f.get("deletions") or 0) > 0
    )


def tier0_reason(files):
    """Why a non-docs PR qualifies for Tier 0 (skips qc-structural), or None."""
    if comment_only(files):
        return "comment-only"
    if waiver_shrink_only(files):
        return "waiver-shrink"
    return None


def is_gate_policy(path):
    return path in GATE_POLICY_FILES or path.startswith(GATE_POLICY_PREFIXES)


def structural_reason(files):
    """Why the file list changes structure (Tier 2), or None."""
    for f in files:
        path, change = f["path"], f.get("changeType", "MODIFIED")
        name = path.rsplit("/", 1)[-1]
        in_lib = path.startswith("src/") and "/lib/" in path
        if change in MOVED and (name == "dune" and path.startswith("src/")
                                or in_lib and name.endswith((".ml", ".mli"))):
            return "module " + change.lower() + ": " + path
        if path.startswith(SHARED) and in_lib and name.endswith(".mli"):
            return "shared interface: " + path
        if path.startswith("protocol/") or name.endswith("_decode.ml"):
            return "format: " + path
    if not docs_only(files) and not tier0_reason(files):
        lines = total_changed_lines(files)
        if len(files) > TIER1_MAX_FILES or lines > TIER1_MAX_LINES:
            return f"large diff: {len(files)} files, {lines} lines"
    return None


# Tier 3 reasons that wait for the user's review; other structural changes (Tier 2) merge on an
# APPROVED verdict (user, 2026-11-24), the main session holding one now and then to spot check.
USER_REASONS = ("design doc", "reworked twice", "gate/policy", "review:user")


# The label the main session sets when the user approves a held PR in chat: the user owns the
# repo and authors its PRs, so GitHub refuses their own approving review.
USER_APPROVED_LABEL = "user:approved"
REVIEW_USER_LABEL = "review:user"

# The label an agent sets on a PR whose body shows a console run of its change (a low-res frame
# sheet or clip, linked from the console-evidence release). A PR reworked twice that carries it
# merges on CI and an APPROVED verdict at the tip like a structural PR (user, 2026-12-20, on #1858:
# "you tested that on console right? then with QC / CI passes if can just go in").
CONSOLE_TESTED_LABEL = "console:tested"
CONSOLE_TESTED_REWORK = "reworked twice, console tested"


def has_label(pr, name):
    return any(l.get("name") == name for l in pr.get("labels") or [])


def user_approved(pr):
    return has_label(pr, USER_APPROVED_LABEL)


def owner_reason(pr):
    """Why the PR needs the user's review (Tier 3) or is marked structural (Tier 2), or None."""
    files = pr.get("files") or []
    reworks = [v for v in map(verdict, pr.get("reviews") or []) if v and v[1] == "NEEDS_REWORK"]
    held = None
    if len(reworks) >= 2:
        if not has_label(pr, CONSOLE_TESTED_LABEL):
            return "reworked twice"
        held = CONSOLE_TESTED_REWORK
    design = [f["path"] for f in files
              if f["path"].startswith("docs/design/") and f.get("codeRenameOnly") is not True]
    if design:
        return "design doc: " + design[0]
    policy = [f["path"] for f in files if is_gate_policy(f["path"])]
    if policy:
        return "gate/policy: " + policy[0]
    if has_label(pr, REVIEW_USER_LABEL):
        return "review:user label"
    return held or structural_reason(files)


def docs_only(files):
    """Whether the PR skips qc-structural as docs. A design doc that the user does not read, as only
    code names changed in it, is read there."""
    paths = [f["path"] for f in files]
    if any(f.get("codeRenameOnly") is True for f in files):
        return False
    return bool(paths) and all(p.endswith(".md") or p.startswith("docs/") for p in paths)


def struct_state(pr):
    files = pr.get("files") or []
    if docs_only(files) or tier0_reason(files):
        return "skip"
    tip = pr["headRefOid"]
    verdicts = [v for v in map(verdict, pr.get("reviews") or []) if v]
    if not verdicts:
        return "none"
    at_tip = [v for sha, v in verdicts if sha and tip.startswith(sha)]
    if not at_tip:
        return "stale(" + verdicts[-1][0][:SHORT_SHA] + ")"
    return "ok" if at_tip[-1] == "APPROVED" else "rework"


def check_state(check):
    """pass / fail / pending for one CheckRun or StatusContext."""
    if check.get("__typename") == "StatusContext":
        state = check.get("state", "")
        return "pass" if state == "SUCCESS" else "pending" if state in PENDING else "fail"
    if check.get("status") != "COMPLETED":
        return "pending"
    return "pass" if check.get("conclusion") in PASSING else "fail"


# The one check a PR of prose needs: the PR text and the review tools. The builds read the
# text of no .md outside docs/guide/ (user, 2026-11-25).
PROSE_CHECK = "review-tools"

# Harness Check's job reads .agents/ (an agent's standing-rules block), so prose there needs it too;
# the builds do not read it (user, 2026-12-29).
HARNESS_PROSE = ".agents/"
HARNESS_CHECK = "check-harness"

# Prose the builds read: `gamepilot guide --check`.
READ_BY_BUILDS = "docs/guide/"

# The OCaml tests check that every registered program's doc page exists, so a .md the PR deletes
# or renames waits for the builds.
MOVED_PROSE = {"DELETED", "RENAMED"}


def prose(f):
    """A .md added or changed in place, whose text no build reads."""
    path = f["path"]
    return (path.endswith(".md") and not path.startswith(READ_BY_BUILDS)
            and f.get("changeType", "MODIFIED") not in MOVED_PROSE)


def prose_only(files):
    """Every file prose ({!prose}): the PR needs only the checks of {!prose_checks}."""
    return bool(files) and all(prose(f) for f in files)


def prose_checks(files):
    """The checks a PR of these prose files needs."""
    harness = any(f["path"].startswith(HARNESS_PROSE) for f in files)
    return {PROSE_CHECK, HARNESS_CHECK} if harness else {PROSE_CHECK}


def check_name(check):
    return check.get("name") or check.get("context") or ""


def latest_checks(checks):
    """Each check's run that counts: per workflow and name, the latest run, a cancelled one only
    when no other run of it finished or is running (a rerun at the same tip supersedes it)."""
    runs = {}
    for i, c in enumerate(checks):
        key = (c.get("workflowName", ""), check_name(c)) if check_name(c) else i
        runs.setdefault(key, []).append(c)
    latest = []
    for group in runs.values():
        live = [c for c in group if c.get("conclusion") != "CANCELLED"] or group
        latest.append(max(live, key=lambda c: c.get("startedAt") or ""))
    return latest


def ci_state(pr):
    checks = latest_checks(pr.get("statusCheckRollup") or [])
    files = pr.get("files") or []
    needed = prose_checks(files)
    if prose_only(files) and needed <= {check_name(c) for c in checks}:
        checks = [c for c in checks if check_name(c) in needed]
    states = {check_state(c) for c in checks}
    for state in ("fail", "pending", "pass"):
        if state in states:
            return state
    return "none"


def next_action(ci, struct, owner=None, conflicting=False, tier0=None):
    if conflicting:
        return "merge main"
    if ci == "fail":
        return "fix CI"
    if ci in ("pending", "none"):
        return "wait for CI"
    if struct == "rework":
        return "rework"
    if struct in ("ok", "skip"):
        if not owner:
            return "merge (tier 0: " + tier0 + ")" if tier0 else "merge"
        if owner.startswith(USER_REASONS) and owner != CONSOLE_TESTED_REWORK:
            return "user review (" + owner + ")"
        return "merge (structural: " + owner + ")"
    return "run qc-structural"


def draft_flag(step):
    """ready when only a merge or the user's review is left, else draft."""
    done = step.startswith("user review") or step == "merge" or step.startswith("merge (")
    return "ready" if done else "draft"


# REST file statuses, as the changeType names `gh pr view --json files` uses.
REST_CHANGE = {"added": "ADDED", "removed": "DELETED", "renamed": "RENAMED"}


def rest_files(lines):
    """The PR's files from REST lines ({path, status, ...} per line), in the `gh pr view` shape."""
    rows = [json.loads(line) for line in lines if line.strip()]
    out = []
    for r in rows:
        item = {"path": r["path"], "changeType": REST_CHANGE.get(r["status"], "MODIFIED")}
        for key in ("additions", "deletions", "commentOnly", "codeRenameOnly"):
            if key in r:
                item[key] = r[key]
        out.append(item)
    return out


def reviews_at_merge(pr):
    """The PR's reviews, without those posted after its merge (ISO times compare as text)."""
    merged = pr.get("mergedAt")
    reviews = pr.get("reviews") or []
    if not merged:
        return reviews
    return [r for r in reviews if (r.get("submittedAt") or "") <= merged]


def comments_step(step, threads):
    """A merge or the user's review waits while a review thread is open (unresolvedThreads, set
    by dev/review/add_unresolved_threads.py; -1 when it could not be read)."""
    if not threads or not (step.startswith("merge") or step.startswith("user review")):
        return step
    if step == "merge main":
        return step
    return "answer comments (" + ("unread" if threads < 0 else str(threads)) + ")"


def main():
    pr = json.load(sys.stdin)
    pr["reviews"] = reviews_at_merge(pr)
    if len(sys.argv) > 1:
        with open(sys.argv[1]) as f:
            pr["files"] = rest_files(f)
    ci, struct = ci_state(pr), struct_state(pr)
    conflicting = pr.get("mergeable") == "CONFLICTING"
    tier0 = tier0_reason(pr.get("files") or [])
    owner = owner_reason(pr)
    if owner and owner.startswith(USER_REASONS) and user_approved(pr):
        owner = "user approved"
    step = comments_step(next_action(ci, struct, owner, conflicting, tier0=tier0),
                         pr.get("unresolvedThreads", 0))
    row = [str(pr["number"]), ci, struct, step, draft_flag(step), pr.get("title", "")]
    print("\t".join(row))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Marks the design docs of a PR in which only code names changed with `"codeRenameOnly": true`, so
the gate (gate_row.py) does not hold the PR for the user as a design doc change.

A code name is a `code span` holding an OCaml name (`Walk_interrupt.Battle_over`) or a file's path
with its extension (`src/base/wire.ml`); the OCaml name has a dot or a lower-case letter, so a
button (`A`) is none. Where a link to an .ml or .mli points is left out of the comparison when the
link's whole text is an OCaml name: dev/lint/lint_doc_links.py checks the one against the other. A
doc counts when it is modified in place, it is otherwise the same but for where lines of prose wrap,
and every changed name is a rename: one name of the same kind stands for one other, the old one is
nowhere in the new doc, and the new one was nowhere in the old. So two names swapped, or one put in
the place of another the doc also speaks of, still go to the user. Any error leaves the doc
unmarked. Whether the code was renamed too is for qc-structural: gate_row.py asks for its verdict on
a marked doc.

Usage:
  python3 -I dev/review/annotate_doc_renames.py <repo> <base_sha> <head_sha> <files_jsonl>
"""
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from annotate_comment_only import fetch_blob  # noqa: E402

DESIGN_DOCS = "docs/design/"
PATH = re.compile(r"(?:[\w.-]+/)+[\w.-]*\.[A-Za-z]\w*")
OCAML_NAME = re.compile(r"(?:[A-Z]\w*\.)*[A-Z]\w*(?:\.[a-z_]\w*)?")
SPAN = re.compile(r"(?<!`)`([^`\n]+)`(?!`)")
NAME_LINK = re.compile(r"\[`NAME`\]\((?!\w+:)[^)\s]+\.mli?\)")
# A line that begins something of its own: a list item, a heading, a quote, a table row, a rule.
OWN_LINE = re.compile(r"\s*(?:[-*+] |\d+[.)] |#|>|\||[-=*_]{3,}\s*$)")
TAKES_NO_MORE = re.compile(r"\s*(?:#|>|\||[-=*_]{3,}\s*$)")
FENCE = re.compile(r"\s*(?:```|~~~)")
INDENTED_CODE = " " * 4


def kind(span):
    """What code name a span holds: "path", "name", or None for any other text."""
    if PATH.fullmatch(span):
        return "path"
    named = OCAML_NAME.fullmatch(span) and span not in ("True", "False", "None")
    return "name" if named and ("." in span or re.search("[a-z]", span)) else None


def shape(text):
    """The text with its code names, and where linked names point, blanked; each run of prose on one
    line."""
    blanked = SPAN.sub(lambda m: {"name": "`NAME`", "path": "`PATH`"}.get(kind(m[1]), m[0]), text)
    units, fenced, joins = [], False, False
    for line in NAME_LINK.sub("[`NAME`](CODE)", blanked).split("\n"):
        fence = bool(FENCE.match(line))
        alone = fence or not line.strip() or OWN_LINE.match(line)
        if joins and not alone:
            units[-1] += " " + line.strip()
        else:
            units.append(line.rstrip())
            code = fenced or fence or line.startswith(INDENTED_CODE)
            joins = bool(line.strip()) and not code and not TAKES_NO_MORE.match(line)
        fenced ^= fence
    return units


def spoken_of(name, text):
    return re.search(rf"(?<!\w){re.escape(name)}(?!\w)", text) is not None


def code_rename_only(before, after):
    if shape(before) != shape(after):
        return False
    old, new = ([s for s in SPAN.findall(t) if kind(s)] for t in (before, after))
    changed = {(a, b) for a, b in zip(old, new) if a != b}
    one_to_one = len({a for a, _ in changed}) == len(changed) == len({b for _, b in changed})
    renames = all(kind(a) == kind(b) and not spoken_of(a, after) and not spoken_of(b, before)
                  for a, b in changed)
    return bool(changed) and one_to_one and renames


def marked(repo, base_sha, head_sha, row):
    path = row.get("path") or ""
    if not (path.startswith(DESIGN_DOCS) and path.endswith(".md") and row.get("status") == "modified"):
        return row
    try:
        before, after = (fetch_blob(repo, path, sha).decode() for sha in (base_sha, head_sha))
        return {**row, "codeRenameOnly": code_rename_only(before, after)}
    except (OSError, subprocess.SubprocessError, UnicodeDecodeError):
        return row


def main():
    if len(sys.argv) != 5:
        sys.exit("usage: annotate_doc_renames.py <repo> <base_sha> <head_sha> <files_jsonl>")
    repo, base_sha, head_sha, files = sys.argv[1:]
    with open(files, encoding="utf-8") as f:
        rows = [json.loads(line) for line in f if line.strip()]
    if not base_sha or not head_sha:
        return
    rows = [marked(repo, base_sha, head_sha, row) for row in rows]
    with open(files, "w", encoding="utf-8") as f:
        f.writelines(json.dumps(row) + "\n" for row in rows)


if __name__ == "__main__":
    main()

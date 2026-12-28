#!/usr/bin/env python3
"""Marks the design docs of a PR in which only code names changed with `"codeRenameOnly": true`, so
the gate (gate_row.py) does not hold the PR for the user as a design doc change.

A code name is a `code span` holding a capitalised OCaml name (`Walk_interrupt.Battle_over`) or a
file's path (`src/base/wire.ml`). A doc counts when it is modified in place, its words outside such
spans are the same up to line wrapping, and every changed name is a rename: the old name is gone
from the doc, the new one was not in it, and each stands for one other. So two names swapped, or
one put in the place of another the doc also speaks of, still go to the user. Any error leaves the
doc unmarked.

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
CODE_NAME = re.compile(
    r"(?<!`)`((?:[A-Z]\w*\.)*[A-Z]\w*(?:\.[a-z_]\w*)?|[\w.-]+(?:/[\w.-]+)+)`(?!`)")


def words(text):
    """The text with its code names blanked, paragraph by paragraph, each on one line."""
    paragraphs = re.split(r"\n\s*\n", CODE_NAME.sub("`NAME`", text))
    return [" ".join(p.split()) for p in paragraphs]


def code_rename_only(before, after):
    if words(before) != words(after):
        return False
    old, new = CODE_NAME.findall(before), CODE_NAME.findall(after)
    changed = {(a, b) for a, b in zip(old, new) if a != b}
    gone, fresh = {a for a, _ in changed}, {b for _, b in changed}
    one_to_one = len(gone) == len(changed) == len(fresh)
    return bool(changed) and one_to_one and not gone & set(new) and not fresh & set(old)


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

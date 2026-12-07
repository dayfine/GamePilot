#!/usr/bin/env python3
"""Annotates a PR's REST file list with `"commentOnly": true|false` for Tier 0 classification.

Eligible only when every entry in `<files_jsonl>` has `status == "modified"`, ends with `.ml`,
count <= 20, and total `additions + deletions <= 400`. Fetches base/head blobs via `gh api` and
delegates OCaml token-stream comparison to `dev/lint/` (`main.exe --comment-only <before> <after>`).
Conservative fallback: any fetch error, missing OCaml toolchain/binary, or non-zero exit marks
`"commentOnly": false`.

Usage:
  python3 -I dev/review/annotate_comment_only.py <repo> <base_sha> <head_sha> <files_jsonl>
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.parse

MAX_FILES = 20
MAX_LINES = 400


def _eligible(rows, base_sha: str, head_sha: str) -> bool:
    if not rows or not base_sha or not head_sha:
        return False
    if len(rows) > MAX_FILES:
        return False
    total = 0
    for r in rows:
        if r.get("status") != "modified":
            return False
        if not (r.get("path") or "").endswith(".ml"):
            return False
        if "additions" not in r or "deletions" not in r:
            return False
        total += (r.get("additions") or 0) + (r.get("deletions") or 0)
    return total <= MAX_LINES


def _resolve_checker():
    override = os.environ.get("GAMEPILOT_COMMENT_ONLY_BIN")
    if override:
        return override if os.path.isfile(override) else None
    lint_dir = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lint"))
    exe = os.path.join(lint_dir, "_build", "default", "bin", "main.exe")
    build_cmd = None
    if shutil.which("opam"):
        build_cmd = ["opam", "exec", "--", "dune", "build", "./bin/main.exe"]
    elif shutil.which("dune"):
        build_cmd = ["dune", "build", "./bin/main.exe"]
    if build_cmd:
        try:
            subprocess.run(
                build_cmd,
                cwd=lint_dir,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
        except OSError:
            pass
    return exe if os.path.isfile(exe) else None


def _fetch_blob(repo: str, path: str, sha: str) -> bytes:
    quoted = urllib.parse.quote(path, safe="/")
    res = subprocess.run(
        [
            "gh", "api",
            "-H", "Accept: application/vnd.github.raw",
            f"repos/{repo}/contents/{quoted}?ref={sha}",
        ],
        capture_output=True,
        check=True,
    )
    return res.stdout


def _check_pair(checker: str, before: bytes, after: bytes) -> bool:
    with tempfile.TemporaryDirectory() as tmp:
        before_path = os.path.join(tmp, "before.ml")
        after_path = os.path.join(tmp, "after.ml")
        with open(before_path, "wb") as f:
            f.write(before)
        with open(after_path, "wb") as f:
            f.write(after)
        res = subprocess.run(
            [checker, "--comment-only", before_path, after_path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        return res.returncode == 0


def annotate_pr(repo: str, base_sha: str, head_sha: str, files_jsonl: str) -> int:
    try:
        with open(files_jsonl, encoding="utf-8") as f:
            rows = [json.loads(line) for line in f if line.strip()]
    except (OSError, json.JSONDecodeError):
        return 0
    if not _eligible(rows, base_sha, head_sha):
        return 0
    checker = _resolve_checker()
    for r in rows:
        if not checker:
            r["commentOnly"] = False
            continue
        try:
            before = _fetch_blob(repo, r["path"], base_sha)
            after = _fetch_blob(repo, r["path"], head_sha)
            r["commentOnly"] = _check_pair(checker, before, after)
        except (OSError, subprocess.SubprocessError):
            r["commentOnly"] = False
    tmp = files_jsonl + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")
        os.replace(tmp, files_jsonl)
    except OSError:
        try:
            os.remove(tmp)
        except OSError:
            pass
    return 0


def main() -> int:
    args = sys.argv[1:]
    if len(args) == 4:
        return annotate_pr(args[0], args[1], args[2], args[3])
    print(
        "usage: annotate_comment_only.py <repo> <base_sha> <head_sha> <files_jsonl>",
        file=sys.stderr,
    )
    return 2


if __name__ == "__main__":
    sys.exit(main())

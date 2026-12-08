#!/usr/bin/env python3
"""Deterministic rule-audit recipes from .agents/rules/review-rules.md.

Checks repository rules that need no LLM judgment:
  - R6  (hard): no docs/programs/ directory or references in docs/ or src/
  - R8        : record types named rig, driver, handlers, ops, or callbacks in src/**/lib/*.ml{,i}
  - R13       : 3+ consecutive identical events across *.plan.json (excluding id/why)
  - R22       : plan filename convention (NN-slug.plan.json or NN.NN-slug.plan.json, <=5 words)
  - R23 (hard): no third_party/Packages runtime references in src/ (*.ml, *.mli, dune)
  - A5  (hard): no hardcoded machine home paths outside tests
  - A6  (hard): no FireRed ROM paths or SHA-1 hashes outside third_party/

Usage:
  python3 -I dev/review/rule_recipes.py --report [--root DIR]
  python3 -I dev/review/rule_recipes.py --strict [--root DIR]
"""
import argparse
import collections
import json
import os
import pathlib
import re
import sys

SKIP_DIRS = frozenset({
    ".git",
    "_build",
    "build",
    "third_party",
    "node_modules",
    "__pycache__",
})

HARD_RULES = frozenset({"R6", "R23", "A5", "A6"})

RULE_TITLES = {
    "R6": "no docs/programs/ references in docs/ or src/",
    "R8": "record types named rig/driver/handlers/ops/callbacks in src/**/lib/*.ml{,i}",
    "R13": "3+ consecutive identical events across *.plan.json",
    "R22": "plan filename convention (NN-slug / NN.NN-slug, <=5 words)",
    "R23": "no third_party/Packages runtime references in src/",
    "A5": "no hardcoded machine paths outside tests",
    "A6": "no ROM paths or SHA-1 hashes",
}

R8_FORBIDDEN_SUFFIXES = ("rig", "driver", "handlers", "ops", "callbacks")
R8_RECORD_RE = re.compile(r"\btype\s+([a-z_][a-z0-9_]*)\s*=\s*\{")

R22_VALID_RE = re.compile(
    r"^[0-9]{2}(?:\.[0-9]{2})?-[a-z0-9]+(?:-[a-z0-9]+){0,4}\.plan\.json$"
)
R22_ALLOWED_LEGACY = frozenset({"su-01.plan.json", "tt-01.plan.json"})

# Constructed without literal machine paths or ROM extensions so this script never self-matches.
A5_SCAN_ROOTS = ("src", "docs", "dev", "run", "protocol", "daemon")
A5_HOME_EXAMPLE = "/" + "home/example/"
A5_PATH_RE = re.compile(
    "/" + r"Users/|(^|[^$a-zA-Z0-9_])/" + r"home/[a-zA-Z0-9._-]+"
)

A6_ROM_RE = re.compile(r"[A-Za-z0-9_-]+\." + r"gba\b|sha1.*[0-9a-f]{40}", re.IGNORECASE)


def _walk_files(base: pathlib.Path):
    if not base.is_dir():
        return
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for name in sorted(filenames):
            yield pathlib.Path(dirpath) / name


def _read_text_if_not_binary(path: pathlib.Path):
    try:
        raw = path.read_bytes()
    except OSError:
        return None
    if b"\x00" in raw[:8192]:
        return None
    return raw.decode("utf-8", errors="replace")


def _rel(path: pathlib.Path, root: pathlib.Path) -> str:
    return path.relative_to(root).as_posix()


def _is_test_path(rel_path: pathlib.Path) -> bool:
    parts = rel_path.parts
    if "test" in parts or "tests" in parts:
        return True
    name = rel_path.name
    return name.startswith("test_")


def check_r6(root: pathlib.Path) -> list[str]:
    findings = []
    programs_dir = root / "docs" / "programs"
    if programs_dir.is_dir():
        found_any = False
        for path in _walk_files(programs_dir):
            findings.append(f"{_rel(path, root)}: file under docs/programs/")
            found_any = True
        if not found_any:
            findings.append("docs/programs/: directory exists")
    needle = "docs/" + "programs/"
    for sub in ("docs", "src"):
        for path in _walk_files(root / sub):
            text = _read_text_if_not_binary(path)
            if text is None or needle not in text:
                continue
            rel = _rel(path, root)
            for lineno, line in enumerate(text.splitlines(), 1):
                if needle in line:
                    findings.append(f"{rel}:{lineno}: {line.strip()}")
    return findings


def _is_forbidden_r8_name(name: str) -> bool:
    for bad in R8_FORBIDDEN_SUFFIXES:
        if name == bad or name.endswith("_" + bad):
            return True
    return False


def check_r8(root: pathlib.Path) -> list[str]:
    findings = []
    for path in _walk_files(root / "src"):
        rel_path = path.relative_to(root)
        if "lib" not in rel_path.parts or _is_test_path(rel_path):
            continue
        if path.suffix not in (".ml", ".mli"):
            continue
        text = _read_text_if_not_binary(path)
        if text is None:
            continue
        rel = rel_path.as_posix()
        for m in R8_RECORD_RE.finditer(text):
            name = m.group(1)
            if _is_forbidden_r8_name(name):
                lineno = text.count("\n", 0, m.start()) + 1
                findings.append(f"{rel}:{lineno}: type {name} = {{ ... }}")
    return findings


def _plan_files(root: pathlib.Path):
    for path in _walk_files(root / "src" / "games"):
        rel_path = path.relative_to(root)
        if _is_test_path(rel_path):
            continue
        if path.name.endswith(".plan.json"):
            yield path


def check_r13(root: pathlib.Path) -> list[str]:
    seen = collections.defaultdict(set)
    for path in _plan_files(root):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        checkpoint = data.get("checkpoint") if isinstance(data, dict) else None
        events = checkpoint.get("events") if isinstance(checkpoint, dict) else None
        if not isinstance(events, list):
            continue
        normalized = [
            json.dumps(
                {k: v for k, v in ev.items() if k not in ("id", "why")},
                sort_keys=True,
            )
            for ev in events
            if isinstance(ev, dict)
        ]
        rel = _rel(path, root)
        for i in range(len(normalized) - 2):
            seen["|".join(normalized[i : i + 3])].add(rel)
    findings = []
    rows = [
        (sorted(files), seq)
        for seq, files in seen.items()
        if len(files) > 1
    ]
    rows.sort(key=lambda item: (item[0], item[1]))
    for files, seq in rows:
        preview = seq if len(seq) <= 140 else seq[:137] + "..."
        findings.append(f"{', '.join(files)}: {preview}")
    return findings


def check_r22(root: pathlib.Path) -> list[str]:
    findings = []
    for path in _plan_files(root):
        rel_path = path.relative_to(root)
        if "plans" not in rel_path.parts:
            continue
        name = path.name
        if name in R22_ALLOWED_LEGACY:
            continue
        if not R22_VALID_RE.match(name):
            findings.append(rel_path.as_posix())
    return findings


def check_r23(root: pathlib.Path) -> list[str]:
    findings = []
    needle = "third_party/" + "Packages"
    for path in _walk_files(root / "src"):
        rel_path = path.relative_to(root)
        if _is_test_path(rel_path):
            continue
        if path.suffix not in (".ml", ".mli") and path.name != "dune":
            continue
        text = _read_text_if_not_binary(path)
        if text is None or needle not in text:
            continue
        rel = rel_path.as_posix()
        for lineno, line in enumerate(text.splitlines(), 1):
            if needle in line:
                findings.append(f"{rel}:{lineno}: {line.strip()}")
    return findings


def check_a5(root: pathlib.Path) -> list[str]:
    findings = []
    for sub in A5_SCAN_ROOTS:
        for path in _walk_files(root / sub):
            rel_path = path.relative_to(root)
            if _is_test_path(rel_path):
                continue
            text = _read_text_if_not_binary(path)
            if text is None:
                continue
            rel = rel_path.as_posix()
            for lineno, line in enumerate(text.splitlines(), 1):
                if A5_HOME_EXAMPLE in line:
                    continue
                if A5_PATH_RE.search(line):
                    findings.append(f"{rel}:{lineno}: {line.strip()}")
    return findings


def check_a6(root: pathlib.Path) -> list[str]:
    findings = []
    for path in _walk_files(root):
        rel = _rel(path, root)
        text = _read_text_if_not_binary(path)
        if text is None:
            continue
        for lineno, line in enumerate(text.splitlines(), 1):
            if A6_ROM_RE.search(line):
                findings.append(f"{rel}:{lineno}: {line.strip()}")
    return findings


CHECKS = (
    ("R6", check_r6),
    ("R8", check_r8),
    ("R13", check_r13),
    ("R22", check_r22),
    ("R23", check_r23),
    ("A5", check_a5),
    ("A6", check_a6),
)


def run_all(root: pathlib.Path) -> dict[str, list[str]]:
    return {rule: fn(root) for rule, fn in CHECKS}


def print_report(results: dict[str, list[str]]) -> None:
    total = 0
    hard_total = 0
    for rule, _ in CHECKS:
        items = results[rule]
        total += len(items)
        tag = "hard" if rule in HARD_RULES else "advisory"
        if rule in HARD_RULES:
            hard_total += len(items)
        title = RULE_TITLES[rule]
        if not items:
            print(f"[{rule} {tag}] {title}: clean")
        else:
            print(f"[{rule} {tag}] {title} ({len(items)}):")
            for item in items:
                print(f"  {item}")
    print(f"Summary: {total} finding(s) ({hard_total} hard-invariant).")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description="Run deterministic rule-audit recipes from review-rules.md."
    )
    parser.add_argument(
        "--root",
        default=".",
        help="Repository root to scan (default: current directory).",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="Print grouped findings and exit 0 (default).",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Exit 1 if any hard-invariant rule (R6, R23, A5, A6) has findings.",
    )
    args = parser.parse_args(argv)
    root = pathlib.Path(args.root).resolve()
    results = run_all(root)
    print_report(results)
    if args.strict:
        hard_hits = sum(len(results[r]) for r in HARD_RULES)
        return 1 if hard_hits > 0 else 0
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""Lint *.plan.json files for overly long JSON lists.

Default caps:
  - $.checkpoint.events: max 25 items
  - waypoint routes (*.route, *.route.offsets): max 40 items
  - Team Star barrage stops (*.lets_go_stops): max 30 items
  - any other JSON list: max 20 items

Existing lists above the cap are ratcheted in dev/lint/plan_json_lint_exceptions.conf
(format: "<path> <json_path> <max_len> <reason>"). A waived list may not grow
past its waived length, and stale waivers (no longer exceeding the default cap)
are reported as errors so the list only shrinks.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import sys
from typing import Any

DEFAULT_MAX_LEN = 20
EVENTS_MAX_LEN = 25
EVENTS_PATH = "$.checkpoint.events"
ROUTE_MAX_LEN = 40
ROUTE_SUFFIXES = (".route", ".route.offsets")
LETS_GO_STOPS_MAX_LEN = 30
LETS_GO_STOPS_SUFFIX = ".lets_go_stops"


def default_cap_for(json_path: str) -> int:
    if json_path == EVENTS_PATH:
        return EVENTS_MAX_LEN
    if json_path.endswith(ROUTE_SUFFIXES):
        return ROUTE_MAX_LEN
    if json_path.endswith(LETS_GO_STOPS_SUFFIX):
        return LETS_GO_STOPS_MAX_LEN
    return DEFAULT_MAX_LEN


def iter_lists(obj: Any, path: str = "$"):
    if isinstance(obj, list):
        yield path, len(obj)
        for i, item in enumerate(obj):
            yield from iter_lists(item, f"{path}[{i}]")
    elif isinstance(obj, dict):
        for key, value in obj.items():
            yield from iter_lists(value, f"{path}.{key}")


def parse_exceptions(text: str) -> tuple[dict[tuple[str, str], int], list[str]]:
    waivers: dict[tuple[str, str], int] = {}
    errors: list[str] = []
    for lineno, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 3)
        if len(parts) < 4:
            errors.append(
                f"exceptions:{lineno}: expected '<file> <json_path> <max_len> <reason>'"
            )
            continue
        rel_path, json_path, max_str, _reason = parts
        try:
            max_len = int(max_str)
        except ValueError:
            errors.append(f"exceptions:{lineno}: invalid max_len {max_str!r}")
            continue
        key = (rel_path, json_path)
        if key in waivers:
            errors.append(f"exceptions:{lineno}: duplicate waiver for {rel_path} {json_path}")
            continue
        waivers[key] = max_len
    return waivers, errors


def check_plans(
    root: pathlib.Path,
    plan_paths: list[pathlib.Path],
    waivers: dict[tuple[str, str], int],
) -> list[str]:
    findings: list[str] = []
    used: set[tuple[str, str]] = set()
    for plan in sorted(plan_paths):
        rel = plan.relative_to(root).as_posix()
        try:
            data = json.loads(plan.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            findings.append(f"{rel}: failed to parse JSON: {exc}")
            continue
        for json_path, length in iter_lists(data):
            cap = default_cap_for(json_path)
            if length <= cap:
                continue
            key = (rel, json_path)
            if key in waivers:
                used.add(key)
                if length > waivers[key]:
                    findings.append(
                        f"{rel}: {json_path} has {length} items "
                        f"(exceeds waived limit {waivers[key]})"
                    )
            else:
                findings.append(
                    f"{rel}: {json_path} has {length} items (max {cap})"
                )
    for rel, json_path in sorted(set(waivers) - used):
        findings.append(
            f"stale waiver: {rel} {json_path} no longer exceeds default cap"
        )
    return findings


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root", type=pathlib.Path, default=pathlib.Path("."),
        help="Repository root directory",
    )
    parser.add_argument(
        "--exceptions",
        type=pathlib.Path,
        default=pathlib.Path("dev/lint/plan_json_lint_exceptions.conf"),
        help="Exceptions / ratchet file",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    exc_path = (
        args.exceptions if args.exceptions.is_absolute() else root / args.exceptions
    )
    waivers: dict[tuple[str, str], int] = {}
    if exc_path.exists():
        waivers, parse_errors = parse_exceptions(exc_path.read_text(encoding="utf-8"))
        if parse_errors:
            for err in parse_errors:
                print(err, file=sys.stderr)
            return 1
    plans = [
        p
        for p in (root / "src").rglob("*.plan.json")
        if "_build" not in p.relative_to(root).parts
    ]
    findings = check_plans(root, plans, waivers)
    if findings:
        for f in findings:
            print(f, file=sys.stderr)
        print(f"lint_plan_json: {len(findings)} finding(s)", file=sys.stderr)
        return 1
    print(f"lint_plan_json: ok ({len(plans)} plan(s), {len(waivers)} waiver(s))")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

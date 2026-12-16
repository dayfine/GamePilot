#!/usr/bin/env python3
"""Lint src/games/**/readers/test/ directory layouts for scene-organized tests.

Rules checked per game's readers/test/ directory:
  1. No stray image files (.jpg, .jpeg, .png) directly inside readers/test/.
  2. No image files inside top-level directories outside scenes/, images/,
     and fixtures/.
  3. Under scenes/, every file must live at scenes/<theme>/<frame>.<ext> with
     a lowercase theme name matching [a-z0-9][a-z0-9_-]* and extension in
     {.jpg, .jpeg, .png}. No files directly under scenes/, no nested
     subdirectories under scenes/<theme>/, and no empty theme directories.
  4. No duplicate scene images within a game's scenes/ (exact SHA-1 check).
  5. When scenes/ contains images, fixtures/scenes.probes.jsonl must exist and
     cover the exact set of scenes/<theme>/<frame>.<ext> files (no missing
     frames, no duplicate or stale entries). Any stale entries in an existing
     fixtures/scenes.probes.jsonl are also rejected.
  6. Every fixtures/<theme>.shifted.probes.jsonl must correspond to an
     existing scenes/<theme>/ (unless legacy images/ is still present). When
     scenes/<theme>/ exists, every unshifted frame referenced in the shifted
     fixture must exist in scenes/<theme>/.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import sys

ALLOWED_IMAGE_EXTS = frozenset({".jpg", ".jpeg", ".png"})
KNOWN_TOP_DIRS = frozenset({"scenes", "images", "fixtures"})
THEME_RE = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
SHIFTED_SUFFIX = ".shifted.probes.jsonl"


def _is_image_file(path: pathlib.Path) -> bool:
    return path.is_file() and path.suffix.lower() in ALLOWED_IMAGE_EXTS


def _rel(root: pathlib.Path, path: pathlib.Path) -> str:
    return path.relative_to(root).as_posix()


def _unshifted_frame_name(image: str, theme: str) -> str | None:
    """Strip optional './', leading '<shift>/', and optional '<theme>/'."""
    cleaned = image[2:] if image.startswith("./") else image
    parts = cleaned.split("/")
    if len(parts) < 2 or not parts[0] or parts[0] in (".", ".."):
        return None
    rest = parts[1:]
    if len(rest) == 2 and rest[0] == theme:
        return rest[1]
    if len(rest) == 1 and rest[0]:
        return rest[0]
    return None


def _parse_probe_jsonl(
    root: pathlib.Path, fixture_path: pathlib.Path
) -> tuple[list[tuple[int, str]], list[str]]:
    """Return ([(lineno, image), ...], findings) for a probes JSONL file."""
    rel = _rel(root, fixture_path)
    entries: list[tuple[int, str]] = []
    findings: list[str] = []
    try:
        text = fixture_path.read_text(encoding="utf-8")
    except OSError as exc:
        return [], [f"{rel}: failed to read fixture: {exc}"]
    for lineno, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except json.JSONDecodeError as exc:
            findings.append(f"{rel}:{lineno}: invalid JSON: {exc}")
            continue
        if not isinstance(obj, dict) or not isinstance(obj.get("image"), str):
            findings.append(f"{rel}:{lineno}: expected JSON object with string 'image'")
            continue
        entries.append((lineno, obj["image"]))
    return entries, findings


def _check_scenes_dir(
    root: pathlib.Path, scenes_dir: pathlib.Path
) -> tuple[dict[str, set[str]], set[str], list[str]]:
    """Validate scenes/ layout and SHA-1 uniqueness.

    Returns (frames_by_theme, all_scene_keys, findings) where each scene key is
    '<theme>/<filename>'.
    """
    findings: list[str] = []
    frames_by_theme: dict[str, set[str]] = {}
    all_keys: set[str] = set()
    seen_sha1: dict[str, str] = {}

    if not scenes_dir.exists():
        return frames_by_theme, all_keys, findings
    if not scenes_dir.is_dir():
        findings.append(f"{_rel(root, scenes_dir)}: scenes must be a directory")
        return frames_by_theme, all_keys, findings

    for entry in sorted(scenes_dir.iterdir()):
        rel_entry = _rel(root, entry)
        if not entry.is_dir():
            findings.append(
                f"{rel_entry}: file directly in scenes/; "
                "expected scenes/<theme>/<frame>.<ext>"
            )
            continue
        theme = entry.name
        if not THEME_RE.match(theme):
            findings.append(
                f"{rel_entry}: invalid theme name {theme!r} "
                "(expected lowercase [a-z0-9][a-z0-9_-]*)"
            )
        theme_frames: set[str] = set()
        for child in sorted(entry.iterdir()):
            rel_child = _rel(root, child)
            if child.is_dir():
                findings.append(
                    f"{rel_child}: nested directory under scenes/{theme}/; "
                    "expected flat scenes/<theme>/<frame>.<ext>"
                )
                continue
            if child.suffix not in ALLOWED_IMAGE_EXTS:
                findings.append(
                    f"{rel_child}: unsupported file in scenes/{theme}/ "
                    "(expected lowercase .jpg, .jpeg, or .png)"
                )
                continue
            key = f"{theme}/{child.name}"
            theme_frames.add(child.name)
            all_keys.add(key)
            digest = hashlib.sha1(child.read_bytes()).hexdigest()
            if digest in seen_sha1:
                findings.append(
                    f"{rel_child}: duplicate scene image (same SHA-1 as {seen_sha1[digest]})"
                )
            else:
                seen_sha1[digest] = rel_child
        if not theme_frames:
            findings.append(f"{rel_entry}: empty theme directory")
        frames_by_theme[theme] = theme_frames

    return frames_by_theme, all_keys, findings


def _check_scenes_fixture(
    root: pathlib.Path,
    fixtures_dir: pathlib.Path,
    scene_keys: set[str],
) -> list[str]:
    findings: list[str] = []
    scenes_fixture = fixtures_dir / "scenes.probes.jsonl"
    if not scenes_fixture.exists():
        if scene_keys:
            findings.append(
                f"{_rel(root, scenes_fixture)}: missing fixture for "
                f"{len(scene_keys)} scene image(s)"
            )
        return findings

    entries, parse_findings = _parse_probe_jsonl(root, scenes_fixture)
    findings.extend(parse_findings)
    rel_fixture = _rel(root, scenes_fixture)
    seen: set[str] = set()
    for lineno, image in entries:
        key = image[2:] if image.startswith("./") else image
        if key in seen:
            findings.append(f"{rel_fixture}:{lineno}: duplicate entry for {key}")
            continue
        seen.add(key)
    for missing in sorted(scene_keys - seen):
        findings.append(f"{rel_fixture}: missing scene frame {missing}")
    for stale in sorted(seen - scene_keys):
        findings.append(
            f"{rel_fixture}: stale entry {stale} (no matching file under scenes/)"
        )
    return findings


def _check_shifted_fixtures(
    root: pathlib.Path,
    test_dir: pathlib.Path,
    fixtures_dir: pathlib.Path,
    frames_by_theme: dict[str, set[str]],
) -> list[str]:
    findings: list[str] = []
    if not fixtures_dir.is_dir():
        return findings
    has_legacy_images = (test_dir / "images").is_dir()
    for path in sorted(fixtures_dir.iterdir()):
        if not path.is_file() or not path.name.endswith(SHIFTED_SUFFIX):
            continue
        stem = path.name[: -len(SHIFTED_SUFFIX)]
        rel_path = _rel(root, path)
        if stem in frames_by_theme:
            entries, parse_findings = _parse_probe_jsonl(root, path)
            findings.extend(parse_findings)
            valid_frames = frames_by_theme[stem]
            for lineno, image in entries:
                frame = _unshifted_frame_name(image, stem)
                if frame is None:
                    findings.append(
                        f"{rel_path}:{lineno}: expected '<shift>/<frame>' path, got {image!r}"
                    )
                elif frame not in valid_frames:
                    findings.append(
                        f"{rel_path}:{lineno}: stale shifted entry {image!r} "
                        f"(no matching file in scenes/{stem}/)"
                    )
        elif not has_legacy_images:
            findings.append(
                f"{rel_path}: shifted fixture has no matching scenes/{stem}/ directory"
            )
    return findings


def check_reader_test_dir(root: pathlib.Path, test_dir: pathlib.Path) -> list[str]:
    """Validate one src/games/**/readers/test/ directory."""
    findings: list[str] = []

    for entry in sorted(test_dir.iterdir()):
        if _is_image_file(entry):
            findings.append(
                f"{_rel(root, entry)}: stray image file directly in readers/test/; "
                "place under scenes/<theme>/"
            )
        elif entry.is_dir() and entry.name not in KNOWN_TOP_DIRS:
            stray = sorted(p for p in entry.rglob("*") if _is_image_file(p))
            if stray:
                findings.append(
                    f"{_rel(root, entry)}: image files outside scenes/ or images/ "
                    f"(e.g. {_rel(root, stray[0])})"
                )

    frames_by_theme, scene_keys, scene_findings = _check_scenes_dir(
        root, test_dir / "scenes"
    )
    findings.extend(scene_findings)

    fixtures_dir = test_dir / "fixtures"
    findings.extend(_check_scenes_fixture(root, fixtures_dir, scene_keys))
    findings.extend(
        _check_shifted_fixtures(root, test_dir, fixtures_dir, frames_by_theme)
    )
    return findings


def find_reader_test_dirs(root: pathlib.Path) -> list[pathlib.Path]:
    games_dir = root / "src" / "games"
    if not games_dir.is_dir():
        return []
    return sorted(
        p
        for p in games_dir.rglob("test")
        if p.is_dir()
        and p.parent.name == "readers"
        and "_build" not in p.relative_to(root).parts
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=pathlib.Path,
        default=pathlib.Path("."),
        help="Repository root directory",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    test_dirs = find_reader_test_dirs(root)
    findings: list[str] = []
    for test_dir in test_dirs:
        findings.extend(check_reader_test_dir(root, test_dir))
    if findings:
        for finding in findings:
            print(finding, file=sys.stderr)
        print(f"lint_reader_scenes: {len(findings)} finding(s)", file=sys.stderr)
        return 1
    print(f"lint_reader_scenes: ok ({len(test_dirs)} readers/test dir(s))")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

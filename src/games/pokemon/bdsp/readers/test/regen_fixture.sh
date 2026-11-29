#!/bin/sh
# Remakes fixtures/battle.probes.jsonl from images/battle/: console A's battle
# captures (2026-11-27 Kyogre runs, 2026-11-29 Latios run), redacted by
# dev/reader_fixtures/redact_frame.py to the action menu, its cursor and the
# medicine prompt's boxes, probed by the daemon's probe_images on the whole
# frame. Also fixtures/battle.shifted.probes.jsonl: every capture again with
# its colors shifted as another capture card might show them, by
# dev/reader_fixtures/shift_frame.py (brightness times 0.9 and 1.1, one channel
# plus or minus 12, 10% toward mid-grey), named <shift>/<image>.
# Likewise fixtures/status.probes.jsonl and status.shifted.probes.jsonl from
# images/status/: the foe's status pill box only, redacted the same way (a
# 2026-11-29 Latios capture asleep, a 2026-11-27 Groudon capture healthy, and
# the Latios capture's pill recoloured as Paralysis by
# dev/reader_fixtures/bdsp_status_badge.py).
# Likewise fixtures/catch.probes.jsonl and catch.shifted.probes.jsonl from
# images/catch/: the post-battle EXP panel's three boxes only (2026-11-29
# console A Latios runs: the panel after the catch, and as screens that must
# not read as it the caught dialog and a ball shake, both 640x360 run frames
# scaled to 1920x1080, and the Electrode lead's action menu).
# shift_frame.py needs Pillow ($SHIFT_PYTHON, default python3; e.g.
# "uv run --with pillow python3").
#
#   sh games/pokemon/bdsp/readers/test/regen_fixture.sh
#
# run from src/, with probe_images at $PROBE_IMAGES (default the repo's
# daemon/build/probe_images).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../../../../.." && pwd)
PROBE_IMAGES=${PROBE_IMAGES:-$SRC/../daemon/build/probe_images}
SHIFT_PYTHON=${SHIFT_PYTHON:-python3}
SHIFT_FRAME=$SRC/../dev/reader_fixtures/shift_frame.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
spec=$work/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe) >"$spec"
(cd "$HERE/images/battle" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/battle.probes.jsonl"
(cd "$HERE/images/battle" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted" ./*.png)
(cd "$work/shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/battle.shifted.probes.jsonl"
(cd "$HERE/images/status" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/status.probes.jsonl"
(cd "$HERE/images/status" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/status-shifted" ./*.png)
(cd "$work/status-shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/status.shifted.probes.jsonl"
(cd "$HERE/images/catch" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/catch.probes.jsonl"
(cd "$HERE/images/catch" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/catch-shifted" ./*.png)
(cd "$work/catch-shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/catch.shifted.probes.jsonl"

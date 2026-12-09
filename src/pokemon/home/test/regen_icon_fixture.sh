#!/bin/sh
# Remakes fixtures/icons.probes.jsonl.gz from images/icons-box-*.png: HOME
# boxes connected to Scarlet (2026-12-09), redacted to the box counter, the
# slots and the icon windows as images/README.md says, probed by the daemon's
# probe_images on the whole frame (native) with write_icon_probe_spec.exe's
# probes and the counter's templates from pokemon/home/assets. Also
# fixtures/icons.shifted.probes.jsonl.gz: box 261 again with its colours
# shifted as another capture card might show them, by
# dev/reader_fixtures/shift_frame.py, named <shift>/<image>. shift_frame.py
# needs Pillow ($SHIFT_PYTHON, default python3).
#
#   sh pokemon/home/test/regen_icon_fixture.sh
#
# run from src/, with probe_images at $PROBE_IMAGES (default the repo's
# daemon/build/probe_images).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../../.." && pwd)
PROBE_IMAGES=${PROBE_IMAGES:-$SRC/../daemon/build/probe_images}
SHIFT_PYTHON=${SHIFT_PYTHON:-python3}
SHIFT_FRAME=$SRC/../dev/reader_fixtures/shift_frame.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/spec" "$work/shifted"
(cd "$SRC" && dune exec pokemon/home/test/write_icon_probe_spec.exe) >"$work/spec/spec.json"
cp "$SRC"/pokemon/home/assets/*.png "$work/spec/"
(cd "$HERE/images" && "$PROBE_IMAGES" --spec "$work/spec/spec.json" --viewport native ./icons-box-*.png) |
    gzip -9n >"$HERE/fixtures/icons.probes.jsonl.gz"
(cd "$HERE/images" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted" ./icons-box-261.png)
(cd "$work/shifted" && "$PROBE_IMAGES" --spec "$work/spec/spec.json" --viewport native ./*/*.png) |
    gzip -9n >"$HERE/fixtures/icons.shifted.probes.jsonl.gz"

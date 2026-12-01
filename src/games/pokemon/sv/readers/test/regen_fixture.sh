#!/bin/sh
# Remakes fixtures/radar.probes.jsonl: every frame in images/radar (console A's
# Violet outside the player's house, 2026-11-30, the camera turned by the
# right stick between frames, and one frame with no minimap; each redacted to
# the radar's box by dev/reader_fixtures/redact_frame.py) probed by the
# daemon's probe_images on the native viewport with Radar_north's probe
# (write_probe_spec.exe radar), its template copied beside the spec. And
# fixtures/radar.shifted.probes.jsonl: every such frame again with its colors
# shifted as another capture card might show them, by
# dev/reader_fixtures/shift_frame.py (brightness times 0.9 and 1.1, one channel
# plus or minus 12, 10% toward mid-grey), named <shift>/<image>. shift_frame.py
# needs Pillow ($SHIFT_PYTHON, default python3; e.g. "uv run --with pillow
# python3").
#
#   sh games/pokemon/sv/readers/test/regen_fixture.sh   (from src/)
#
# PROBE_IMAGES: the daemon's tool (default ../daemon/build/probe_images).
set -eu
here=games/pokemon/sv/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
shift_python=${SHIFT_PYTHON:-python3}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
mkdir -p "$here/fixtures" "$work/shifted"
for dir in "$work" "$work/shifted"; do
  cp games/pokemon/sv/assets/templates/direction_north.png "$dir"
  "_build/default/$here/write_probe_spec.exe" radar > "$dir/spec.json"
done
cp "$here"/images/radar/*.jpg "$work"
(cd "$work" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/radar.probes.jsonl"
(cd "$here/images/radar" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$work/shifted" $(ls *.jpg))
(cd "$work/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/radar.shifted.probes.jsonl"

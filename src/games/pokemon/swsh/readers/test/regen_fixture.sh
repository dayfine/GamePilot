#!/bin/sh
# Remakes the readers' fixtures using the daemon's probe_images on the native
# viewport:
# - fixtures/menus.probes.jsonl from images/menus/*.jpg (Shield console B
#   captures, JPEG quality 80 at 1080p);
# - fixtures/wooloo.probes.jsonl from images/wooloo/*.jpg (Turffield's Gym
#   mission: 1080p captures at JPEG quality 80 and 640x360 run frames), and
#   fixtures/wooloo_mat.probes.jsonl, the mat's probe on the same frames,
#   fixtures/hay_bales.probes.jsonl, the bales' probe on the same frames, and
#   fixtures/wooloo.shifted.probes.jsonl from the same frames with their
#   colours shifted by dev/reader_fixtures/shift_frame.py, which needs Pillow
#   ($SHIFT_PYTHON, default python3; e.g. "uv run --with pillow python3");
# - fixtures/pens.probes.jsonl from images/pens/*.jpg (640x360 run frames of
#   the herd: the last pen's mat, a pen done, bright dirt, the bales'
#   cutscene), with the Wooloo, mat and bales probes.
#
#   sh games/pokemon/swsh/readers/test/regen_fixture.sh   (from src/)
set -eu
here=games/pokemon/swsh/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
shift_python=${SHIFT_PYTHON:-python3}
repo=$(cd .. && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
mkdir -p "$here/fixtures" "$work/menus" "$work/wooloo" "$work/pens"
cp "$here"/images/menus/*.jpg "$work/menus"
"_build/default/$here/write_probe_spec.exe" > "$work/menus.json"
(cd "$work/menus" && "$tool" --spec ../menus.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/menus.probes.jsonl"
cp "$here"/images/wooloo/*.jpg "$work/wooloo"
"_build/default/$here/write_probe_spec.exe" wooloo > "$work/wooloo.json"
(cd "$work/wooloo" && "$tool" --spec ../wooloo.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/wooloo.probes.jsonl"
"_build/default/$here/write_probe_spec.exe" wooloo_mat > "$work/wooloo_mat.json"
(cd "$work/wooloo" && "$tool" --spec ../wooloo_mat.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/wooloo_mat.probes.jsonl"
"_build/default/$here/write_probe_spec.exe" hay_bales > "$work/hay_bales.json"
(cd "$work/wooloo" && "$tool" --spec ../hay_bales.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/hay_bales.probes.jsonl"
cp "$here"/images/pens/*.jpg "$work/pens"
"_build/default/$here/write_probe_spec.exe" pens > "$work/pens.json"
(cd "$work/pens" && "$tool" --spec ../pens.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/pens.probes.jsonl"
frames=$(cd "$work/wooloo" && ls *.jpg)
# shellcheck disable=SC2086
(cd "$work/wooloo" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" ../shifted $frames)
images=$(cd "$work/shifted" && for s in *; do for f in $frames; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/shifted" && "$tool" --spec ../wooloo.json --viewport native $images) \
  > "$here/fixtures/wooloo.shifted.probes.jsonl"

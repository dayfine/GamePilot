#!/bin/sh
# Remakes the readers' fixtures using the daemon's probe_images on the native
# viewport:
# - fixtures/menus.probes.jsonl from images/menus/*.jpg (Shield console B
#   captures, JPEG quality 80 at 1080p, and 640x360 run frames of Motostoke
#   Stadium's dome), and fixtures/menus.shifted.probes.jsonl from the X menu
#   and dome frames colour-shifted;
# - fixtures/wooloo.probes.jsonl from images/wooloo/*.jpg (Turffield's Gym
#   mission: 1080p captures at JPEG quality 80 and 640x360 run frames), and
#   fixtures/wooloo_mat.probes.jsonl, the mat's probe on the same frames,
#   fixtures/hay_bales.probes.jsonl, the bales' probe on the same frames, and
#   fixtures/wooloo.shifted.probes.jsonl from the same frames with their
#   colours shifted by dev/reader_fixtures/shift_frame.py, which needs Pillow
#   ($SHIFT_PYTHON, default python3; e.g. "uv run --with pillow python3");
# - fixtures/pens.probes.jsonl from images/pens/*.jpg (640x360 run frames of
#   the herd: the last pen's mat, a pen done, bright dirt, the bales'
#   cutscene), with the Wooloo, mat and bales probes;
# - fixtures/board.probes.jsonl, the count board's dark blobs on
#   images/board/*.jpg (1080p captures at JPEG quality 80: the board from the
#   pen's middle and south, at a slant from the west wall and from the east,
#   cut at the top, a shadow without it, and two Wooloo frames, count-00 and
#   count-16, each kept only around the board or
#   the shadow, 10 px more each side, the rest flat mid-grey, saved as optimized
#   progressive JPEG);
#   fixtures/board.gray.probes.jsonl, the grey probes of each frame's
#   candidates; and fixtures/board.shifted.probes.jsonl, the dark blobs with
#   the frames' colours shifted.
# - fixtures/y_comm.probes.jsonl from images/y_comm/*.jpg (640x360 run frames,
#   free-* with the Y-Comm icon, not-* without free control), and
#   fixtures/y_comm.shifted.probes.jsonl from the same frames colour-shifted.
# - fixtures/area_banner.probes.jsonl from images/area_banner/*.jpg (640x360
#   run frames, <area>-<n> with the settled banner, not-* without it or with
#   it sliding in or fading out), and fixtures/area_banner.shifted.probes.jsonl
#   from the same frames colour-shifted.
# - fixtures/cup_lane.probes.jsonl from images/cup_lane/*.jpg (640x360 run
#   frames of the Stow-on-Side Gym mission's teacup, lane-* in the course's
#   right lane or its top bend, not-* elsewhere in the course), and
#   fixtures/cup_lane.shifted.probes.jsonl from the same frames
#   colour-shifted.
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
menu_frames="main-menu.jpg menu-on-options.jpg motostoke-dome.jpg motostoke-dome-above-200.jpg"
# shellcheck disable=SC2086
(cd "$work/menus" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" ../menus_shifted $menu_frames)
images=$(cd "$work/menus_shifted" && for s in *; do for f in $menu_frames; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/menus_shifted" && "$tool" --spec ../menus.json --viewport native $images) \
  > "$here/fixtures/menus.shifted.probes.jsonl"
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
mkdir -p "$work/board"
cp "$here"/images/board/*.jpg "$work/board"
"_build/default/$here/write_probe_spec.exe" wooloo_board > "$work/board.json"
(cd "$work/board" && "$tool" --spec ../board.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/board.probes.jsonl"
: > "$here/fixtures/board.gray.probes.jsonl"
for f in $(cd "$here/images/board" && ls *.jpg); do
  "_build/default/$here/write_probe_spec.exe" wooloo_board_gray \
    "$here/fixtures/board.probes.jsonl" "$f" > "$work/board-gray.json"
  (cd "$work/board" && "$tool" --spec ../board-gray.json --viewport native "$f") \
    >> "$here/fixtures/board.gray.probes.jsonl"
done
board_images=$(cd "$here/images/board" && ls *.jpg)
# shellcheck disable=SC2086
(cd "$here/images/board" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" "$work/board-shifted" $board_images)
images=$(cd "$work/board-shifted" && for s in *; do for f in $board_images; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/board-shifted" && "$tool" --spec ../board.json --viewport native $images) \
  > "$here/fixtures/board.shifted.probes.jsonl"
mkdir -p "$work/y_comm"
cp "$here"/images/y_comm/*.jpg "$work/y_comm"
"_build/default/$here/write_probe_spec.exe" y_comm > "$work/y_comm.json"
(cd "$work/y_comm" && "$tool" --spec ../y_comm.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/y_comm.probes.jsonl"
y_comm_frames=$(cd "$work/y_comm" && ls *.jpg)
# shellcheck disable=SC2086
(cd "$work/y_comm" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" ../y_comm_shifted $y_comm_frames)
images=$(cd "$work/y_comm_shifted" && for s in *; do for f in $y_comm_frames; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/y_comm_shifted" && "$tool" --spec ../y_comm.json --viewport native $images) \
  > "$here/fixtures/y_comm.shifted.probes.jsonl"
mkdir -p "$work/area_banner"
cp "$here"/images/area_banner/*.jpg "$work/area_banner"
"_build/default/$here/write_probe_spec.exe" area_banner > "$work/area_banner.json"
(cd "$work/area_banner" && "$tool" --spec ../area_banner.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/area_banner.probes.jsonl"
banner_frames=$(cd "$work/area_banner" && ls *.jpg)
# shellcheck disable=SC2086
(cd "$work/area_banner" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" ../area_banner_shifted $banner_frames)
images=$(cd "$work/area_banner_shifted" && for s in *; do for f in $banner_frames; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/area_banner_shifted" && "$tool" --spec ../area_banner.json --viewport native $images) \
  > "$here/fixtures/area_banner.shifted.probes.jsonl"
mkdir -p "$work/cup_lane"
cp "$here"/images/cup_lane/*.jpg "$work/cup_lane"
"_build/default/$here/write_probe_spec.exe" cup_lane > "$work/cup_lane.json"
(cd "$work/cup_lane" && "$tool" --spec ../cup_lane.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/cup_lane.probes.jsonl"
cup_frames=$(cd "$work/cup_lane" && ls *.jpg)
# shellcheck disable=SC2086
(cd "$work/cup_lane" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" ../cup_lane_shifted $cup_frames)
images=$(cd "$work/cup_lane_shifted" && for s in *; do for f in $cup_frames; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/cup_lane_shifted" && "$tool" --spec ../cup_lane.json --viewport native $images) \
  > "$here/fixtures/cup_lane.shifted.probes.jsonl"

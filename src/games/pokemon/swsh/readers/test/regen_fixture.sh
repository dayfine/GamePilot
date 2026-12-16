#!/bin/sh
# Remakes the readers' fixtures using the daemon's probe_images on the native
# viewport:
# - fixtures/scenes.probes.jsonl from every whole-frame scene under
#   scenes/<theme>/*.jpg (area_banner, cup_lane, menus, pens, wooloo, y_comm)
#   probed with every SwSh scene reader's probes (write_probe_spec.exe scenes):
#   - scenes/menus/*.jpg: Shield console B captures (JPEG quality 80 at 1080p)
#     and 640x360 run frames of Motostoke Stadium's dome;
#   - scenes/wooloo/*.jpg: Turffield's Gym mission (1080p captures at JPEG
#     quality 80 and 640x360 run frames);
#   - scenes/pens/*.jpg: 640x360 run frames of the herd (the last pen's mat, a
#     pen done, bright dirt, the bales' cutscene);
#   - scenes/y_comm/*.jpg: 640x360 run frames (free-* with the Y-Comm icon,
#     not-* without free control);
#   - scenes/area_banner/*.jpg: 640x360 run frames (<area>-<n> with the settled
#     banner, not-* without it or with it sliding in or fading out);
#   - scenes/cup_lane/*.jpg: 640x360 run frames of the Stow-on-Side Gym
#     mission's teacup (lane-* in the course's right lane or its top bend,
#     not-* elsewhere in the course).
# - Per-theme shifted fixtures (fixtures/<theme>.shifted.probes.jsonl) for
#   menus (the X menu and dome frames), wooloo, y_comm, area_banner, and
#   cup_lane, with their colours shifted by dev/reader_fixtures/shift_frame.py,
#   which needs Pillow ($SHIFT_PYTHON, default python3; e.g.
#   "uv run --with pillow python3").
# - fixtures/board.probes.jsonl, the count board's dark blobs on
#   images/board/*.jpg (redacted single-reader 1080p captures at JPEG quality
#   80, each kept only around the board or the shadow, 10 px more each side,
#   the rest flat mid-grey, saved as optimized progressive JPEG);
#   fixtures/board.gray.probes.jsonl, the grey probes of each frame's
#   candidates; and fixtures/board.shifted.probes.jsonl, the dark blobs with
#   the frames' colours shifted.
#
#   sh games/pokemon/swsh/readers/test/regen_fixture.sh   (from src/)
set -eu
here=games/pokemon/swsh/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
case "$tool" in
  /*) ;;
  *) tool=$(cd "$(dirname "$tool")" && pwd)/$(basename "$tool") ;;
esac
shift_python=${SHIFT_PYTHON:-python3}
repo=$(cd .. && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
spec_exe="$repo/src/_build/default/$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"

# All whole-frame scenes probed with all scene readers.
"$spec_exe" scenes > "$work/scenes.json"
scene_images=$(cd "$here/scenes" && LC_ALL=C ls */*.jpg)
# shellcheck disable=SC2086
(cd "$here/scenes" && "$tool" --spec "$work/scenes.json" --viewport native $scene_images) \
  > "$here/fixtures/scenes.probes.jsonl"

# Shifted fixtures for themes that test colour-shift invariance.
shift_theme() {
  theme=$1
  spec_arg=$2
  shift 2
  "$spec_exe" "$spec_arg" > "$work/$theme.json"
  mkdir -p "$work/${theme}_shifted"
  if [ "$#" -gt 0 ]; then
    frames="$*"
  else
    frames=$(cd "$here/scenes/$theme" && LC_ALL=C ls *.jpg)
  fi
  # shellcheck disable=SC2086
  (cd "$here/scenes/$theme" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" \
    "$work/${theme}_shifted" $frames)
  images=$(cd "$work/${theme}_shifted" && for s in *; do for f in $frames; do echo "$s/$f"; done; done)
  # shellcheck disable=SC2086
  (cd "$work/${theme}_shifted" && "$tool" --spec "$work/$theme.json" --viewport native $images) \
    > "$here/fixtures/$theme.shifted.probes.jsonl"
}

shift_theme menus menus \
  main-menu.jpg menu-on-options.jpg motostoke-dome.jpg motostoke-dome-above-200.jpg
shift_theme wooloo wooloo
shift_theme y_comm y_comm
shift_theme area_banner area_banner
shift_theme cup_lane cup_lane

# Redacted single-reader count-board crops (stay under images/board/).
mkdir -p "$work/board"
cp "$here"/images/board/*.jpg "$work/board"
"$spec_exe" wooloo_board > "$work/board.json"
(cd "$work/board" && "$tool" --spec "$work/board.json" --viewport native $(LC_ALL=C ls *.jpg)) \
  > "$here/fixtures/board.probes.jsonl"
: > "$here/fixtures/board.gray.probes.jsonl"
for f in $(cd "$here/images/board" && LC_ALL=C ls *.jpg); do
  "$spec_exe" wooloo_board_gray \
    "$here/fixtures/board.probes.jsonl" "$f" > "$work/board-gray.json"
  (cd "$work/board" && "$tool" --spec "$work/board-gray.json" --viewport native "$f") \
    >> "$here/fixtures/board.gray.probes.jsonl"
done
board_images=$(cd "$here/images/board" && LC_ALL=C ls *.jpg)
# shellcheck disable=SC2086
(cd "$here/images/board" && $shift_python "$repo/dev/reader_fixtures/shift_frame.py" "$work/board-shifted" $board_images)
images=$(cd "$work/board-shifted" && for s in *; do for f in $board_images; do echo "$s/$f"; done; done)
# shellcheck disable=SC2086
(cd "$work/board-shifted" && "$tool" --spec "$work/board.json" --viewport native $images) \
  > "$here/fixtures/board.shifted.probes.jsonl"

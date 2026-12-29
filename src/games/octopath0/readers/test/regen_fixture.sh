#!/bin/sh
# Remakes the readers' fixtures with the daemon's probe_images on the native
# viewport:
# - fixtures/scenes.probes.jsonl: every scene under scenes/<theme>/*.jpg (battle,
#   menu and field: 1080p captures at JPEG quality 70 or 720p recording frames;
#   other: 720p recording frames that show none of them) with every reader's
#   probes but the cards' HP and SP;
# - fixtures/cards.probes.jsonl: the cards' names and numbers on the menu scenes
#   named below (the numbers' pixels are large, so not on every scene);
# - fixtures/shifted.probes.jsonl and fixtures/cards_shifted.probes.jsonl: the
#   same with each scene's colours shifted one way, picked by its path
#   (dev/reader_fixtures/shift_frame.py --one, which needs Pillow in
#   $SHIFT_PYTHON, default python3).
# The text is read with the model in $GAMEPILOT_OCR_MODEL, by default the one in
# third_party/Packages.
# The probes name their pictures by file, so assets/templates is copied beside
# the spec.
#
#   sh games/octopath0/readers/test/regen_fixture.sh   (from src/)
set -eu
here=games/octopath0/readers/test
card_scenes="menu/main-four-hurt.jpg menu/two-down.jpg menu/front-healed.jpg menu/formation-swapped.jpg menu/plum-used.jpg field/sea.jpg"
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
case "$tool" in
  /*) ;;
  *) tool=$(cd "$(dirname "$tool")" && pwd)/$(basename "$tool") ;;
esac
repo=$(cd .. && pwd)
model=${GAMEPILOT_OCR_MODEL:-$repo/third_party/Packages/Resources/PaddleOCR/chinese}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
spec_exe="$repo/src/_build/default/$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"
cp -R games/octopath0/assets/templates/. "$work/"

"$spec_exe" scenes > "$work/scenes.json"
"$spec_exe" cards > "$work/cards.json"
scene_images=$(cd "$here/scenes" && LC_ALL=C ls */*.jpg)
shifts="$repo/dev/reader_fixtures/shift_frame.py"
# shellcheck disable=SC2086
(cd "$here/scenes" && "${SHIFT_PYTHON:-python3}" "$shifts" --one "$work/by_shift" $scene_images)
# One copy per scene, so the shift's own folder is not needed to tell them apart.
mkdir "$work/shifted"
for shift in "$work"/by_shift/*; do cp -R "$shift"/. "$work/shifted/"; done

probe() { # FOLDER SPEC IMAGES > fixture
  # shellcheck disable=SC2086
  (cd "$1" && "$tool" --spec "$work/$2.json" --viewport native --ocr-model "$model" $3)
}
probe "$here/scenes" scenes "$scene_images" > "$here/fixtures/scenes.probes.jsonl"
probe "$here/scenes" cards "$card_scenes" > "$here/fixtures/cards.probes.jsonl"
probe "$work/shifted" scenes "$scene_images" > "$here/fixtures/shifted.probes.jsonl"
probe "$work/shifted" cards "$card_scenes" > "$here/fixtures/cards_shifted.probes.jsonl"

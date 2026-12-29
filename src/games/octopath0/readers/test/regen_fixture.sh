#!/bin/sh
# Remakes the readers' fixtures with the daemon's probe_images on the native
# viewport:
# - fixtures/scenes.probes.jsonl: every scene under scenes/<theme>/*.jpg (battle,
#   menu and field: 1080p captures at JPEG quality 70; other: 720p recording
#   frames that show none of them) with every reader's probes but the cards'
#   numbers;
# - fixtures/cards.probes.jsonl: the cards' names and numbers on the menu scenes
#   named below (the numbers' pixels are large, so not on every scene).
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
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
spec_exe="$repo/src/_build/default/$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"
cp games/octopath0/assets/templates/*.png "$work/"

"$spec_exe" scenes > "$work/scenes.json"
"$spec_exe" cards > "$work/cards.json"
scene_images=$(cd "$here/scenes" && LC_ALL=C ls */*.jpg)
# shellcheck disable=SC2086
(cd "$here/scenes" && "$tool" --spec "$work/scenes.json" --viewport native $scene_images) \
  > "$here/fixtures/scenes.probes.jsonl"
# shellcheck disable=SC2086
(cd "$here/scenes" && "$tool" --spec "$work/cards.json" --viewport native $card_scenes) \
  > "$here/fixtures/cards.probes.jsonl"

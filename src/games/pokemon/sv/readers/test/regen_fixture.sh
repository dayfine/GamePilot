#!/bin/sh
# Remakes fixtures/new-game.<tag>.probes.jsonl for tag en and zh-Hant: every
# frame in images/new-game (console A's Violet new game of 2026-11-30, JPEG
# quality 80 at 1080p; the HOME frames redacted to HOME's title row, y 206 to
# 278) probed by the daemon's probe_images on the native viewport with SV's
# new-game readers' probes (write_probe_spec.exe TAG), the templates copied
# from assets/new-game beside the spec.
#
#   sh games/pokemon/sv/readers/test/regen_fixture.sh   (from src/)
#
# PROBE_IMAGES: the daemon's tool (default ../daemon/build/probe_images).
set -eu
here=games/pokemon/sv/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp games/pokemon/sv/assets/new-game/*.png "$work"
cp "$here"/images/new-game/*.jpg "$work"
dune build "./$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"
for tag in en zh-Hant; do
  "_build/default/$here/write_probe_spec.exe" "$tag" > "$work/spec.json"
  (cd "$work" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
    > "$here/fixtures/new-game.$tag.probes.jsonl"
done

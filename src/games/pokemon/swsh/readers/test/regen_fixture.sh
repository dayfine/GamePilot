#!/bin/sh
# Remakes fixtures/menus.probes.jsonl from images/menus/*.jpg (Shield console B
# captures, 2026-12-02, JPEG quality 80 at 1080p) using the daemon's
# probe_images on the native viewport.
#
#   sh games/pokemon/swsh/readers/test/regen_fixture.sh   (from src/)
set -eu
here=games/pokemon/swsh/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"
cp "$here"/images/menus/*.jpg "$work"
"_build/default/$here/write_probe_spec.exe" > "$work/spec.json"
(cd "$work" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/menus.probes.jsonl"

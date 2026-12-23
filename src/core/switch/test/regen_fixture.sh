#!/bin/sh
# Remakes fixtures/switch.probes.jsonl from images/: console B's captures
# (1920x1080, copied byte-for-byte), probed by the daemon's probe_images with
# the switch backend's viewport (nso-gba). Also fixtures/switch.shifted.probes.jsonl:
# every capture again with its colors shifted as another capture card might
# show them, by dev/reader_fixtures/shift_frame.py (brightness times 0.9 and 1.1,
# one channel plus or minus 12, 10% toward mid-grey), named <shift>/<image>.
# Likewise fixtures/delete_save.probes.jsonl and delete_save.shifted.probes.jsonl
# from images/delete-save/ with the native viewport (System Settings, the whole
# frame) and the games' delete-save icons (the delete-save-icon*.png under src/games).
# Likewise fixtures/keyboard.probes.jsonl and keyboard.shifted.probes.jsonl
# (the code and number keyboards' probes) from images/keyboard/ and the HOME
# captures in images/ (no keyboard there) with the native viewport, the
# keyboards alone shifted.
# Likewise fixtures/no_signal.probes.jsonl with the native viewport from
# images/no-signal-bars.png (console A's card with no HDMI signal, 2026-11-29)
# and every full-screen frame kept here and in the PLZA and BDSP reader tests
# (named by their path from src/), and no_signal.shifted.probes.jsonl from the
# bars alone, shifted.
# Likewise fixtures/licence_in_use.probes.jsonl on the GBA picture from
# images/licence-in-use/, the captures in images/ and FRLG screens of its reader
# tests (named by their path from src/), and licence_in_use.shifted.probes.jsonl
# from images/licence-in-use/ alone, shifted.
# shift_frame.py needs Pillow ($SHIFT_PYTHON, default python3; e.g.
# "uv run --with pillow python3").
#
#   sh core/switch/test/regen_fixture.sh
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
mkdir "$work/home" "$work/delete_save" "$work/shifted" "$work/shifted_delete_save"
spec=$work/home/spec.json
ds_spec=$work/delete_save/spec.json
(cd "$SRC" && dune exec core/switch/test/write_probe_spec.exe) >"$spec"
(cd "$SRC" && dune exec core/switch/test/write_probe_spec.exe delete-save) >"$ds_spec"
cp "$SRC/games/pokemon/plza/assets/delete-save-icon.png" "$work/delete_save/plza-icon.png"
cp "$SRC/games/pokemon/frlg/assets/delete-save-icon-firered.png" "$work/delete_save/firered-icon.png"
(cd "$HERE/images" && "$PROBE_IMAGES" --spec "$spec" --viewport nso-gba ./*.png) \
    >"$HERE/fixtures/switch.probes.jsonl"
(cd "$HERE/images" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted" ./*.png)
(cd "$work/shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport nso-gba ./*/*.png) \
    >"$HERE/fixtures/switch.shifted.probes.jsonl"
(cd "$HERE/images/delete-save" && "$PROBE_IMAGES" --spec "$ds_spec" --viewport native ./*.png) \
    >"$HERE/fixtures/delete_save.probes.jsonl"
(cd "$HERE/images/delete-save" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted_delete_save" ./*.png)
(cd "$work/shifted_delete_save" && "$PROBE_IMAGES" --spec "$ds_spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/delete_save.shifted.probes.jsonl"
kb_spec=$work/keyboard.json
mkdir "$work/kb" "$work/shifted_kb"
(cd "$SRC" && dune exec core/switch/test/write_probe_spec.exe keyboard) >"$kb_spec"
cp "$HERE"/images/keyboard/*.png "$HERE"/images/home-cursor-on-last-played.png "$HERE"/images/user-select.png "$work/kb/"
(cd "$work/kb" && "$PROBE_IMAGES" --spec "$kb_spec" --viewport native ./*.png) \
    >"$HERE/fixtures/keyboard.probes.jsonl"
(cd "$work/kb" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted_kb" ./*-cursor-on-1.png ./swsh-number-*.png)
(cd "$work/shifted_kb" && "$PROBE_IMAGES" --spec "$kb_spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/keyboard.shifted.probes.jsonl"
ns_spec=$work/no_signal.json
mkdir "$work/shifted_ns"
(cd "$SRC" && dune exec core/switch/test/write_probe_spec.exe no-signal) >"$ns_spec"
(cd "$SRC" && "$PROBE_IMAGES" --spec "$ns_spec" --viewport native \
    ./core/switch/test/images/*.png ./core/switch/test/images/*/*.png \
    ./games/pokemon/plza/readers/test/images/new-game/*.png \
    ./games/pokemon/plza/readers/test/images/mystery-gift/*.png \
    ./games/pokemon/plza/readers/test/images/switch/box-cells/*.png \
    ./games/pokemon/bdsp/readers/test/images/battle/*.png) \
    >"$HERE/fixtures/no_signal.probes.jsonl"
(cd "$HERE/images" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted_ns" ./no-signal-bars.png)
(cd "$work/shifted_ns" && "$PROBE_IMAGES" --spec "$ns_spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/no_signal.shifted.probes.jsonl"
lic_spec=$work/licence_in_use.json
mkdir "$work/shifted_lic"
(cd "$SRC" && dune exec core/switch/test/write_probe_spec.exe licence-in-use) >"$lic_spec"
(cd "$SRC" && "$PROBE_IMAGES" --spec "$lic_spec" --viewport nso-gba \
    ./core/switch/test/images/licence-in-use/*.jpg ./core/switch/test/images/*.png \
    ./games/pokemon/frlg/readers/test/images/battle/switch/*/*.jpg \
    ./games/pokemon/frlg/readers/test/images/link_trade/switch/*.png) \
    >"$HERE/fixtures/licence_in_use.probes.jsonl"
(cd "$HERE/images/licence-in-use" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted_lic" ./*.jpg)
(cd "$work/shifted_lic" && "$PROBE_IMAGES" --spec "$lic_spec" --viewport nso-gba ./*/*.jpg) \
    >"$HERE/fixtures/licence_in_use.shifted.probes.jsonl"

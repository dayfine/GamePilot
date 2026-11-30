#!/bin/sh
# Remakes fixtures/battle.probes.jsonl from images/battle/: console A's battle
# captures (2026-11-27 Kyogre runs, 2026-11-29 Latios run), redacted by
# dev/reader_fixtures/redact_frame.py to the action menu, its cursor and the
# medicine prompt's boxes, probed by the daemon's probe_images on the whole
# frame. Also fixtures/battle.shifted.probes.jsonl: every capture again with
# its colors shifted as another capture card might show them, by
# dev/reader_fixtures/shift_frame.py (brightness times 0.9 and 1.1, one channel
# plus or minus 12, 10% toward mid-grey), named <shift>/<image>.
# Likewise fixtures/status.probes.jsonl and status.shifted.probes.jsonl from
# images/status/: the foe's status pill box only, redacted the same way (a
# 2026-11-29 Latios capture asleep, a 2026-11-27 Groudon capture healthy, and
# the Latios capture's pill recoloured as Paralysis by
# dev/reader_fixtures/bdsp_status_badge.py).
# Likewise fixtures/catch.probes.jsonl and catch.shifted.probes.jsonl from
# images/catch/: the post-battle EXP panel's three boxes only (2026-11-29
# console A Latios runs: the panel after the catch, and as screens that must
# not read as it the caught dialog and a ball shake, both 640x360 run frames
# scaled to 1920x1080, and the Electrode lead's action menu).
# Likewise fixtures/receive.probes.jsonl and receive.shifted.probes.jsonl
# from images/receive/: the caught Pokémon's screen's two background boxes only
# (write_probe_spec.exe --receive), on 2026-11-29 console A frames that must
# not read as it: the EXP panels after the Latias catch (battle-catch-testing-7)
# and after Latios fainted (testing-9), both failure.png captures (1920x1080),
# and 640x360 run frames scaled to 1920x1080 (bicubic) of the caught dialog
# (testing-7), Latios fainting on the field (testing-9) and the battle Bag
# beside the party list (testing-10); and synthetic-receive-blue.png, a flat
# frame of the fork's blue with noise (ffmpeg's color and noise filters), as
# no capture of the screen exists yet.
# Likewise fixtures/medicine.probes.jsonl and medicine.shifted.probes.jsonl
# from images/medicine/: the in-battle Medicine list's outline strips and icon
# windows only (write_probe_spec.exe --medicine, the icon templates copied
# from assets/ beside the spec), on 2026-11-29 console A frames of the Latios
# run battle-catch-testing-10, 640x360 scaled to 1920x1080 (bicubic): the list
# with its cursor on Hyper Potion, Full Restore, Antidote (scrolled), Awakening,
# under the Use menu on Paralyze Heal and on a PP item, and sliding in; and
# console A's 1080p captures of 2026-11-30 (console-*: the cursor moved down
# from the top a row at a time, the failure capture of battle-catch-testing-1)
# with testing-1's frame 150 (scaled up, the cursor on Full Restore).
# Likewise fixtures/moves.probes.jsonl and moves.shifted.probes.jsonl from
# images/moves/: the battle move list's Y badge, PP cell bands and PP numbers
# only (write_probe_spec.exe --moves), on 2026-11-29 console A frames of the
# Latios run battle-catch-testing-13: the failure.png capture (1920x1080) with
# Synthesis at 0/5, and 640x360 run frames scaled to 1920x1080 (bicubic) with
# it at 2/5 and 1/5, the list fading in, the action menu, a white sky behind
# the cells and a move's flash.
# Likewise fixtures/balls.probes.jsonl and balls.shifted.probes.jsonl from
# images/balls/: the X-button ball carousel's two strips and icon window only
# (write_probe_spec.exe --balls, the icon templates copied from assets/ beside
# the spec), on console A's 1920x1080 captures of 2026-11-30 (a Latios battle):
# the carousel on each of the Bag's ten balls.
# shift_frame.py needs Pillow ($SHIFT_PYTHON, default python3; e.g.
# "uv run --with pillow python3").
#
#   sh games/pokemon/bdsp/readers/test/regen_fixture.sh
#
# run from src/, with probe_images at $PROBE_IMAGES (default the repo's
# daemon/build/probe_images).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../../../../.." && pwd)
PROBE_IMAGES=${PROBE_IMAGES:-$SRC/../daemon/build/probe_images}
SHIFT_PYTHON=${SHIFT_PYTHON:-python3}
SHIFT_FRAME=$SRC/../dev/reader_fixtures/shift_frame.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
spec=$work/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe) >"$spec"
(cd "$HERE/images/battle" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/battle.probes.jsonl"
(cd "$HERE/images/battle" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/shifted" ./*.png)
(cd "$work/shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/battle.shifted.probes.jsonl"
(cd "$HERE/images/status" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/status.probes.jsonl"
(cd "$HERE/images/status" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/status-shifted" ./*.png)
(cd "$work/status-shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/status.shifted.probes.jsonl"
(cd "$HERE/images/catch" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*.png) \
    >"$HERE/fixtures/catch.probes.jsonl"
(cd "$HERE/images/catch" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/catch-shifted" ./*.png)
(cd "$work/catch-shifted" && "$PROBE_IMAGES" --spec "$spec" --viewport native ./*/*.png) \
    >"$HERE/fixtures/catch.shifted.probes.jsonl"
mkdir "$work/receive-spec"
receive=$work/receive-spec/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe -- --receive) >"$receive"
(cd "$HERE/images/receive" && "$PROBE_IMAGES" --spec "$receive" --viewport native ./*.png) \
    >"$HERE/fixtures/receive.probes.jsonl"
(cd "$HERE/images/receive" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/receive-shifted" ./*.png)
(cd "$work/receive-shifted" && "$PROBE_IMAGES" --spec "$receive" --viewport native ./*/*.png) \
    >"$HERE/fixtures/receive.shifted.probes.jsonl"
mkdir "$work/medicine-spec"
medicine=$work/medicine-spec/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe -- --medicine) >"$medicine"
cp "$SRC/games/pokemon/bdsp/assets/"medicine-icon-*.png "$work/medicine-spec/"
(cd "$HERE/images/medicine" && "$PROBE_IMAGES" --spec "$medicine" --viewport native ./*.png) \
    >"$HERE/fixtures/medicine.probes.jsonl"
(cd "$HERE/images/medicine" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/medicine-shifted" ./*.png)
(cd "$work/medicine-shifted" && "$PROBE_IMAGES" --spec "$medicine" --viewport native ./*/*.png) \
    >"$HERE/fixtures/medicine.shifted.probes.jsonl"
mkdir "$work/moves-spec"
moves=$work/moves-spec/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe -- --moves) >"$moves"
(cd "$HERE/images/moves" && "$PROBE_IMAGES" --spec "$moves" --viewport native ./*.png) \
    >"$HERE/fixtures/moves.probes.jsonl"
(cd "$HERE/images/moves" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/moves-shifted" ./*.png)
(cd "$work/moves-shifted" && "$PROBE_IMAGES" --spec "$moves" --viewport native ./*/*.png) \
    >"$HERE/fixtures/moves.shifted.probes.jsonl"
mkdir "$work/balls-spec"
balls=$work/balls-spec/spec.json
(cd "$SRC" && dune exec games/pokemon/bdsp/readers/test/write_probe_spec.exe -- --balls) >"$balls"
cp "$SRC/games/pokemon/bdsp/assets/"ball-icon-*.png "$work/balls-spec/"
(cd "$HERE/images/balls" && "$PROBE_IMAGES" --spec "$balls" --viewport native ./*.png) \
    >"$HERE/fixtures/balls.probes.jsonl"
(cd "$HERE/images/balls" && $SHIFT_PYTHON "$SHIFT_FRAME" "$work/balls-shifted" ./*.png)
(cd "$work/balls-shifted" && "$PROBE_IMAGES" --spec "$balls" --viewport native ./*/*.png) \
    >"$HERE/fixtures/balls.shifted.probes.jsonl"

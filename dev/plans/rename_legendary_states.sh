#!/bin/sh
# Renames saved checkpoint start states (<id>.start.ss in $GAMEPILOT_STATES)
# for the plans that moved from frlg.dex_collection, frlg navel_rock/ and
# birth_island/ into frlg.legendaries with new ids
# (docs/design/frlg/FRLG-Dex-Plans-Audit.md). Prints what it would do;
# --apply renames. Never overwrites a state that already has the new name.
#
#   sh dev/plans/rename_legendary_states.sh [--apply]
set -eu

apply=0
[ "${1:-}" = "--apply" ] && apply=1
states=${GAMEPILOT_STATES:-$HOME/.local/share/gamepilot/states}

while read -r old new; do
  [ -n "$old" ] || continue
  for suffix in .start.ss; do
    src="$states/$old$suffix"
    dst="$states/$new$suffix"
    [ -e "$src" ] || continue
    if [ -e "$dst" ]; then
      echo "skip $old$suffix: $new$suffix exists"
    elif [ "$apply" = 1 ]; then
      mv "$src" "$dst" && echo "renamed $old$suffix -> $new$suffix"
    else
      echo "would rename $old$suffix -> $new$suffix"
    fi
  done
done <<'EOF'
26-seafoam-west-entrance 10-seafoam-west-entrance
27-seafoam-1f-boulders 11-seafoam-1f-boulders
28-seafoam-b1f-boulders 12-seafoam-b1f-boulders
29-seafoam-b2f-boulders 13-seafoam-b2f-boulders
30-seafoam-b3f-boulders 14-seafoam-b3f-boulders
31-seafoam-articuno-front 15-seafoam-articuno-front
32-articuno 16-articuno
72-to-mt-ember 20-to-mt-ember
73-mt-ember-moltres-front 21-mt-ember-moltres-front
74-moltres 22-moltres
75-leave-mt-ember 23-leave-mt-ember
76-mewtwo 32-mewtwo
77-leave-cerulean-cave 33-leave-cerulean-cave
00-to-navel-rock 40-to-navel-rock
01-ho-oh-front 41-ho-oh-front
02-ho-oh 42-ho-oh
03-lugia-front 43-lugia-front
04-lugia 44-lugia
05-leave-navel-rock 45-leave-navel-rock
06-restock 46-restock
00-to-birth-island 50-to-birth-island
01-triangle-puzzle 51-triangle-puzzle
02-deoxys 52-deoxys
EOF

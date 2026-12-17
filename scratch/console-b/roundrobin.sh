#!/bin/sh
# roundrobin.sh ROUNDS CP:SPECIES[:EXIT] ...: time-boxed dex catches (user 2026-12-16).
# Each round gives every unfinished target one try of ATTEMPTS (default 8,
# about 30 min fishing, less in grass); a pass drops it from later rounds.
# EXIT: a walk-out plan run after a miss, for spots that save indoors
# (a cave floor): Fly fails there, so the next target could not start.
S=/private/tmp/claude-501/s/215309118803/scratchpad
rounds=$1; shift; left="$*"
for r in $(seq 1 $rounds); do
  [ -z "$left" ] && break
  echo "=== roundrobin round $r: $left $(date +%H:%M)" >> $S/dex_tries.log
  next=""
  for p in $left; do
    cp=$(echo $p | cut -d: -f1); sp=$(echo $p | cut -d: -f2); ex=$(echo $p | cut -d: -f3)
    while pgrep -f 5C940521411 >/dev/null; do sleep 5; done
    if ! sh $S/dexloop8.sh $cp $sp 1; then
      next="$next $p"
      if [ -n "$ex" ]; then
        while pgrep -f 5C940521411 >/dev/null; do sleep 5; done
        for e in $(echo $ex | tr '+' ' '); do
          while pgrep -f 5C940521411 >/dev/null; do sleep 5; done
          echo "=== $e after $cp miss" >> $S/dex_tries.log
          GP_EXE=gp-wip62.exe GAMEPILOT_LABLOCK=/Users/difan/.lab/lablock.sh sh $S/consoleb28.sh frlg.dex_collection $e $e $S/dex_$e.log --options game=firered --options census=reuse --options target=specific-list --options species=$sp --options fly_slot=3 \
            && echo "=== $e PASS" >> $S/dex_tries.log || echo "=== $e stop: exit failed (already outside?)" >> $S/dex_tries.log
        done
      fi
    fi
  done
  left=$next
done
echo "=== roundrobin done; left:${left:- none} $(date +%H:%M)" >> $S/dex_tries.log

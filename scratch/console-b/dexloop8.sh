#!/bin/sh
# dexloop.sh CP SPECIES [TRIES]: one dex checkpoint, retried on RNG misses.
# evolve_next.txt lines "<species> <evolve option>": the next pass of that species evolves before its deposit; the line is used up on PASS.
S=/private/tmp/claude-501/s/215309118803/scratchpad
cp=$1; sp=$2; n=${3:-20}; log=$S/dex_$cp.log; t=$S/dex_tries.log
ev=$(awk -v s="$sp" '$1==s {print $2; exit}' $S/evolve_next.txt 2>/dev/null)
evopt=""; [ -n "$ev" ] && evopt="--options evolve=$ev"
for i in $(seq 1 $n); do
  echo "=== $cp try $i ${ev:+(evolve $ev)}" >> $t
  GP_EXE=gp-wip62.exe GAMEPILOT_LABLOCK=/Users/difan/.lab/lablock.sh sh $S/consoleb28.sh frlg.dex_collection $cp $cp $log --options shiny=true --options ball=luxury-ball --options balls=30 --options target=specific-list --options species=$sp --options game=firered --options census=reuse --options fly_slot=3 --options max_rare_candies=20 --options attempts=${ATTEMPTS:-8} $evopt
  if grep -q "PASS $cp" $log; then
    [ -n "$ev" ] && awk -v s="$sp" 'BEGIN{d=0} $1==s && !d {d=1; next} {print}' $S/evolve_next.txt > $S/evolve_next.tmp && mv $S/evolve_next.tmp $S/evolve_next.txt
    echo "=== $cp PASS on try $i" >> $t; exit 0
  fi
  grep -qE "wild_rng_no_encounter|wild_rng_not_shiny" $log || { echo "=== $cp stop: other failure on try $i" >> $t; grep -E "failed:|MISMATCH" $log | tail -2 >> $t; exit 1; }
done
echo "=== $cp $n misses" >> $t; exit 1

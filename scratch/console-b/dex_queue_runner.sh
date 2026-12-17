#!/bin/sh
# Runs dex_queue.txt top to bottom: one shell command per line (a roundrobin batch,
# an exit plan, a ferry). Drops each line once it ran; waits for more when empty,
# so the console never idles between batches while Claude is not awake.
S=/private/tmp/claude-501/s/215309118803/scratchpad
Q=$S/dex_queue.txt
touch $Q
while :; do
  while pgrep -f "5C940521411|indoor_chain.sh|roundrobin.sh" >/dev/null; do sleep 15; done
  line=$(head -1 $Q)
  if [ -z "$line" ]; then sleep 60; continue; fi
  tail -n +2 $Q > $Q.tmp && mv $Q.tmp $Q
  echo "=== queue: $line $(date +%H:%M)" >> $S/dex_tries.log
  if [ $(( $(date +%s) - t0 )) -lt 90 ]; then echo "=== queue HALT: that run ended in under 90 s (console asleep? no signal?); fix and restart dex_queue_runner.sh" >> $S/dex_tries.log; exit 1; fi
  t0=$(date +%s); sh -c "$line"; rc=$?
  echo "=== queue done rc=$rc: $(echo "$line" | grep -oE 'consoleb28.sh [a-z._]+ [a-z0-9.-]+|roundrobin.sh 3 [a-z0-9-]+') $(date +%H:%M)" >> $S/dex_tries.log
done

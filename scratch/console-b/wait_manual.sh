#!/bin/sh
# Holds the queue until manual_done.flag exists (a hand step on the console).
S=/private/tmp/claude-501/s/215309118803/scratchpad
echo "=== queue MANUAL: $1 $(date +%H:%M)" >> $S/dex_tries.log
while [ ! -f $S/manual_done.flag ]; do sleep 10; done
mv $S/manual_done.flag $S/manual_done.used
sleep 100

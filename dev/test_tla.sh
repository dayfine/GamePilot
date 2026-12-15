#!/bin/sh
# Run TLC on every TLA+ model (*.cfg paired with *.tla) under daemon/tests/tla
# and src/. Requires GAMEPILOT_TLA2TOOLS pointing to tla2tools.jar; optionally
# set GAMEPILOT_JAVA (or JAVA_HOME) to choose the JVM.
set -eu

if [ -z "${GAMEPILOT_TLA2TOOLS:-}" ] || [ ! -f "$GAMEPILOT_TLA2TOOLS" ]; then
  echo "test_tla: set GAMEPILOT_TLA2TOOLS to the path of tla2tools.jar" >&2
  exit 2
fi

if [ -n "${GAMEPILOT_JAVA:-}" ]; then
  JAVA="$GAMEPILOT_JAVA"
elif [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then
  JAVA="$JAVA_HOME/bin/java"
else
  JAVA="java"
fi

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

if [ "$#" -gt 0 ]; then
  CFGS="$*"
else
  CFGS="$(find daemon/tests/tla src -name '*.cfg' 2>/dev/null | sort)"
fi

if [ -z "$CFGS" ]; then
  echo "test_tla: no .cfg files found" >&2
  exit 1
fi

COUNT=0
for cfg in $CFGS; do
  tla="${cfg%.cfg}.tla"
  if [ ! -f "$tla" ]; then
    echo "test_tla: missing $tla for $cfg" >&2
    exit 1
  fi
  COUNT=$((COUNT + 1))
  meta="$TMP_ROOT/meta-$COUNT"
  printf 'tla: %s ... ' "$tla"
  out="$("$JAVA" -XX:+UseParallelGC -cp "$GAMEPILOT_TLA2TOOLS" \
    tlc2.TLC -nowarning -cleanup -metadir "$meta" -config "$cfg" "$tla" 2>&1)" || {
    echo "FAIL"
    echo "$out" >&2
    exit 1
  }
  echo "ok"
done

echo "test_tla: $COUNT model(s) ok"

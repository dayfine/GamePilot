#!/bin/sh
# Stands in for gamepilot_daemon on macOS: starts the real daemon as a launchd
# job instead of as a child process, forwards its output, and stops it when
# this script is stopped or the daemon exits.
#
# Why: macOS counts camera access (the capture card is a camera to it) to the
# app at the top of the process tree, not to the program that opens the device.
# A daemon started by a run inside an app with no camera permission (an editor,
# an agent's shell, an ssh session) fails with
#   OpenCV: not authorized to capture video (status 0), requesting...
#   daemon: cannot open capture device N
# although the same daemon opens the card from a terminal that has it. A launchd
# job has nothing above it, so the permission is the daemon's own whoever
# starts the run (docs/switch-bring-up.md, "The capture card and macOS's camera
# permission").
#
#   gamepilot run ... --daemon "$PWD/dev/macos/daemon_via_launchd.sh"
#
# The real daemon is $GAMEPILOT_DAEMON_REAL, by default daemon/build/gamepilot_daemon
# of this checkout. Every argument goes to it unchanged.
set -u
here=$(cd "$(dirname "$0")" && pwd)
real=${GAMEPILOT_DAEMON_REAL:-$here/../../daemon/build/gamepilot_daemon}
if [ ! -x "$real" ]; then
  echo "daemon_via_launchd: no daemon at $real (set GAMEPILOT_DAEMON_REAL)" >&2
  exit 1
fi
label=gamepilot.daemon.$$
log=$(mktemp "${TMPDIR:-/tmp}/gamepilot-daemon.XXXXXX")
tail_pid=

stop() {
  launchctl remove "$label" 2>/dev/null
  [ -n "$tail_pid" ] && kill "$tail_pid" 2>/dev/null
  rm -f "$log"
  exit "${1:-0}"
}
trap 'stop 0' TERM INT HUP

# The job's PID as launchd reports it; empty once the daemon has exited.
job_pid() {
  launchctl list "$label" 2>/dev/null |
    awk -F'= ' '/"PID"/ { gsub(/;/, "", $2); print $2 }'
}

launchctl submit -l "$label" -o "$log" -e "$log" -- "$real" "$@" || stop 1
tail -f "$log" &
tail_pid=$!
sleep 1
first_pid=$(job_pid)
# launchd restarts a submitted job that exits: watch for the first exit and
# remove the job then, so a daemon asked to quit stays stopped.
while [ -n "$first_pid" ] && [ "$(job_pid)" = "$first_pid" ]; do
  sleep 1
done
sleep 0.3
stop 1

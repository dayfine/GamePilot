#!/bin/sh
# Periodic updater invoked by the GamePilot Control Hub updater LaunchAgent.
#
# When origin/$GAMEPILOT_HUB_BRANCH has a commit the install does not, and no
# Hub-spawned run is running: checks the commit out (detached) in the hub's
# build checkout, updates the submodules, rebuilds gamepilot and the daemon,
# installs them with dev/hub/install_build.sh and restarts the Hub, which runs
# the installed copy. To update at once after a merge, run this script by hand.
#
# The build checkout belongs to this updater: it is checked out --force, so
# never work in it. To hold the hub on a build (a live test of a branch), run
# install_build.sh from that branch's checkout and touch $INSTALL_DIR/pinned;
# remove the file to go back to main.
set -eu

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
DEFAULT_HUB_DIR=$(cd "$SCRIPT_DIR/../.." && pwd)

HUB_DIR=${GAMEPILOT_HUB_DIR:-$DEFAULT_HUB_DIR}
PORT=${GAMEPILOT_HUB_PORT:-47902}
LABEL=${GAMEPILOT_HUB_LABEL:-com.dayfine.gamepilot.hub}
BRANCH=${GAMEPILOT_HUB_BRANCH:-main}
INSTALL_DIR=${GAMEPILOT_INSTALL_DIR:-$HOME/.local/share/gamepilot/install}

export PATH="${PATH:-/usr/bin:/bin:/usr/sbin:/sbin}:/opt/homebrew/bin:/usr/local/bin:$HOME/.opam/default/bin"

log() {
    printf '%s update_hub: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"
}

has_active_hub_runs() {
    api_url="http://127.0.0.1:${PORT}/api/runs"
    if ! payload=$(curl -fsS --max-time 5 "$api_url" 2>/dev/null); then
        # Hub is not reachable; safe to update and restart.
        return 1
    fi
    printf '%s' "$payload" | python3 -I -c '
import json, sys
try:
    data = json.load(sys.stdin)
except ValueError:
    # Fail safe if the response is unreadable so we do not kill an active run.
    sys.exit(0)
runs = data.get("runs") if isinstance(data, dict) else None
if not isinstance(runs, list):
    sys.exit(0)
active = any(
    isinstance(r, dict)
    and r.get("status") == "running"
    and not r.get("external")
    for r in runs
)
sys.exit(0 if active else 1)
'
}

if [ -e "$INSTALL_DIR/pinned" ]; then
    exit 0
fi

cd "$HUB_DIR"

git fetch --quiet origin "$BRANCH"
remote_sha=$(git rev-parse --short=9 "origin/$BRANCH")
installed_sha=$(readlink "$INSTALL_DIR/current" 2>/dev/null || true)

if [ "$installed_sha" = "$remote_sha" ]; then
    exit 0
fi

if has_active_hub_runs; then
    log "update ${installed_sha:-none} -> ${remote_sha} deferred: active Hub-spawned run(s) in progress"
    exit 0
fi

log "updating ${BRANCH}: ${installed_sha:-none} -> ${remote_sha}"
git checkout --quiet --detach --force "origin/$BRANCH"
git submodule update --init --quiet third_party/PokemonSimulation third_party/Arduino-Source third_party/Packages
(cd "$HUB_DIR/src" && opam exec -- dune build bin/gamepilot.exe)
if [ ! -f "$HUB_DIR/daemon/build/build.ninja" ] && [ ! -f "$HUB_DIR/daemon/build/Makefile" ]; then
    cmake -S "$HUB_DIR/daemon" -B "$HUB_DIR/daemon/build" -DCMAKE_BUILD_TYPE=Release
fi
cmake --build "$HUB_DIR/daemon/build" -j4 --target gamepilot_daemon
sh "$HUB_DIR/dev/hub/install_build.sh"

uid_num=$(id -u)
launchctl kickstart -k "gui/${uid_num}/${LABEL}"
log "restarted ${LABEL} at ${remote_sha}"

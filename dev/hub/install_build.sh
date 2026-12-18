#!/bin/sh
# Installs this checkout's built gamepilot and gamepilot_daemon, with the repo
# files they read at run time, into a fixed folder, and points `current` at it:
#
#   $GAMEPILOT_INSTALL_DIR (default ~/.local/share/gamepilot/install)
#     <sha>/gamepilot                 the CLI and the hub (`gamepilot ui`)
#     <sha>/bin/gamepilot_daemon      found next to gamepilot, no GAMEPILOT_DAEMON
#     <sha>/data/src/...              plans, assets, places, web pages
#     <sha>/data/third_party/PokemonSimulation/data/...   maps, story
#     current -> <sha>
#
# The hub runs current/gamepilot from current/data, so a branch built in any
# worktree never changes what the hub runs. ~/.local/bin/gamepilot is a
# two-line shim that runs current/gamepilot (written once, never overwritten
# if it is something else).
#
# The daemon is signed with the "GamePilot Local Signing" identity when the
# keychain has it (dev/macos/make_signing_identity.sh), so the Camera
# permission keeps across updates; otherwise it stays as built.
#
#   sh dev/hub/install_build.sh      # after building gamepilot.exe and the daemon
#
# Keeps the version it replaces (to go back: ln -sfh <sha> current) and
# removes older ones.
set -eu

here=$(cd "$(dirname "$0")/../.." && pwd)
install_dir=${GAMEPILOT_INSTALL_DIR:-$HOME/.local/share/gamepilot/install}
identity=${GAMEPILOT_CODESIGN_IDENTITY:-GamePilot Local Signing}
gp="$here/src/_build/default/bin/gamepilot.exe"
daemon="$here/daemon/build/gamepilot_daemon"
sim=third_party/PokemonSimulation

log() { printf '%s install_build: %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"; }
die() { log "$*" >&2; exit 1; }

[ -x "$gp" ] || die "no gamepilot at $gp (cd src && opam exec -- dune build bin/gamepilot.exe)"
[ -x "$daemon" ] || die "no daemon at $daemon (cmake --build daemon/build)"

cd "$here"
sha=$(git rev-parse --short=9 HEAD)
[ -z "$(git status --porcelain --untracked-files=no -- src daemon)" ] ||
  die "src/ or daemon/ has uncommitted changes: install only a committed tree"
dest="$install_dir/$sha"
part="$install_dir/.$sha.partial"
rm -rf "$part"
mkdir -p "$part/bin" "$part/data"

cp "$gp" "$part/gamepilot"
cp "$daemon" "$part/bin/gamepilot_daemon"
chmod 755 "$part/gamepilot" "$part/bin/gamepilot_daemon"

# The repo files read at run time: everything tracked under src/ but code,
# dune files and tests; PokemonSimulation's data; the capture-device lister.
git ls-files src daemon/tools/list_capture_devices.swift |
  grep -vE '\.mli?$|(^|/)dune(-project)?$|/test/' |
  tar -cf - -T - | tar -xf - -C "$part/data"
if [ -d "$sim/data" ]; then
  mkdir -p "$part/data/$sim"
  git -C "$sim" ls-files data | (cd "$sim" && tar -cf - -T -) |
    tar -xf - -C "$part/data/$sim"
fi

if [ "$(uname -s)" = Darwin ] &&
  security find-identity -p codesigning 2>/dev/null | grep -qF "\"$identity\""; then
  # A keychain prompt would block an unattended update: give up after 60 s.
  ( codesign --force --sign "$identity" "$part/bin/gamepilot_daemon" ) & sign=$!
  ( sleep 60 && kill "$sign" 2>/dev/null ) & guard=$!
  if wait "$sign"; then log "daemon signed by \"$identity\""
  else log "daemon left unsigned: codesign failed or waited on the keychain"; fi
  kill "$guard" 2>/dev/null || true
fi

# Smoke test from the data folder, as the hub runs it.
(cd "$part/data" && "$part/gamepilot" --version >/dev/null && "$part/gamepilot" programs >/dev/null) ||
  die "installed gamepilot failed its smoke test; current left as it was"

rm -rf "$dest"
mv "$part" "$dest"
previous=$(readlink "$install_dir/current" 2>/dev/null || true)
ln -sfh "$sha" "$install_dir/current"
log "current -> $sha (was ${previous:-none})"

for d in "$install_dir"/*/; do
  name=$(basename "$d")
  case "$name" in "$sha" | "$previous" | current) ;; *) rm -rf "${install_dir:?}/$name" ;; esac
done

shim="$HOME/.local/bin/gamepilot"
if [ ! -e "$shim" ]; then
  mkdir -p "$(dirname "$shim")"
  printf '#!/bin/sh\nexec "%s/current/gamepilot" "$@"\n' "$install_dir" >"$shim"
  chmod 755 "$shim"
  log "wrote $shim"
fi

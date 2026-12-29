#!/bin/sh
# Installs Homebrew's opencv@4 and Ninja on a macOS CI runner, and prints the
# folder to point CMake at (opencv@4 is keg-only).
#
#   prefix=$(sh dev/ci/install_brew_opencv.sh)
#
# The bottle runs only with the libraries it was built against (dyld: Library not
# loaded, or Symbol not found, at test time). The runner image's Homebrew does not
# auto-update, so brew update first. Homebrew may have moved a library on without
# rebuilding the bottle, and the installed receipt does not show it, so load every
# part of OpenCV: if one fails, build opencv@4 here, against the versions installed.
set -eu

brew update --quiet >&2
brew install opencv@4 ninja >&2
prefix=$(brew --prefix opencv@4)

loads() {
  python3 -c 'import ctypes, sys; [ctypes.CDLL(part) for part in sys.argv[1:]]' "$prefix"/lib/libopencv_*.dylib >&2
}

if ! loads; then
  brew reinstall --build-from-source opencv@4 >&2
  loads
fi
echo "$prefix"

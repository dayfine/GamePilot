#!/bin/sh
# Installs OpenCV and Ninja on a GitHub macOS runner, and points CMake at OpenCV
# through GITHUB_ENV: opencv@4, as Arduino-Source's macOS CI, is keg-only.
#
# A bottle may fail to load next to newer versions of the libraries it was built
# against (dyld: Library not loaded, or Symbol not found). The runner image's
# Homebrew does not auto-update, so brew update first. Homebrew may have moved a
# library on without rebuilding the bottle, and the installed receipt does not
# show it, so load every part of OpenCV: if one fails, build opencv@4 here,
# against the versions installed.
set -eu

brew update --quiet
brew install opencv@4 ninja
prefix=$(brew --prefix opencv@4)

loads() {
  python3 -c 'import ctypes, sys; [ctypes.CDLL(part) for part in sys.argv[1:]]' \
    "$prefix"/lib/libopencv_*.dylib
}

if ! loads; then
  brew reinstall --build-from-source opencv@4
  loads
fi
echo "CMAKE_PREFIX_PATH=$prefix" >> "$GITHUB_ENV"

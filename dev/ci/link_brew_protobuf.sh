#!/bin/sh
# Lets Homebrew's opencv@4 load when its bottle was built against another patch
# release of protobuf than the one Homebrew installs (dyld: Library not loaded:
# libprotobuf.37.0.0.dylib, while protobuf 37.1 is installed). Homebrew rebuilds
# opencv@4 only for a new protobuf line, so the gap can last for weeks.
#
#   sh dev/ci/link_brew_protobuf.sh
#
# Links each protobuf library name OpenCV's dnn module asks for to the installed
# library of the same line (37.x). Fails when the installed line is another one:
# those are not interchangeable. For CI runners; changes Homebrew's own folder.
set -eu

dnn=$(brew --prefix opencv@4)/lib/libopencv_dnn.dylib
lib=$(brew --prefix protobuf)/lib

otool -L "$dnn" | awk -v dir="$lib/" 'index($1, dir) == 1 { print $1 }' |
  sort -u |
  while read -r wanted; do
    if [ -e "$wanted" ]; then continue; fi
    name=$(basename "$wanted") # libprotobuf.37.0.0.dylib
    stem=${name%%.*}
    line=${name#"$stem".}
    line=${line%%.*}
    installed=$(find "$lib" -name "$stem.$line.*.dylib" -type f | sort | tail -n 1)
    if [ -z "$installed" ]; then
      echo "::error::opencv@4 needs $name, but Homebrew installed protobuf" \
        "$(brew list --versions protobuf | awk '{print $2}')"
      exit 1
    fi
    ln -s "$installed" "$wanted"
    echo "$name -> $(basename "$installed")"
  done

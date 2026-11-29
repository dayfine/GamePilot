#!/bin/sh
# Fails if any dune file links C, a library links a test-only package, or an opam dependency is
# not allowlisted.
set -eu
root=$(cd "$(dirname "$0")/../.." && pwd)
bad=$(find "$root/src" -name dune -type f -exec grep -l -E 'foreign_stubs|foreign_archives|extra_objects|ctypes' {} + || true)
if [ -n "$bad" ]; then
    echo "C linkage in dune files (forbidden):"; echo "$bad"; exit 1
fi
# ounit2, matchers, ppx_test_matcher and ppx_deriving (for its show plugin, as ppx_deriving.show)
# are test dependencies ({with-test} in dune-project): a library under lib/ that names one would
# make every build need them. ppx_deriving_yojson is a library dependency and does not match.
bad=$(find "$root/src" -path '*/lib/dune' -type f \
    | xargs grep -l -E '(^|[ (])(ounit2|matchers|ppx_test_matcher|ppx_deriving(\.[a-z_]+)?)([ )]|$)' || true)
if [ -n "$bad" ]; then
    echo "Test-only packages in a library (use them under test/ only):"; echo "$bad"; exit 1
fi
for opam in "$root"/src/*.opam; do
    [ -f "$opam" ] || continue
    for dep in $(sed -n '/^depends:/,/^\]/p' "$opam" | grep -o '^ *"[a-z0-9_-]*"' | tr -d ' "'); do
        if ! grep -qx "$dep" "$root/dev/lint/opam-allowlist.txt"; then
            echo "$opam: dependency '$dep' is not in dev/lint/opam-allowlist.txt"; exit 1
        fi
    done
done
echo "lint_dune: ok"

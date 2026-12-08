#!/usr/bin/env bash
# Unit tests for the Explorer's plain functions and the network presets (Qt Core, no lez_core).
# Builds outside the tree, in $TMPDIR, against the Qt the module is built with (QTBASE, else found
# in the build's closure).
set -eu
cd "$(dirname "$0")/.."
if [ -z "${QTBASE:-}" ]; then
    out=$(nix build --no-link --print-out-paths .#default)
    QTBASE=$(nix-store -qR "$out" | grep -E -m1 -- '-qtbase-6[.0-9]*$')
fi
for t in explorer_data_test network_presets_test; do
    bin=${TMPDIR:-/tmp}/lez_$t
    c++ -std=c++17 -fPIC -Wall -Wextra -Werror -Isrc \
        -I"$QTBASE/include" -I"$QTBASE/include/QtCore" \
        "tests/$t.cpp" -o "$bin" \
        -L"$QTBASE/lib" -lQt6Core -Wl,-rpath,"$QTBASE/lib"
    "$bin" metadata.json
done

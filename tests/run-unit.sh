#!/usr/bin/env bash
# Unit tests for the Explorer's plain functions (Qt Core, no lez_core). Builds outside the tree,
# in $TMPDIR, against the Qt the module is built with (QTBASE, else found in the build's closure).
set -eu
cd "$(dirname "$0")/.."
if [ -z "${QTBASE:-}" ]; then
    out=$(nix build --no-link --print-out-paths .#default)
    QTBASE=$(nix-store -qR "$out" | grep -E -m1 -- '-qtbase-6[.0-9]*$')
fi
bin=${TMPDIR:-/tmp}/lez_explorer_data_test
c++ -std=c++17 -fPIC -Wall -Wextra -Werror -Isrc \
    -I"$QTBASE/include" -I"$QTBASE/include/QtCore" \
    tests/explorer_data_test.cpp -o "$bin" \
    -L"$QTBASE/lib" -lQt6Core -Wl,-rpath,"$QTBASE/lib"
"$bin"

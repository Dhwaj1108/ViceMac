#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Verifies lamp-grid.h layer/pipeline gating (WINMAC_M4_GRID_LAYERS) and APART
# bit parity with crates/winmac-gpu/src/metal/bridge.rs. Needs no GPU.
set -eu
root="$(cd "$(dirname "$0")/../../.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/winmac-lamp-grid.XXXXXX")"
trap 'rm -f "$tmp/check" "$tmp/check.c"; rmdir "$tmp"' EXIT

cat > "$tmp/check.c" <<'TEST'
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
typedef unsigned long long u64;
#include "lamp-grid.h"

int main(int argc, char **argv)
{
    const int want = atoi(argv[1]), may = atoi(argv[2]);
    int bad = 0;
#define IS(what, n) do { const int got = (what); if (got != (n)) { printf("%s is %d, not %d\n", #what, got, (n)); bad = 1; } } while (0)
    IS(lg_layers(40, 23, 1, 1, 0), want);
    IS(lg_layers(40, 23, 0, 0, 0), want);
    IS(lg_layers(128, 256, 1, 1, 0), want); // 4 * 8 = 32 tiles
    for (int k = 0; k < 10; k++) IS(lg_layers(40, 23, 1, 1, 1u << k), 0);
    IS(lg_layers(40, 23, 4, 1, 0), 0);
    IS(lg_layers(40, 23, 1, 6, 0), 0);
    IS(lg_layers(0, 23, 1, 1, 0), 0);
    IS(lg_layers(160, 256, 1, 1, 0), 0); // 40 tiles
    IS(lg_layers(1280, 720, 1, 1, 0), 0);
    IS(lg_may(1, 1), may);
    IS(lg_may(0, 1), 0);
    IS(lg_may(1, 2), 0);
    IS(lg_may(1, 3), 0);
    return bad;
}
TEST

xcrun clang -Wall -Werror -I"$root/tools/metal/bridge" "$tmp/check.c" -o "$tmp/check"
look() { what="$1"; shift; env -u WINMAC_M4_GRID_LAYERS "$@" || { echo "FAILED: $what"; exit 1; }; }
look 'unset' "$tmp/check" 0 0
for n in 0 1 -3 x ''; do look "$n" env "WINMAC_M4_GRID_LAYERS=$n" "$tmp/check" 0 0; done
look '16' env WINMAC_M4_GRID_LAYERS=16 "$tmp/check" 16 1
look '2' env WINMAC_M4_GRID_LAYERS=2 "$tmp/check" 2 1
look '900' env WINMAC_M4_GRID_LAYERS=900 "$tmp/check" 64 1

bit() { sed -n "$1" "$root/$2"; }
here="$(bit 's/^#define APART (1ull << \([0-9]*\)).*/\1/p' tools/metal/bridge/lamp-grid.h)"
there="$(bit 's/^pub(crate) const APART: u64 = 1 << \([0-9]*\);/\1/p' crates/winmac-gpu/src/metal/bridge.rs)"
[ -n "$here" ] && [ "$here" = "$there" ] || { echo "FAILED: APART mismatch (lamp-grid.h=$here, bridge.rs=$there)"; exit 1; }
echo "lamp grid tests passed"

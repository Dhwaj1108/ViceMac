// SPDX-License-Identifier: GPL-3.0-or-later
// lamp-grid.h: spread targetless lamp-grid sorting passes across all GPU cores
// instead of only two tiles (WINMAC_M4_GRID_LAYERS=N). Ported and adapted from
// TheHandsomeShr3k/HybridMac (bobaknabe, GPL-3.0-or-later).
//
// Included by tools/macos/metal-bridge.sh.
#define APART (1ull << 37) // crates/winmac-gpu/src/metal/bridge.rs has the same
enum { LG_MOST = 64, LG_TILES = 32 };

static int lg_set(void)
{
    static int n = -1;
    if (n < 0) {
        const char *e = getenv("WINMAC_M4_GRID_LAYERS");
        n = e ? atoi(e) : 0;
        if (n < 2) n = 0;
        if (n > LG_MOST) n = LG_MOST;
    }
    return n;
}

// Whether a pipeline may send draws to separate layers.
static int lg_may(int apart, u64 kind)
{
    return apart && kind == 1 && lg_set();
}

// How many layers a targetless pass gets (0: leave unchanged).
static int lg_layers(u64 width, u64 height, u64 samples, u64 layers, uint32_t attachments)
{
    const int n = lg_set();
    return n && !attachments && samples <= 1 && layers <= 1 && width && height
        && ((width + 31) / 32) * ((height + 31) / 32) <= LG_TILES ? n : 0;
}

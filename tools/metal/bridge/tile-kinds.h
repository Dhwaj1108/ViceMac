// Tile size per render pass. Some passes are faster with 16x16 or 32x16 tiles than with the default 32x32, others are much
// slower, so there's a table. The picture is the same either way.
//
// WINMAC_METAL_TILE_KINDS=1: use the table. Measured on M3 Max (Apple family 9) and M5 (Apple family 10).
// WINMAC_METAL_TILE_SURVEY=1: time every pass in all three sizes, for making a table for another chip. Needs
// WINMAC_METAL_GPU_TIMES=1. Logs every 30 s: mean ms, mean of squares and count for 32x32, 16x16 and 32x16.

// width, height, color targets, depth, draws (bit length / 2), instances (0: < 4, 1: < 1024, 2: more), tile (1: 16x16, 2: 32x16)
static const uint16_t tile_kinds[][7] = {
    // 1536x960 -> 2304x1440
    {48, 30, 0, 0, 0, 0, 1}, {48, 30, 0, 0, 1, 0, 1}, {48, 30, 0, 0, 1, 1, 1}, {2048, 2048, 1, 0, 0, 0, 2},
    {2048, 2048, 1, 0, 1, 0, 2}, {2048, 2048, 1, 0, 1, 1, 1}, {2048, 2048, 1, 0, 2, 1, 1}, {1536, 960, 1, 0, 0, 0, 2},
    {1536, 960, 1, 0, 0, 1, 2}, {1024, 1024, 1, 0, 1, 0, 1}, {512, 512, 1, 0, 0, 0, 1}, {512, 512, 1, 0, 1, 1, 2},
    {512, 1024, 1, 0, 3, 1, 1}, {384, 240, 1, 0, 0, 0, 1}, {288, 180, 1, 0, 0, 0, 1}, {256, 256, 1, 0, 0, 1, 1},
    {256, 256, 1, 0, 1, 1, 1}, {256, 256, 1, 0, 2, 1, 1}, {256, 256, 1, 0, 2, 2, 1}, {256, 256, 1, 0, 3, 1, 1},
    {256, 256, 1, 0, 3, 2, 1}, {256, 256, 1, 0, 4, 2, 2}, {128, 128, 1, 0, 0, 0, 1}, {72, 45, 1, 0, 0, 0, 1},
    {64, 64, 1, 0, 0, 0, 2}, {18, 11, 1, 0, 0, 0, 1}, {12, 15, 1, 0, 0, 0, 2}, {2304, 1440, 2, 0, 0, 0, 1},
    {2304, 1440, 2, 0, 2, 0, 2}, {2304, 1440, 2, 0, 3, 0, 2}, {2304, 1440, 2, 0, 4, 0, 2}, {2304, 1440, 2, 0, 5, 0, 1},
    {512, 512, 2, 0, 1, 2, 2}, {288, 180, 2, 0, 0, 0, 1}, {256, 256, 2, 0, 0, 0, 1}, {288, 180, 3, 0, 0, 1, 1},
    {288, 180, 3, 0, 0, 2, 1}, {512, 512, 4, 0, 0, 0, 1}, {1024, 1024, 5, 0, 0, 0, 1}, {256, 256, 5, 0, 0, 0, 1},
    {128, 128, 5, 0, 0, 0, 1}, {1536, 1536, 0, 1, 0, 0, 1}, {1536, 1536, 0, 1, 2, 2, 1}, {1536, 1536, 0, 1, 3, 0, 2},
    {1024, 1024, 0, 1, 0, 0, 2}, {768, 768, 0, 1, 2, 0, 2}, {768, 768, 0, 1, 3, 0, 2}, {640, 2560, 0, 1, 0, 0, 1},
    {640, 2560, 0, 1, 3, 0, 2}, {640, 2560, 0, 1, 4, 2, 1}, {640, 2560, 0, 1, 5, 0, 1}, {640, 2560, 0, 1, 5, 1, 1},
    {640, 2560, 0, 1, 5, 2, 2}, {512, 512, 0, 1, 0, 0, 2}, {256, 256, 0, 1, 1, 0, 2}, {256, 256, 0, 1, 2, 0, 1},
    {256, 256, 0, 1, 2, 1, 1}, {256, 256, 0, 1, 3, 0, 1}, {256, 256, 0, 1, 3, 1, 1}, {256, 256, 0, 1, 4, 0, 1},
    {128, 128, 0, 1, 2, 0, 2}, {128, 128, 0, 1, 2, 1, 1}, {128, 128, 0, 1, 3, 1, 2}, {64, 64, 0, 1, 0, 0, 2},
    {32, 8, 0, 1, 3, 0, 1}, {16, 8, 0, 1, 2, 0, 2}, {1536, 960, 1, 1, 2, 0, 1}, {1536, 960, 1, 1, 2, 2, 1},
    {1536, 960, 1, 1, 3, 0, 1}, {1536, 960, 1, 1, 3, 1, 1}, {1536, 960, 1, 1, 3, 2, 1}, {1536, 960, 1, 1, 4, 1, 1},
    {1536, 960, 1, 1, 4, 2, 1}, {64, 64, 1, 1, 2, 0, 1}, {64, 64, 1, 1, 3, 0, 1}, {64, 64, 1, 1, 4, 0, 2},
    {1536, 960, 2, 1, 0, 2, 1}, {1536, 960, 2, 1, 1, 2, 1}, {1536, 960, 2, 1, 4, 0, 2}, {320, 1280, 2, 1, 0, 0, 1},
    {1536, 960, 3, 1, 1, 0, 1}, {1536, 960, 3, 1, 4, 0, 1}, {1536, 960, 6, 1, 0, 0, 1}, {1536, 960, 6, 1, 1, 1, 1},
    {1536, 960, 6, 1, 2, 0, 1}, {1536, 960, 6, 1, 3, 0, 2}, {1536, 960, 6, 1, 3, 1, 1}, {1536, 960, 6, 1, 4, 0, 2},
    {1536, 960, 6, 1, 4, 1, 2}, {1536, 960, 6, 1, 5, 0, 1}, {1536, 960, 6, 1, 5, 1, 1},
    // 1152x720 -> 1728x1080
    {128, 128, 0, 1, 3, 0, 2}, {216, 135, 1, 0, 0, 0, 1}, {216, 136, 3, 0, 0, 1, 1}, {216, 136, 3, 0, 0, 2, 1},
    {256, 256, 1, 0, 0, 0, 2}, {432, 270, 1, 0, 1, 0, 1}, {512, 384, 0, 1, 4, 0, 1}, {512, 512, 0, 1, 3, 0, 1},
    {768, 768, 0, 1, 3, 1, 1}, {768, 768, 0, 1, 3, 2, 1}, {768, 768, 0, 1, 4, 1, 1}, {1152, 720, 1, 1, 2, 0, 2},
    {1152, 720, 1, 1, 2, 2, 1}, {1152, 720, 1, 1, 3, 1, 1}, {1152, 720, 1, 1, 3, 2, 1}, {1152, 720, 1, 1, 4, 0, 1},
    {1152, 720, 1, 1, 4, 1, 1}, {1152, 720, 2, 1, 1, 2, 1}, {1152, 720, 2, 1, 2, 2, 1}, {1152, 720, 2, 1, 4, 0, 1},
    {1152, 720, 3, 1, 2, 0, 1}, {1152, 720, 3, 1, 3, 0, 1}, {1152, 720, 3, 1, 3, 1, 1}, {1152, 720, 3, 1, 4, 0, 1},
    {1152, 720, 3, 1, 4, 1, 1}, {1152, 720, 3, 1, 5, 0, 1}, {1152, 720, 6, 1, 0, 0, 1}, {1152, 720, 6, 1, 1, 0, 2},
    {1152, 720, 6, 1, 2, 0, 1}, {1152, 720, 6, 1, 3, 0, 2}, {1152, 720, 6, 1, 4, 0, 1}, {1152, 720, 8, 0, 0, 0, 1},
    {1536, 1536, 0, 1, 2, 0, 2}, {1728, 1080, 1, 1, 0, 0, 2}, {1728, 1080, 2, 0, 0, 0, 1},
    // 1040x592 -> 1920x1080 (measured on Apple M5, family 10; z >= 2.6, n >= 30, >= 0.005 ms saved)
    {33, 19, 0, 0, 1, 0, 2}, {512, 512, 1, 1, 0, 0, 2},
    {1040, 592, 1, 1, 0, 1, 2}, {1040, 592, 1, 1, 2, 0, 1}, {1040, 592, 1, 1, 2, 2, 2},
    {1040, 592, 1, 1, 3, 1, 2}, {1040, 592, 1, 1, 3, 2, 1}, {1040, 592, 1, 1, 4, 0, 1},
    {1040, 592, 1, 1, 4, 1, 1}, {1040, 592, 2, 1, 1, 0, 2}, {1040, 592, 3, 1, 4, 0, 2},
    {1040, 592, 6, 1, 2, 0, 1}, {1040, 592, 6, 1, 2, 1, 2}, {1040, 592, 6, 1, 3, 1, 1},
    {1040, 592, 6, 1, 4, 0, 1}, {1536, 1536, 0, 1, 3, 2, 2},
    // 1472x828 -> 2560x1440 (16:9 FSR4 Balanced; adapted from dartersfloss/hayt #200, GPL-3.0)
    {46, 26, 0, 0, 1, 1, 1}, {640, 360, 1, 0, 0, 0, 2},
    {1472, 828, 0, 1, 3, 0, 1}, {1472, 828, 1, 0, 0, 0, 2}, {1472, 828, 1, 1, 1, 1, 1}, {1472, 828, 1, 1, 4, 1, 1},
    {1472, 828, 2, 1, 0, 0, 1}, {1472, 828, 3, 1, 2, 0, 1}, {1472, 828, 3, 1, 4, 0, 1},
    {1472, 828, 6, 1, 3, 0, 1}, {1472, 828, 6, 1, 4, 0, 1}, {1472, 828, 6, 1, 5, 0, 1},
    // 1600x900 -> 2560x1440 (16:9 MetalFX default; adapted from dartersfloss/hayt #200, GPL-3.0)
    {50, 29, 0, 0, 0, 0, 1}, {50, 29, 0, 0, 1, 1, 1}, {300, 170, 3, 0, 0, 1, 1},
    {1600, 900, 1, 1, 4, 1, 2}, {1600, 900, 2, 1, 0, 0, 1}, {1600, 900, 2, 1, 0, 1, 1},
    {1600, 900, 3, 1, 4, 0, 1}, {1600, 900, 6, 1, 2, 0, 1}, {1600, 900, 6, 1, 4, 0, 2},
    // 1120x630 -> 1920x1080 (16:9 FSR4 Balanced; adapted from dartersfloss/hayt #200, GPL-3.0)
    {60, 33, 1, 0, 0, 0, 1}, {210, 118, 3, 0, 0, 1, 1}, {240, 135, 1, 0, 0, 0, 2}, {240, 135, 2, 0, 0, 0, 1},
    {1120, 630, 0, 1, 2, 0, 1}, {1120, 630, 0, 1, 3, 0, 2}, {1120, 630, 1, 1, 2, 1, 1},
    {1120, 630, 2, 1, 0, 0, 1}, {1120, 630, 2, 1, 2, 1, 1}, {1120, 630, 3, 1, 2, 0, 1}, {1120, 630, 3, 1, 4, 0, 1},
    {1120, 630, 6, 1, 1, 0, 2}, {1120, 630, 6, 1, 3, 0, 1}, {1120, 630, 6, 1, 4, 0, 1}, {1120, 630, 6, 1, 5, 0, 1},
};
static int tile_survey(void)
{
    static int on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ const char *e = getenv("WINMAC_METAL_TILE_SURVEY"); on = e && !strcmp(e, "1"); });
    return on;
}
static unsigned tile_bits(u64 v) { unsigned n = 0; while (v) { n++; v >>= 1; } return n; }

// Adapted from dartersfloss/hayt #187 (c220397a, GPL-3.0-or-later; see NOTICE):
// split draw counting, key construction, and table lookup out; skip
// CFAbsoluteTimeGetCurrent() on non-survey lookups; cache table results in a
// 256-entry direct-mapped cache serialized by submit_lock.
struct tile_draw_counts { u64 draws, instances; };

static inline void tile_count_draw(struct tile_draw_counts *counts, u64 k, u64 len, const u64 *cmd)
{
    if (k == K_DRAW && len == 6) { counts->draws++; counts->instances += cmd[4]; }
    else if (k == K_DRAW_INDEXED && len == 9) { counts->draws++; counts->instances += cmd[6]; }
    else if (k == K_DRAW_MESH || k == K_DRAW_GEOMETRY || k == K_INDIRECT) counts->draws++;
}

// Bits: survey side 0-1, color targets 2-5, depth 6, draws 7-11, instances 12+.
static uint32_t tile_kind_from_draws(const u64 *o, struct tile_draw_counts counts, int survey)
{
    uint32_t colors = 0;
    for (int i = 0; i < 8; i++) colors += o[5 * i] != 0;
    const uint32_t side = survey ? 1u + (uint32_t)((u64)CFAbsoluteTimeGetCurrent() % 3) : 0u;
    return side | colors << 2 | (uint32_t)(o[40] != 0) << 6 | tile_bits(counts.draws) << 7 | tile_bits(counts.instances) << 12;
}

static uint32_t tile_kind(const u64 *o, const u64 *w, u64 from, u64 words)
{
    struct tile_draw_counts counts = {0};
    for (u64 i = from; i < words;) {
        const u64 k = w[i] & 0xffff, l = (w[i] >> 16) & 0xffff;
        if (!l || l > words - i || k == K_END_PASS || k == K_PASS) break;
        tile_count_draw(&counts, k, l, w + i);
        i += l;
    }
    return tile_kind_from_draws(o, counts, 1);
}
static int tile_kinds_on(void)
{
    static int on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *e = getenv("WINMAC_METAL_TILE_KINDS");
        on = e && !strcmp(e, "1");
        if (on) fprintf(stderr, "winmac_metal: WINMAC_METAL_TILE_KINDS=1: tile sizes for %zu kinds of render pass\n", sizeof(tile_kinds) / sizeof(*tile_kinds));
    });
    return on;
}

struct tile_table_key { u64 width, height; unsigned colors, depth, draws, instances; };

static struct tile_table_key tile_make_table_key(const u64 *o, uint32_t kind)
{
    const uint32_t inst = kind >> 12;
    return (struct tile_table_key){
        o[48], o[49], kind >> 2 & 15, kind >> 6 & 1,
        (kind >> 7 & 31) / 2, (unsigned)(inst >= 3) + (inst >= 11)
    };
}

// 0 if the pass isn't in the table.
static uint32_t tile_table_side(struct tile_table_key key)
{
    for (size_t i = 0; i < sizeof(tile_kinds) / sizeof(*tile_kinds); i++) {
        const uint16_t *row = tile_kinds[i];
        if (row[0] == key.width && row[1] == key.height && row[2] == key.colors
            && row[3] == key.depth && row[4] == key.draws && row[5] == key.instances)
            return row[6] + 1u;
    }
    return 0;
}

static struct tile_draw_counts tile_collect_draws(const u64 *w, u64 from, u64 words)
{
    struct tile_draw_counts counts = {0};
    for (u64 i = from; i < words;) {
        const u64 k = w[i] & 0xffff, l = (w[i] >> 16) & 0xffff;
        if (!l || l > words - i || k == K_END_PASS || k == K_PASS) break;
        tile_count_draw(&counts, k, l, w + i);
        i += l;
    }
    return counts;
}

// Direct-mapped 256-entry cache over the six exact tile_kinds table fields.
// Zero-initialized keys can never match because width and height are non-zero.
// Caller must hold submit_lock.
static uint32_t m4_cached_tile_side(const u64 *o, struct tile_draw_counts counts)
{
    const struct tile_table_key key = tile_make_table_key(o, tile_kind_from_draws(o, counts, 0));
    if (!key.width || !key.height || key.width > UINT16_MAX || key.height > UINT16_MAX) return 0;
    const u64 packed = key.width | (key.height << 16) | ((u64)key.colors << 32) | ((u64)key.depth << 36)
        | ((u64)key.draws << 37) | ((u64)key.instances << 41);
    static struct { u64 key; uint32_t side; } cache[256];
    const unsigned slot = (unsigned)((packed * 0x9E3779B97F4A7C15ull) >> 56);
    if (cache[slot].key != packed) {
        cache[slot].key = packed;
        cache[slot].side = tile_table_side(key);
    }
    return cache[slot].side;
}

// 0 if the pass isn't in the table.
static uint32_t tile_kinds_side(const u64 *o, const u64 *w, u64 from, u64 words)
{
    if (!tile_kinds_on()) return 0;
    return tile_table_side(tile_make_table_key(o, tile_kind_from_draws(o, tile_collect_draws(w, from, words), 0)));
}
// 0: leave it, 1: 32x32, 2: 16x16, 3: 32x16
static void tile_set(id pass, uint32_t side)
{
    if (!side) return;
    [pass setTileWidth:side == 2 ? 16 : 32];
    [pass setTileHeight:side == 1 ? 32 : 16];
}
static void tile_survey_account(uint32_t kind, uint32_t w, uint32_t h, double ms)
{
    static struct { u64 key; double sum[3], sq[3]; unsigned n[3]; } t[512];
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static double said;
    const u64 key = (u64)(kind >> 2) << 32 | (u64)(w & 0xffff) << 16 | (h & 0xffff);
    const unsigned s = (kind & 3) - 1;
    os_unfair_lock_lock(&lock);
    unsigned at = (unsigned)((key * 0x9E3779B97F4A7C15ull) >> 55);
    for (unsigned k = 0; k < 512 && t[at].key && t[at].key != key; k++) at = (at + 1) & 511;
    if (!t[at].key || t[at].key == key) { t[at].key = key; t[at].sum[s] += ms; t[at].sq[s] += ms * ms; t[at].n[s]++; }
    const double now = CFAbsoluteTimeGetCurrent();
    if (!said) said = now;
    if (now - said >= 30) {
        for (unsigned i = 0; i < 512; i++) {
            if (!t[i].key || !t[i].n[0] || !t[i].n[1] || !t[i].n[2]) continue;
            const uint32_t k = (uint32_t)(t[i].key >> 32);
            fprintf(stderr, "winmac_metal: tile survey: %u x %u colors %u depth %u draws2 %u inst2 %u |", (unsigned)(t[i].key >> 16 & 0xffff),
                    (unsigned)(t[i].key & 0xffff), k & 15, k >> 4 & 1, k >> 5 & 31, k >> 10 & 63);
            for (int j = 0; j < 3; j++) fprintf(stderr, " %.4f %.4f %u", t[i].sum[j] / t[i].n[j], t[i].sq[j] / t[i].n[j], t[i].n[j]);
            fprintf(stderr, "\n");
        }
        fprintf(stderr, "winmac_metal: tile survey end\n");
        memset(t, 0, sizeof(t)); said = now;
    }
    os_unfair_lock_unlock(&lock);
}

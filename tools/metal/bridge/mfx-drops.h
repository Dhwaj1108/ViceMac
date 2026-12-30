// Ported from TheHandsomeShr3k/HybridMac (bobaknabe, GPL-3.0-or-later, https://github.com/TheHandsomeShr3k/HybridMac).
// `WINMAC_METALFX_DROPS=1` (opt-in, off by default): raindrops no longer leave small boxes in MetalFX's picture.
//
// A raindrop is one or two points wide, falls by dozens of points from one picture to the next and says so in the title's motion picture.
// MetalFX's temporal scaler lets the nearest thing around a point say where that point was, which is right for the edge of a car. Around a
// drop it is wrong: a box of five points is fetched from where the drop was, far away, and shows whatever was there. So the scaler gets a
// depth picture of its own (R32Float), in which something that thin and that fast is as far away as what is behind it. The title's own
// depth is never written, and nothing but the scaler gets this one.

#define DROP_MATH \
    static int drop_past(float across, float along, float least) \
    { \
        const float a = across * across, b = along * along; \
        return a + b >= least * least && b >= a && a + b < 4096.0f * 4096.0f; \
    } \
    static float drop_depth(float own, float a, float b) { return own > a && own > b ? (fmin)(a, b) : own; } \
    static int drop_reach(int height) { return height >= 1080 ? height / 360 : 2; }

#define DROP_TEXT2(...) #__VA_ARGS__
#define DROP_TEXT(...) DROP_TEXT2(__VA_ARGS__)
struct drop_args { uint32_t w, h; float scale_x, scale_y, least, far_z, pad[2]; };
enum { DROP_FAR = 20 };

static const char *DROP_SOURCE =
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    DROP_TEXT(DROP_MATH) "\n"
    "struct Args { uint2 size; float2 scale; float least; float far_z; float2 pad; };\n"
    "typedef texture2d<float, access::read> Picture;\n"
    "typedef depth2d<float, access::read> Deep;\n"
    "static float at(Deep deep, uint2 p) { return deep.read(p); }\n"
    "static float at(Picture deep, uint2 p) { return deep.read(p).r; }\n"
    "template <class D> static float seen(D deep, Picture motion, uint2 p, constant Args &a)\n"
    "{\n"
    "    const float own = at(deep, p);\n"
    "    if (!(own > a.far_z)) return own;\n"
    "    const float2 m = motion.read(p).xy * a.scale;\n"
    "    const int2 last = int2(a.size) - 1;\n"
    "    for (int way = 0; way < 2; way++) {\n"
    "        const int2 to = (way ? int2(0, 1) : int2(1, 0)) * drop_reach(int(a.size.y));\n"
    "        const uint2 one = uint2(max(int2(p) - to, int2(0))), other = uint2(min(int2(p) + to, last));\n"
    "        const float2 n = m - motion.read(one).xy * a.scale;\n"
    "        if (!drop_past(way ? n.y : n.x, way ? n.x : n.y, a.least)) continue;\n"
    "        const float2 o = m - motion.read(other).xy * a.scale;\n"
    "        if (drop_past(way ? o.y : o.x, way ? o.x : o.y, a.least)) return drop_depth(own, at(deep, one), at(deep, other));\n"
    "    }\n"
    "    return own;\n"
    "}\n"
    "#define DROPS(NAME, DEEP) \\\n"
    "kernel void NAME(DEEP deep [[texture(0)]], Picture motion [[texture(1)]], texture2d<float, access::write> to [[texture(2)]], \\\n"
    "                 constant Args &a [[buffer(0)]], uint2 p [[thread_position_in_grid]]) \\\n"
    "{ \\\n"
    "    if (any(p >= a.size)) return; \\\n"
    "    to.write(float4(seen(deep, motion, p, a), 0.0f, 0.0f, 0.0f), p); \\\n"
    "}\n"
    "DROPS(mfx_drops, Deep)\n"
    "DROPS(mfx_drops_r32f, Picture)\n";

static int drop_fit(struct drop_args *a, uint64_t flags, uint32_t w, uint32_t h,
                    uint64_t depth_w, uint64_t depth_h, uint64_t motion_w, uint64_t motion_h,
                    float scale_x, float scale_y, float near_z)
{
    const int at_output_size = (flags & 0x2ull) != 0, reversed = (flags & 0x8ull) != 0;
    if (at_output_size || !reversed || !w || !h || depth_w < w || depth_h < h
        || motion_w < w || motion_h < h || !isfinite(scale_x) || !isfinite(scale_y)) return 0;
    *a = (struct drop_args){
        .w = w, .h = h, .scale_x = scale_x, .scale_y = scale_y,
        .least = 8.0f * (float)h / 720.0f,
        .far_z = near_z > 0.0f && isfinite(near_z) ? near_z / (float)DROP_FAR : 0.0f,
    };
    return 1;
}

#ifdef __OBJC__
static id<MTLTexture> drop_depth_tex;
static u64 drop_depth_w, drop_depth_h, drop_depth_fmt, drop_depth_usage;
static id<MTLComputePipelineState> drop_pso[2];

static int drop_is_depth_format(MTLPixelFormat fmt)
{
    switch (fmt) {
        case MTLPixelFormatDepth16Unorm:
        case MTLPixelFormatDepth32Float:
        case MTLPixelFormatDepth32Float_Stencil8:
#if TARGET_OS_OSX
        case MTLPixelFormatDepth24Unorm_Stencil8:
#endif
            return 1;
        default:
            return 0;
    }
}

static int drop_ready(void)
{
    static _Atomic int made; // 1: compiling, 2: ready
    const int now = atomic_load_explicit(&made, memory_order_acquire);
    if (now || !device) return now == 2;
    atomic_store(&made, 1);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSError *e = nil;
        MTLCompileOptions *options = [MTLCompileOptions new];
        options.mathMode = MTLMathModeSafe;
        id<MTLLibrary> lib = [device newLibraryWithSource:@(DROP_SOURCE) options:options error:&e];
        NSString *names[2] = { @"mfx_drops", @"mfx_drops_r32f" };
        for (int i = 0; i < 2; i++) {
            id<MTLFunction> f = [lib newFunctionWithName:names[i]];
            drop_pso[i] = f ? [device newComputePipelineStateWithFunction:f error:&e] : nil;
            if (!drop_pso[i]) {
                fprintf(stderr, "winmac_metal: WINMAC_METALFX_DROPS: no kernel (%s), MetalFX gets the title's depth\n",
                        e.localizedDescription.UTF8String ?: "?");
                return;
            }
        }
        fprintf(stderr, "winmac_metal: WINMAC_METALFX_DROPS=1: raindrop depth guard ready\n");
        atomic_store_explicit(&made, 2, memory_order_release);
    });
    return 0;
}

// Opt-in (default 0). Set WINMAC_METALFX_DROPS=1 to enable.
static int drop_on(void)
{
    static int asked = -1;
    if (asked < 0) {
        const char *e = getenv("WINMAC_METALFX_DROPS");
        asked = e && !strcmp(e, "1");
    }
    return asked && drop_ready();
}
#endif

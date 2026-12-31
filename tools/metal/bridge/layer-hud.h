// The Metal layer on a window (make_layer), the FPS overlay's numbers (fill_fps_hud) and the present pipelines
// (make_present_pipeline), moved out of tools/macos/metal-bridge.sh to keep that file under the repository's
// 512 KiB limit.
// Included once, at the same place, inside the bridge source.

#include <notify.h>

// `WINMAC_METAL_QUIT_KEY=1` makes Command-Q end the game at once (`_exit`; the launcher's wrappers see the process end
// and tidy up), where Wine's own Quit asks the title, which may not answer. Unsaved progress is lost, as with a force
// quit. Main thread only.
// F9 cycles the live HUD mode: Full Hi-Fi Graph (0) -> Compact Pill (1) -> Off (2) -> Full Graph (0).
static _Atomic int hud_style_live = -1; // -1: read env, 0: pro graph, 1: compact classic, 2: off
static _Atomic int hud_scale_live = 0;  // 0: env/auto (2.0), 1..6: live scale override

static int hud_style_env(void)
{
    const char *st = getenv("WINMAC_METAL_HUD_STYLE");
    return (st && strcmp(st, "classic") == 0) ? 1 : 0;
}

static int hud_mode_now(void)
{
    int live = atomic_load_explicit(&hud_style_live, memory_order_relaxed);
    return (live >= 0 && live <= 2) ? live : hud_style_env();
}

static void install_hud_key_main(void)
{
    static int installed;
    if (installed) return;
    installed = 1;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
        // kVK_F9 = 101, ignore modifiers (except function key bit that Mac keyboards set for F9).
        if (event.keyCode == 101 && !(mods & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift))) {
            int cur = hud_mode_now();
            int next = (cur + 1) % 3;
            atomic_store_explicit(&hud_style_live, next, memory_order_relaxed);
            fprintf(stderr, "winmac_metal: F9 HUD mode -> %s\n", next == 0 ? "full graph" : next == 1 ? "compact" : "off");
            return nil;
        }
        return event;
    }];
}

static void install_quit_key_main(void)
{
    static int installed;
    if (installed) return;
    installed = 1;
    const char *quit = getenv("WINMAC_METAL_QUIT_KEY");
    if (!quit || strcmp(quit, "1") != 0) return;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
        if ((mods & NSEventModifierFlagCommand) && !(mods & (NSEventModifierFlagControl | NSEventModifierFlagOption))
            && [event.charactersIgnoringModifiers caseInsensitiveCompare:@"q"] == NSOrderedSame) {
            fprintf(stderr, "winmac_metal: Command-Q: the game ends now\n");
            fflush(stderr);
            _exit(0);
        }
        return event;
    }];
}

// 2: a Metal layer on window `hwnd`'s client area, through winemac.
struct layer_args { u64 hwnd, ok, width, height; char err[128]; };
static NTSTATUS make_layer(void *p)
{
    struct layer_args *a = p;
    @autoreleasepool {
        if (!device) {
            SAY(a->err, "no device yet");
            return 0;
        }
        if (!macdrv) macdrv = dlsym(RTLD_DEFAULT, "macdrv_functions");
        if (!macdrv) {
            SAY(a->err, "winemac's macdrv_functions not found");
            return 0;
        }
        if (!layer) {
            void *data = macdrv->get_win_data((void *)a->hwnd);
            if (!data) {
                SAY(a->err, "no winemac data for the window");
                return 0;
            }
            void *view = *(void **)((char *)data + 24);
            metal_view = view ? macdrv->view_create_metal_view(view, (__bridge void *)device) : NULL;
            layer = metal_view ? (__bridge CAMetalLayer *)macdrv->view_get_metal_layer(metal_view) : nil;
            macdrv->release_win_data(data);
            if (!layer) {
                SAY(a->err, view ? "no Metal layer on the window's view" : "the window has no view yet");
                return 0;
            }
            // `WINMAC_HDR`: asked here, as hdr_headroom goes to the main thread itself.
            int hdr = hdr_on();
#if WINMAC_HAVE_MFX_FG
            // HDR turned on in the settings menu, not by the launcher: the HUD is kept out of generated frames all the same.
            if (hdr && !getenv("WINMAC_METALFX_FG_SCENE")) fg_scene_enabled = fg_project_enabled;
#endif
            macdrv->on_main_thread(^{
                layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
                // The title writes sRGB-encoded colour. A layer with no colour space (the default, and Wine's
                // view sets none) is not colour matched, so a wide-gamut (Display P3) screen shows it
                // over-saturated. `WINMAC_METAL_COLORSPACE=0` leaves the layer unmatched, as before.
                const char *cs = getenv("WINMAC_METAL_COLORSPACE");
                if (!(cs && strcmp(cs, "0") == 0)) {
                    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
                    layer.colorspace = srgb;
                    CGColorSpaceRelease(srgb);
                }
                // HDR10 output (hdr.h) replaces both: BGR10A2, BT.2020 PQ, EDR.
                if (hdr) hdr_tag_layer(layer);
                // `WINMAC_METAL_DISPLAY_SYNC=0` presents without waiting for the display's refresh,
                // lifting the cap at the display rate (tearing possible). Default: on, as before.
                const char *ds = getenv("WINMAC_METAL_DISPLAY_SYNC");
                if (ds && strcmp(ds, "0") == 0) layer.displaySyncEnabled = NO;
                // WINMAC_METAL_COMPOSITED=1 forces WindowServer compositing instead of Direct-to-Display
                // scanout (avoids macOS 27 ProMotion magenta horizontal tearing bands at high refresh).
                const char *comp = getenv("WINMAC_METAL_COMPOSITED");
                if (comp && strcmp(comp, "1") == 0) layer.opaque = NO;
                NSView *metal = (__bridge NSView *)metal_view;
                if ([metal isKindOfClass:[NSView class]]) install_left_title(metal.window);
#if defined(__aarch64__)
                sync_arm64_metal_view(metal_view);
#endif
                install_quit_key_main();
                install_hud_key_main();
                install_mouse_monitor_main();
            });
        }
        CGSize size = fit_layer();
        a->width = size.width;
        a->height = size.height;
        a->ok = 1;
    }
    return 0;
}

// The present pass: a full-screen triangle that samples the plane at the
// nearest texel centre for each drawable pixel (composite.rs's rule), plus
// an optional live FPS HUD pill (disable with WINMAC_METAL_FPS_OVERLAY=0).
static id<MTLRenderPipelineState> present_pipeline, present_linear_pipeline, overlay_pipeline, fps_hud_pipeline, panel_pipeline;
// Drawn linear: when asked for (`filter` 1), or when MetalFX (2) made no `scaled` picture (it cannot shrink) and the
// sizes differ. The frame generation guards read linear then too (`filter != 0`), so real and made frames match.
static BOOL present_linear(int filter, id<MTLTexture> plane, id<MTLTexture> scaled, MTLViewport viewport)
{
    if (!present_linear_pipeline || scaled) return NO;
    return filter == 1 || (filter == 2 && (viewport.width != plane.width || viewport.height != plane.height));
}
// The counter's rows: 0 the frame rate and time,
// 1 the Mac's CPU, the program's memory, and thermal pressure (HEAT 0-4, adapted from earlier GPL-3.0-or-later
// projects, see NOTICE), 2 and 3 the pipeline queue while pipelines are being made, with a bar under
// them. 32 glyphs a row; a glyph's top bit marks it dim (labels, units), the next one marks it on a chip of its own
// (WinMac's: frame generation making frames).
struct fps_hud_uniform {
    float rect[4];
    float inv_target[4];   // [inv_w, inv_h, sc, style (0=classic, 1=ViceMac pro)]
    float color[4];        // primary FPS status color
    uint32_t count0, fps_chars, count1, count2;
    uint32_t count3, bar_on;
    float bar_frac, bar_w;
    uint32_t count4, pad0, pad1, pad2;
    float meters[4];       // [cpu_frac, ram_frac, thermal_norm (0..1), fg_factor (0=off, 2/3/4=FG)]
    float graph_stats[4];  // [head_idx, sample_count, scale_max_ms, fg_active (0/1)]
    float graph_ms[48];    // ring buffer of last 48 frame times (ms)
    uint8_t chars[160];    // 5 rows x 32 glyphs
};
static id<MTLRenderPipelineState> fg_guard_pipeline, fg_edge_pipeline, fg_guard_split_pipeline, fg_edge_split_pipeline, fg_moved_pipeline, fg_moved_split_pipeline;
// `out_colour()`: what an SDR colour is on the layer; the colour itself unless hdr.h's OUT_COLOUR_SOURCE comes
// first (`WINMAC_HDR`), so SDR output compiles to the same shaders as before.
static NSString *const PRESENT_SOURCE = @
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "#ifndef WINMAC_OUT_COLOUR\n"
    "#define out_colour(c) (c)\n"
    "#endif\n"
    "#ifndef MADE\n" // the made picture at a pixel; the edge filter's own scaling with present-edge.h's EDGE_GUARDS
    "#define MADE(t, uv) (linear ? t.sample(bilinear, uv).rgb : t.sample(point, uv).rgb)\n"
    "#endif\n"
    "struct V { float4 position [[position]]; float2 uv; };\n"
    "vertex V present_vertex(uint id [[vertex_id]]) {\n"
    "    float2 uv = float2((id << 1) & 2, id & 2);\n"
    "    V v; v.position = float4(uv * float2(2, -2) + float2(-1, 1), 0, 1); v.uv = uv; return v;\n"
    "}\n"
    "fragment float4 present_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv * float2(size)), size - 1);\n"
    "    return float4(out_colour(plane.read(at).rgb), 1);\n"
    "}\n"
    "fragment float4 present_linear_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "    return float4(out_colour(plane.sample(s, v.uv).rgb), 1);\n"
    "}\n"
    "inline float3 guard_color(float3 m, float3 a, float3 b) {\n"
    "    float3 center = (a + b) * 0.5f;\n"
    "    float3 luma = float3(0.2126f, 0.7152f, 0.0722f);\n"
    "    float change = dot(abs(a - b), luma);\n"
    "    float error = dot(m - center, luma);\n"
    "    float agree = 1.0f - smoothstep(0.065f, 0.21f, change);\n"
    "    float reject = smoothstep(0.008f, 0.038f, abs(error) - 0.6f * change);\n"
    "    // A bright marking can cross this pixel entirely between real frames.\n"
    "    float highlight = smoothstep(0.81f, 0.94f, dot(m, luma)) * smoothstep(0.02f, 0.08f, error);\n"
    "    return mix(m, center, agree * reject * (1.0f - highlight));\n"
    "}\n"
    "inline bool is_ui_pixel(texture2d<float> ui, texture2d<float> curr, float2 uv, bool expand) {\n"
    "    int2 sz = int2(curr.get_width(), curr.get_height());\n"
    "    int2 p = clamp(int2(uv * float2(sz)), int2(0), sz - 1);\n"
    "    float3 d0 = abs(ui.read(uint2(p)).rgb - curr.read(uint2(p)).rgb);\n"
    "    if (max(max(d0.r, d0.g), d0.b) > 0.002f) return true;\n"
    "    if (!expand) return false;\n"
    "    for (int dy = -1; dy <= 1; ++dy) {\n"
    "        for (int dx = -1; dx <= 1; ++dx) {\n"
    "            if (dx == 0 && dy == 0) continue;\n"
    "            uint2 q = uint2(clamp(p + int2(dx, dy), int2(0), sz - 1));\n"
    "            float3 dn = abs(ui.read(q).rgb - curr.read(q).rgb);\n"
    "            if (max(max(dn.r, dn.g), dn.b) > 0.002f) return true;\n"
    "        }\n"
    "    }\n"
    "    return false;\n"
    "}\n"
    "inline float3 edge_guard_color(float3 guarded, float3 b, float2 uv, texture2d<float> prev,\n"
    "    texture2d<float> curr, texture2d<float, access::read> motion,\n"
    "    texture2d<float, access::read> depth, float4 params) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    // A slow foreground silhouette can pick up road pixels even when\n"
    "    // the two rendered colours disagree because the camera is bobbing.\n"
    "    float3 difference = abs(guarded - b);\n"
    "    if (max(max(difference.r, difference.g), difference.b) < 0.025f) return guarded;\n"
    "    int2 size = int2(motion.get_width(), motion.get_height());\n"
    "    int2 p = clamp(int2(uv * float2(size)), int2(0), size - 1);\n"
    "    float2 velocity = motion.read(uint2(p)).xy * params.xy;\n"
    "    float speed = length(velocity);\n"
    "    float z = depth.read(uint2(p)).r;\n"
    "    float nearZ = params.z > 0 ? z : 1.0f - z;\n"
    "    if (!isfinite(speed) || speed >= 8.0f || nearZ <= 0.0f) return guarded;\n"
    "    // Require a depth step and a large velocity jump at the same edge.\n"
    "    // This also works on side views, with either depth convention.\n"
    "    constexpr int2 taps[] = { int2(0,3), int2(0,-3), int2(3,0), int2(-3,0),\n"
    "                              int2(0,8), int2(0,-8), int2(8,0), int2(-8,0) };\n"
    "    float edge = 0;\n"
    "    for (uint i = 0; i < 8; ++i) {\n"
    "        uint2 q = uint2(clamp(p + taps[i], int2(0), size - 1));\n"
    "        float other = depth.read(q).r;\n"
    "        other = params.z > 0 ? other : 1.0f - other;\n"
    "        float2 mv = motion.read(q).xy * params.xy;\n"
    "        float jump = length(mv - velocity);\n"
    "        if (other < nearZ * 0.93f && length(mv) > speed + 6.0f)\n"
    "            edge = max(edge, smoothstep(6.0f, 14.0f, jump));\n"
    "    }\n"
    "    if (edge <= 0) return guarded;\n"
    "    // Reconstruct the foreground halfway along its own motion. Refuse\n"
    "    // the correction where the two reprojected samples do not agree.\n"
    "    float2 delta = velocity * 0.5f / float2(size);\n"
    "    float3 now = curr.sample(bilinear, uv - delta).rgb;\n"
    "    float3 old = prev.sample(bilinear, uv + delta).rgb;\n"
    "    float confidence = 1.0f - smoothstep(0.06f, 0.18f, length(now - old));\n"
    "    float weight = edge * confidence * (1.0f - smoothstep(4.0f, 8.0f, speed));\n"
    "    return mix(guarded, (now + old) * 0.5f, weight);\n"
    "}\n"
    "fragment float4 fg_guard_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    constant uint &linear [[buffer(0)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(guard_color(m, a, b), 1);\n"
    "}\n"
    "fragment float4 fg_guard_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float> ui [[texture(3)]], constant uint &linear [[buffer(0)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(guard_color(m, a, b), 1);\n"
    "}\n"
    "fragment float4 fg_edge_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(edge_guard_color(guard_color(m, a, b), b, v.uv, prev, curr, motion, depth, params), 1);\n"
    "}\n"
    "fragment float4 fg_edge_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    texture2d<float> ui [[texture(5)]], constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    return float4(edge_guard_color(guard_color(m, a, b), b, v.uv, prev, curr, motion, depth, params), 1);\n"
    "}\n"
    "// How well motion `v` (render pixels, from the current picture back to the one before) explains the made colour: both\n"
    "// ends show one colour, and the made pixel has it. Measured against `off`, what mending would change, so dim light counts.\n"
    "inline float moved_by(float3 m, float off, float2 v, float2 uv, float2 size, float2 out, texture2d<float> prev, texture2d<float> curr) {\n"
    "    if (!all(isfinite(v))) return 0;\n"
    "    constexpr sampler s(filter::linear, address::clamp_to_edge);\n"
    "    float2 half_way = 0.5f * v / size;\n"
    "    float gone = smoothstep(1.0f, 3.0f, length(half_way * out));\n"
    "    if (gone <= 0) return 0;\n"
    "    float3 now = curr.sample(s, uv - half_way).rgb, old = prev.sample(s, uv + half_way).rgb;\n"
    "    float3 same = abs(now - old), a = abs(m - now), b = abs(m - old);\n"
    "    float differ = max(max(same.r, same.g), same.b), near = min(max(max(a.r, a.g), a.b), max(max(b.r, b.g), b.b));\n"
    "    return gone * (1.0f - smoothstep(0.35f, 0.8f, differ / off)) * (1.0f - smoothstep(0.35f, 0.8f, near / off));\n"
    "}\n"
    "inline float2 motion_at(texture2d<float, access::read> motion, float2 p, float2 size, float4 params) {\n"
    "    return motion.read(uint2(clamp(p * size, float2(0), size - 1.0f))).xy * params.xy;\n"
    "}\n"
    "// guard_color by the strongest channel, not by luma, where red counts a fifth: the light of a car's tail lamps on the\n"
    "// road moves with the car while its motion says road, so the made picture tears it. Where both rendered pictures agree\n"
    "// that colour is put back, unless something that moved explains the made one (a lamp or a window passing).\n"
    "inline float3 moved_guard_color(float3 m, float3 a, float3 b, float2 uv, texture2d<float> prev, texture2d<float> curr,\n"
    "    texture2d<float, access::read> motion, float4 params) {\n"
    "    float3 center = (a + b) * 0.5f, luma = float3(0.2126f, 0.7152f, 0.0722f);\n"
    "    float3 d = abs(a - b), e = abs(m - center);\n"
    "    float change = max(max(d.r, d.g), d.b), off = max(max(e.r, e.g), e.b);\n"
    "    float reject = max(smoothstep(0.008f, 0.038f, abs(dot(m - center, luma)) - 0.6f * dot(d, luma)),\n"
    "                       smoothstep(0.02f, 0.06f, off - 0.6f * change));\n"
    "    float weight = (1.0f - smoothstep(0.08f, 0.26f, change)) * reject;\n"
    "    if (weight <= 0.004f) return m;\n"
    "    off = max(off, 0.012f);\n"
    "    float2 size = float2(motion.get_width(), motion.get_height()), out = float2(curr.get_width(), curr.get_height());\n"
    "    float2 v = motion_at(motion, uv, size, params);\n"
    "    float trust = moved_by(m, off, v, uv, size, out, prev, curr);\n"
    "    if (trust < 0.99f && all(isfinite(v))) trust = max(trust, moved_by(m, off, motion_at(motion, uv - 0.5f * v / size, size, params), uv, size, out, prev, curr));\n"
    "    constexpr float2 taps[] = { float2(12, 0), float2(-12, 0), float2(0, 12), float2(0, -12),\n"
    "                                float2(32, 0), float2(-32, 0), float2(0, 32), float2(0, -32) };\n"
    "    for (uint i = 0; i < 8 && trust < 0.99f; ++i)\n"
    "        trust = max(trust, moved_by(m, off, motion_at(motion, uv + taps[i] / out, size, params), uv, size, out, prev, curr));\n"
    "    return mix(m, center, weight * (1.0f - trust));\n"
    "}\n"
    "fragment float4 fg_moved_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    float3 c = moved_guard_color(m, a, b, v.uv, prev, curr, motion, params);\n"
    "    return float4(params.w > 0 ? edge_guard_color(c, b, v.uv, prev, curr, motion, depth, params) : c, 1);\n"
    "}\n"
    "fragment float4 fg_moved_split_fragment(V v [[stage_in]], texture2d<float> mid [[texture(0)]],\n"
    "    texture2d<float> prev [[texture(1)]], texture2d<float> curr [[texture(2)]],\n"
    "    texture2d<float, access::read> motion [[texture(3)]], texture2d<float, access::read> depth [[texture(4)]],\n"
    "    texture2d<float> ui [[texture(5)]], constant uint &linear [[buffer(0)]], constant float4 &params [[buffer(1)]]) {\n"
    "    constexpr sampler bilinear(filter::linear, address::clamp_to_edge);\n"
    "    constexpr sampler point(filter::nearest, address::clamp_to_edge);\n"
    "    float3 m = MADE(mid, v.uv);\n"
    "    bool expand = linear != 0 || mid.get_width() != curr.get_width() || mid.get_height() != curr.get_height();\n"
    "    if (is_ui_pixel(ui, curr, v.uv, expand)) return float4(m, 1);\n"
    "    float3 a = linear ? prev.sample(bilinear, v.uv).rgb : prev.sample(point, v.uv).rgb;\n"
    "    float3 b = linear ? curr.sample(bilinear, v.uv).rgb : curr.sample(point, v.uv).rgb;\n"
    "    float3 c = moved_guard_color(m, a, b, v.uv, prev, curr, motion, params);\n"
    "    return float4(params.w > 0 ? edge_guard_color(c, b, v.uv, prev, curr, motion, depth, params) : c, 1);\n"
    "}\n"
    "fragment float4 overlay_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv * float2(size)), size - 1);\n"
    "    float4 c = plane.read(at);\n"
    "    if (c.a <= 0.0f) discard_fragment();\n"
    "    return float4(out_colour(c.rgb), c.a);\n"
    "}\n"
    "struct FpsHud {\n"
    "    float4 rect;\n"
    "    float4 inv_target;\n"
    "    float4 color;\n"
    "    uint count0, fps_chars, count1, count2;\n"
    "    uint count3, bar_on;\n"
    "    float bar_frac, bar_w;\n"
    "    uint count4, pad0, pad1, pad2;\n"
    "    float4 meters;\n"
    "    float4 graph_stats;\n"
    "    float graph_ms[48];\n"
    "    uchar chars[160];\n"
    "};\n"
    "constant uchar kHudGlyphs[56][7] = {\n"
    "    {0x0E,0x11,0x13,0x15,0x19,0x11,0x0E},\n" // 0
    "    {0x04,0x0C,0x04,0x04,0x04,0x04,0x0E},\n" // 1
    "    {0x0E,0x11,0x01,0x06,0x08,0x10,0x1F},\n" // 2
    "    {0x0E,0x11,0x01,0x06,0x01,0x11,0x0E},\n" // 3
    "    {0x02,0x06,0x0A,0x12,0x1F,0x02,0x02},\n" // 4
    "    {0x1F,0x10,0x1E,0x01,0x01,0x11,0x0E},\n" // 5
    "    {0x0E,0x10,0x1E,0x11,0x11,0x11,0x0E},\n" // 6
    "    {0x1F,0x01,0x02,0x04,0x08,0x08,0x08},\n" // 7
    "    {0x0E,0x11,0x11,0x0E,0x11,0x11,0x0E},\n" // 8
    "    {0x0E,0x11,0x11,0x0F,0x01,0x01,0x0E},\n" // 9
    "    {0x00,0x00,0x00,0x00,0x00,0x0C,0x0C},\n" // 10: .
    "    {0x00,0x00,0x00,0x00,0x00,0x00,0x00},\n" // 11: space
    "    {0x1F,0x10,0x10,0x1E,0x10,0x10,0x10},\n" // 12: F
    "    {0x1E,0x11,0x11,0x1E,0x10,0x10,0x10},\n" // 13: P
    "    {0x0F,0x10,0x10,0x0E,0x01,0x01,0x1E},\n" // 14: S
    "    {0x00,0x00,0x1A,0x15,0x15,0x11,0x11},\n" // 15: m
    "    {0x00,0x00,0x0F,0x10,0x0E,0x01,0x1E},\n" // 16: s
    "    {0x00,0x00,0x00,0x1F,0x00,0x00,0x00},\n" // 17: -
    "    {0x00,0x00,0x00,0x04,0x00,0x00,0x00},\n" // 18: dot sep
    "    {0x0E,0x11,0x10,0x10,0x10,0x11,0x0E},\n" // 19: C
    "    {0x11,0x11,0x11,0x11,0x11,0x11,0x0E},\n" // 20: U
    "    {0x18,0x19,0x02,0x04,0x08,0x13,0x03},\n" // 21: %
    "    {0x1E,0x11,0x11,0x1E,0x14,0x12,0x11},\n" // 22: R
    "    {0x0E,0x11,0x11,0x1F,0x11,0x11,0x11},\n" // 23: A
    "    {0x11,0x1B,0x15,0x15,0x11,0x11,0x11},\n" // 24: M
    "    {0x0E,0x11,0x10,0x17,0x11,0x11,0x0F},\n" // 25: G
    "    {0x00,0x00,0x0E,0x11,0x11,0x11,0x0E},\n" // 26: o
    "    {0x00,0x00,0x1E,0x11,0x1E,0x10,0x10},\n" // 27: p
    "    {0x04,0x00,0x0C,0x04,0x04,0x04,0x0E},\n" // 28: i
    "    {0x0C,0x04,0x04,0x04,0x04,0x04,0x0E},\n" // 29: l
    "    {0x00,0x00,0x1E,0x11,0x11,0x11,0x11},\n" // 30: n
    "    {0x00,0x00,0x0F,0x11,0x0F,0x01,0x0E},\n" // 31: g
    "    {0x1F,0x04,0x04,0x04,0x04,0x04,0x04},\n" // 32: T
    "    {0x00,0x00,0x0E,0x11,0x1F,0x10,0x0E},\n" // 33: e
    "    {0x00,0x00,0x11,0x0A,0x04,0x0A,0x11},\n" // 34: x
    "    {0x04,0x04,0x0E,0x04,0x04,0x05,0x02},\n" // 35: t
    "    {0x00,0x00,0x11,0x11,0x11,0x11,0x0F},\n" // 36: u
    "    {0x00,0x00,0x16,0x19,0x10,0x10,0x10},\n" // 37: r
    "    {0x10,0x10,0x16,0x19,0x11,0x11,0x11},\n" // 38: h
    "    {0x00,0x00,0x0E,0x01,0x0F,0x11,0x0F},\n" // 39: a
    "    {0x01,0x01,0x0D,0x13,0x11,0x11,0x0F},\n" // 40: d
    "    {0x06,0x09,0x08,0x1C,0x08,0x08,0x08},\n" // 41: f
    "    {0x00,0x0C,0x0C,0x00,0x0C,0x0C,0x00},\n" // 42: :
    "    {0x1F,0x10,0x10,0x1E,0x10,0x10,0x1F},\n" // 43: E
    "    {0x11,0x11,0x11,0x1F,0x11,0x11,0x11},\n" // 44: H
    "    {0x11,0x11,0x11,0x11,0x11,0x0A,0x04},\n" // 45: V
    "    {0x0E,0x04,0x04,0x04,0x04,0x04,0x0E},\n" // 46: I
    "    {0x11,0x11,0x11,0x15,0x15,0x1B,0x11},\n" // 47: W
    "    {0x10,0x10,0x10,0x10,0x10,0x10,0x1F},\n" // 48: L
    "    {0x11,0x19,0x15,0x13,0x11,0x11,0x11},\n" // 49: N
    "    {0x0E,0x11,0x11,0x11,0x11,0x11,0x0E},\n" // 50: O
    "    {0x01,0x02,0x02,0x04,0x08,0x08,0x10},\n" // 51: /
    "    {0x1E,0x11,0x11,0x1E,0x11,0x11,0x1E},\n" // 52: B
    "    {0x11,0x12,0x14,0x18,0x14,0x12,0x11},\n" // 53: K
    "    {0x1E,0x11,0x11,0x11,0x11,0x11,0x1E},\n" // 54: D
    "    {0x10,0x08,0x04,0x02,0x04,0x08,0x10},\n" // 55: >
    "};\n"
    // The glyph cell at `gp` (glyph pixels from the text's corner): its row (10 glyph pixels apart), its index in the
    // row and its raw code, with `ry` the cell's line (-1 to 8: a chip reaches a pixel above and below the glyph).
    "static inline bool hud_cell(int2 gp, constant FpsHud &h, thread uint &row_out, thread uint &ci_out, thread int &ry_out, thread uchar &raw_out) {\n"
    "    if (gp.x < 0 || gp.y < -1) return false;\n"
    "    uint yy = uint(gp.y + 1);\n"
    "    uint row = yy / 10u;\n"
    "    int ry = int(yy % 10u) - 1;\n"
    "    if (row > 3u) return false;\n"
    "    uint cnt = row == 0u ? h.count0 : row == 1u ? h.count1 : row == 2u ? h.count2 : h.count3;\n"
    "    uint ci = uint(gp.x) / 6u;\n"
    "    if (ci >= cnt) return false;\n"
    "    row_out = row; ci_out = ci; ry_out = ry;\n"
    "    raw_out = h.chars[row * 32u + ci];\n"
    "    return true;\n"
    "}\n"
    "static inline bool hud_cell_pro(int2 gp, constant FpsHud &h, thread uint &row_out, thread uint &ci_out, thread int &ry_out, thread uchar &raw_out) {\n"
    "    if (gp.x < 0) return false;\n"
    "    uint row = 5u; int ry = -99;\n"
    "    if (gp.y >= -1 && gp.y <= 7)       { row = 0u; ry = gp.y; }\n"
    "    else if (gp.y >= 10 && gp.y <= 18) { row = 1u; ry = gp.y - 11; }\n"
    "    else if (gp.y >= 48 && gp.y <= 56) { row = 2u; ry = gp.y - 49; }\n"
    "    else if (gp.y >= 58 && gp.y <= 66) { row = 3u; ry = gp.y - 59; }\n"
    "    else if (gp.y >= 68 && gp.y <= 76) { row = 4u; ry = gp.y - 69; }\n"
    "    else return false;\n"
    "    uint cnt = row == 0u ? h.count0 : row == 1u ? h.count1 : row == 2u ? h.count2 : row == 3u ? h.count3 : h.count4;\n"
    "    uint ci = uint(gp.x) / 6u;\n"
    "    if (ci >= cnt) return false;\n"
    "    row_out = row; ci_out = ci; ry_out = ry;\n"
    "    raw_out = h.chars[row * 32u + ci];\n"
    "    return true;\n"
    "}\n"
    "static inline bool hud_lit(int2 gp, int ry, uchar raw) {\n"
    "    uint gx = uint(gp.x) % 6u;\n"
    "    uchar g = raw & 0x3Fu;\n"
    "    if (ry < 0 || ry >= 7 || gx >= 5u || g >= 56u) return false;\n"
    "    return ((kHudGlyphs[g][ry] >> (4u - gx)) & 1u) != 0u;\n"
    "}\n"
    "static inline float3 vicemac_grad(float t) {\n"
    "    float3 pink = float3(1.00, 0.36, 0.69);\n"
    "    float3 viol = float3(0.71, 0.48, 1.00);\n"
    "    float3 cyan = float3(0.34, 0.72, 1.00);\n"
    "    t = clamp(t, 0.0, 1.0);\n"
    "    return t < 0.5 ? mix(pink, viol, t * 2.0) : mix(viol, cyan, (t - 0.5) * 2.0);\n"
    "}\n"
    "static inline float3 frame_ms_color(float ms) {\n"
    "    if (ms <= 18.0) return float3(0.28, 0.88, 1.00);\n"
    "    if (ms <= 33.5) return mix(float3(0.24, 0.96, 0.58), float3(0.45, 0.96, 0.45), (ms - 18.0) / 15.5);\n"
    "    if (ms <= 46.0) return mix(float3(1.00, 0.84, 0.24), float3(1.00, 0.58, 0.22), (ms - 33.5) / 12.5);\n"
    "    return float3(1.00, 0.34, 0.56);\n"
    "}\n"
    "vertex V fps_hud_vertex(uint id [[vertex_id]], constant FpsHud &h [[buffer(0)]]) {\n"
    "    const float2 c[6] = { float2(0,0), float2(1,0), float2(0,1), float2(1,0), float2(1,1), float2(0,1) };\n"
    "    float2 k = c[id];\n"
    "    float2 px = h.rect.xy + k * h.rect.zw;\n"
    "    float2 ndc = float2(px.x * h.inv_target.x * 2.0 - 1.0, 1.0 - px.y * h.inv_target.y * 2.0);\n"
    "    V o; o.position = float4(ndc, 0.0, 1.0); o.uv = k * h.rect.zw; return o;\n"
    "}\n"
    "fragment float4 fps_hud_fragment(V v [[stage_in]], constant FpsHud &h [[buffer(0)]]) {\n"
    "    float sc = h.inv_target.z;\n"
    "    bool pro = h.inv_target.w > 0.5;\n"
    "    if (!pro) {\n"
    "        float radius = 3.5 * sc;\n"
    "        float2 half_sz = h.rect.zw * 0.5;\n"
    "        float2 q = abs(v.uv - half_sz) - (half_sz - radius);\n"
    "        float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;\n"
    "        if (d > 0.5) discard_fragment();\n"
    "        float edge_a = clamp(0.5 - d, 0.0, 1.0);\n"
    "        float border = smoothstep(-1.5, -0.5, d);\n"
    "        float4 bg = mix(float4(0.05, 0.07, 0.10, 0.76), float4(1.0, 1.0, 1.0, 0.24), border);\n"
    "        bg.a *= edge_a;\n"
    "        int2 gp = int2(floor((v.uv - float2(5.0 * sc, 3.0 * sc)) / sc));\n"
    "        uint row = 0, ci = 0; int ry = 0; uchar raw = 0;\n"
    "        if (hud_cell(gp, h, row, ci, ry, raw)) {\n"
    "            if ((raw & 0x40u) != 0u && ry <= 7) {\n"
    "                return hud_lit(gp, ry, raw) ? float4(out_colour(float3(0.02, 0.05, 0.08)), edge_a)\n"
    "                                            : float4(out_colour(float3(0.25, 0.86, 1.00)), 0.97 * edge_a);\n"
    "            }\n"
    "            if (hud_lit(gp, ry, raw)) {\n"
    "                bool dim = (raw & 0x80u) != 0u;\n"
    "                float3 fg = (row == 0u && ci < h.fps_chars) ? h.color.rgb\n"
    "                          : (row >= 2u) ? float3(1.00, 0.80, 0.30) : float3(0.93, 0.95, 0.98);\n"
    "                if (dim) fg = (row >= 2u) ? float3(0.72, 0.62, 0.42) : float3(0.52, 0.57, 0.65);\n"
    "                return float4(out_colour(fg), 0.98 * edge_a);\n"
    "            }\n"
    "        }\n"
    "        if (h.bar_on != 0u && gp.y >= 39 && gp.y < 41 && gp.x >= 0 && float(gp.x) < h.bar_w) {\n"
    "            bool full = float(gp.x) < h.bar_w * h.bar_frac;\n"
    "            return full ? float4(out_colour(float3(1.00, 0.80, 0.30)), 0.95 * edge_a) : float4(out_colour(float3(1.0)), 0.14 * edge_a);\n"
    "        }\n"
    "        int2 sp = gp - int2(1, 1);\n"
    "        uint srow = 0, sci = 0; int sry = 0; uchar sraw = 0;\n"
    "        if (hud_cell(sp, h, srow, sci, sry, sraw) && (sraw & 0x40u) == 0u && hud_lit(sp, sry, sraw)) {\n"
    "            return float4(0.0, 0.0, 0.0, 0.85 * edge_a);\n"
    "        }\n"
    "        return float4(out_colour(bg.rgb), bg.a);\n"
    "    }\n"
    // ViceMac Hi-Fi Telemetry Pro card (style == 1): frosted indigo glass, Vice City gradient border,
    // left neon accent stripe, live 48-sample frame-time oscilloscope, and CPU / RAM / HEAT gauges.
    "    float radius = 4.5 * sc;\n"
    "    float2 half_sz = h.rect.zw * 0.5;\n"
    "    float2 q = abs(v.uv - half_sz) - (half_sz - radius);\n"
    "    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;\n"
    "    if (d > 0.5) discard_fragment();\n"
    "    float edge_a = clamp(0.5 - d, 0.0, 1.0);\n"
    "    float2 uvn = v.uv / max(h.rect.zw, float2(1.0));\n"
    "    float3 glass = mix(float3(0.04, 0.035, 0.105), float3(0.025, 0.032, 0.075), uvn.y);\n"
    "    float3 grad = vicemac_grad(uvn.x * 0.65 + uvn.y * 0.35);\n"
    "    float border = smoothstep(-1.35 * sc, -0.25 * sc, d);\n"
    "    float3 bg_rgb = mix(glass, grad, border * 0.72);\n"
    "    float bg_a = mix(0.84, 0.96, border) * edge_a;\n"
    "    // Glowing vertical Vice City accent bar on left edge\n"
    "    if (v.uv.x < 2.8 * sc) {\n"
    "        float3 bar_c = vicemac_grad(uvn.y);\n"
    "        float fade = smoothstep(2.8 * sc, 1.2 * sc, v.uv.x);\n"
    "        bg_rgb = mix(bg_rgb, bar_c, 0.92 * fade);\n"
    "        bg_a = max(bg_a, 0.96 * edge_a);\n"
    "    }\n"
    "    float2 gpf = (v.uv - float2(7.0 * sc, 5.0 * sc)) / sc;\n"
    "    int2 gp = int2(floor(gpf));\n"
    "    float inner_w = h.bar_w;\n"
    "    // Hairline divider between Row 0 header and Row 1 stats\n"
    "    if (gpf.y >= 8.2 && gpf.y < 9.0 && gpf.x >= 0.0 && gpf.x < inner_w) {\n"
    "        bg_rgb = mix(bg_rgb, vicemac_grad(gpf.x / max(inner_w, 1.0)), 0.32);\n"
    "    }\n"
    "    // Live 48-sample Frame-Time Oscilloscope Graph (gpf.y in [20.5, 45.5])\n"
    "    if (gpf.x >= 0.0 && gpf.x < inner_w && gpf.y >= 20.5 && gpf.y < 45.5) {\n"
    "        float gx0 = gpf.x, gx1 = inner_w;\n"
    "        float gy = (45.5 - gpf.y) / 25.0;\n" // 0=bottom (0 ms), 1=top (scale_max_ms)
    "        float scale_max = max(h.graph_stats.z, 40.0);\n"
    "        float3 panel = float3(0.015, 0.020, 0.052);\n"
    "        float p_a = 0.88 * edge_a;\n"
    "        // Recessed graph frame border\n"
    "        bool on_edge = gpf.x < 0.8 || gpf.x > gx1 - 0.8 || gpf.y < 21.2 || gpf.y > 44.8;\n"
    "        if (on_edge) return float4(out_colour(mix(panel, grad, 0.30)), 0.92 * edge_a);\n"
    "        // Vertical minor gridlines every 8 samples\n"
    "        float sf = (gx0 / gx1) * 48.0;\n"
    "        int sidx = clamp(int(floor(sf)), 0, 47);\n"
    "        float frac_s = fract(sf);\n"
    "        if ((sidx % 8) == 0 && frac_s < 0.22) panel += float3(0.04, 0.045, 0.08);\n"
    "        // Horizontal target reference lines: 16.7 ms (60 FPS) & 33.3 ms (30 FPS)\n"
    "        float y16 = 16.67 / scale_max;\n"
    "        float y33 = 33.33 / scale_max;\n"
    "        bool dash = (int(floor(gpf.x / 2.5)) & 1) == 0;\n"
    "        if (dash && abs(gy - y16) < 0.025) panel = mix(panel, float3(0.28, 0.86, 1.00), 0.38);\n"
    "        if (dash && abs(gy - y33) < 0.025) panel = mix(panel, float3(1.00, 0.82, 0.30), 0.42);\n"
    "        // Ring lookup: newest sample at right edge (sidx = 47)\n"
    "        int cnt = int(h.graph_stats.y);\n"
    "        int head = int(h.graph_stats.x);\n"
    "        int age = 47 - sidx;\n"
    "        if (age < cnt && frac_s < 0.78) {\n"
    "            int ring = (head - 1 - age + 96) % 48;\n"
    "            float ms = h.graph_ms[ring];\n"
    "            float bh = clamp(ms / scale_max, 0.02, 1.0);\n"
    "            // Tequila-style hitch tick marker along the top edge for frames > 50 ms.\n"
    "            if (ms > 50.0 && gy >= 0.90) return float4(out_colour(float3(1.00, 0.85, 0.95)), 0.98 * edge_a);\n"
    "            if (gy <= bh) {\n"
    "                float3 bc = frame_ms_color(ms);\n"
    "                float crest = smoothstep(bh - 0.11, bh - 0.02, gy);\n"
    "                float fill = mix(0.28, 0.72, gy / max(bh, 0.01));\n"
    "                panel = mix(panel, bc, max(fill, crest));\n"
    "                if (crest > 0.5) panel = mix(panel, float3(1.0), 0.25 * crest);\n"
    "            }\n"
    "        }\n"
    "        return float4(out_colour(panel), p_a);\n"
    "    }\n"
    "    // Text rows (Row 0: Brand + Chip + ms, Row 1: Raw / Lo / FG mode, Row 2: Avg/Lo/Hi or Pipelines, Row 3: CPU/RAM/HEAT)\n"
    "    uint row = 0, ci = 0; int ry = 0; uchar raw = 0;\n"
    "    if (hud_cell_pro(gp, h, row, ci, ry, raw)) {\n"
    "        bool is_brand = (raw & 0xC0u) == 0xC0u;\n"
    "        bool is_chip  = (raw & 0xC0u) == 0x40u;\n"
    "        bool is_dim   = (raw & 0xC0u) == 0x80u;\n"
    "        if (is_chip && ry <= 7) {\n"
    "            float3 chip_bg = h.graph_stats.w > 0.5 ? float3(0.25, 0.86, 1.00) : float3(0.24, 0.96, 0.58);\n"
    "            return hud_lit(gp, ry, raw) ? float4(out_colour(float3(0.02, 0.04, 0.08)), edge_a)\n"
    "                                        : float4(out_colour(chip_bg), 0.97 * edge_a);\n"
    "        }\n"
    "        if (hud_lit(gp, ry, raw)) {\n"
    "            if (is_brand) {\n"
    "                float3 bc = vicemac_grad(float(ci) / 6.0);\n"
    "                return float4(out_colour(bc), 1.0 * edge_a);\n"
    "            }\n"
    "            float3 fg = (h.bar_on != 0u && row >= 3u) ? float3(1.00, 0.80, 0.30)\n"
    "                      : (row == 2u) ? float3(0.72, 0.86, 1.00)\n"
    "                      : float3(0.94, 0.96, 0.99);\n"
    "            if (is_dim) fg = (h.bar_on != 0u && row >= 3u) ? float3(0.76, 0.64, 0.42) : float3(0.54, 0.60, 0.72);\n"
    "            return float4(out_colour(fg), 0.99 * edge_a);\n"
    "        }\n"
    "    }\n"
    "    // Bottom telemetry strip (gpf.y in [78.5, 81.5]): pipeline bar when compiling, else CPU / RAM / HEAT gauges\n"
    "    if (gpf.y >= 78.5 && gpf.y < 81.5 && gpf.x >= 0.0 && gpf.x < inner_w) {\n"
    "        if (h.bar_on != 0u) {\n"
    "            bool full = gpf.x < inner_w * h.bar_frac;\n"
    "            return full ? float4(out_colour(float3(1.00, 0.80, 0.30)), 0.96 * edge_a)\n"
    "                        : float4(out_colour(float3(1.0)), 0.14 * edge_a);\n"
    "        }\n"
    "    // Gauge 1: CPU (0..50 px, aligned under CPU pct)\n"
    "        if (gpf.x < 50.0) {\n"
    "            float f = gpf.x / 50.0;\n"
    "            float vcpu = clamp(h.meters.x, 0.0, 1.0);\n"
    "            return f <= vcpu ? float4(out_colour(vicemac_grad(1.0 - f * 0.8)), 0.95 * edge_a)\n"
    "                             : float4(out_colour(float3(1.0)), 0.11 * edge_a);\n"
    "        }\n"
    "        // Gauge 2: RAM / total (65..121 px, aligned under RAM value)\n"
    "        if (gpf.x >= 65.0 && gpf.x < 121.0) {\n"
    "            float f = (gpf.x - 65.0) / 56.0;\n"
    "            float vram = clamp(h.meters.y, 0.0, 1.0);\n"
    "            float3 rc = vram < 0.75 ? float3(0.26, 0.95, 0.62) : vram < 0.90 ? float3(1.00, 0.80, 0.25) : float3(1.00, 0.34, 0.56);\n"
    "            return f <= vram ? float4(out_colour(rc), 0.95 * edge_a)\n"
    "                             : float4(out_colour(float3(1.0)), 0.11 * edge_a);\n"
    "        }\n"
    "        // Gauge 3: Thermal LEDs 0..4 (136..inner_w px, aligned under HEAT)\n"
    "        if (gpf.x >= 136.0) {\n"
    "            float span = max(inner_w - 136.0, 1.0);\n"
    "            float sf = ((gpf.x - 136.0) / span) * 5.0;\n"
    "            int seg = int(floor(sf));\n"
    "            if (fract(sf) > 0.80) return float4(out_colour(bg_rgb), bg_a);\n"
    "            int th = int(round(h.meters.z * 4.0));\n"
    "            bool lit = seg <= th;\n"
    "            float3 tc = seg == 0 ? float3(0.24, 0.96, 0.58) : seg == 1 ? float3(1.00, 0.84, 0.24) : seg == 2 ? float3(1.00, 0.55, 0.18) : float3(1.00, 0.26, 0.38);\n"
    "            return lit ? float4(out_colour(tc), 0.96 * edge_a)\n"
    "                       : float4(out_colour(float3(1.0)), 0.11 * edge_a);\n"
    "        }\n"
    "    }\n"
    "    int2 sp = gp - int2(1, 1);\n"
    "    uint srow = 0, sci = 0; int sry = 0; uchar sraw = 0;\n"
    "    if (hud_cell_pro(sp, h, srow, sci, sry, sraw) && (sraw & 0xC0u) != 0x40u && hud_lit(sp, sry, sraw)) {\n"
    "        return float4(0.0, 0.0, 0.0, 0.72 * edge_a);\n"
    "    }\n"
    "    return float4(out_colour(bg_rgb), bg_a);\n"
    "}\n"
    // A panel of the layer's own (entry 18): its texels as they are, one to a pixel of the drawable.
    "fragment float4 panel_fragment(V v [[stage_in]], texture2d<float> plane [[texture(0)]]) {\n"
    "    uint2 size = uint2(plane.get_width(), plane.get_height());\n"
    "    uint2 at = min(uint2(v.uv), size - 1);\n"
    "    return float4(out_colour(plane.read(at).rgb), 1);\n"
    "}\n";

// What the environment asks for; the settings menu changes `fps_overlay_on` while the title runs (entry 18).
static int fps_overlay_env(void)
{
    const char *e = getenv("WINMAC_METAL_FPS_OVERLAY");
    return (!e || strcmp(e, "0") != 0) ? 1 : 0;
}
static int fps_overlay_on = -1;
static int fps_overlay_enabled(void)
{
    if (fps_overlay_on < 0) fps_overlay_on = fps_overlay_env();
    int live = atomic_load_explicit(&hud_style_live, memory_order_relaxed);
    if (live == 2) return 0;
    return fps_overlay_on || (live == 0 || live == 1);
}

static uint8_t hud_char_code(char ch)
{
    if (ch >= '0' && ch <= '9') return (uint8_t)(ch - '0');
    switch (ch) {
    case '.': return 10;
    case ' ': return 11;
    case 'F': return 12;
    case 'P': return 13;
    case 'S': return 14;
    case 'm': return 15;
    case 's': return 16;
    case '-': return 17;
    case '|': return 18;
    case 'C': return 19;
    case 'U': return 20;
    case '%': return 21;
    case 'R': return 22;
    case 'A': return 23;
    case 'M': return 24;
    case 'G': return 25;
    case 'o': return 26;
    case 'p': return 27;
    case 'i': return 28;
    case 'l': return 29;
    case 'n': return 30;
    case 'g': return 31;
    case 'T': return 32;
    case 'e': return 33;
    case 'x': return 34;
    case 't': return 35;
    case 'u': return 36;
    case 'r': return 37;
    case 'h': return 38;
    case 'a': return 39;
    case 'd': return 40;
    case 'f': return 41;
    case ':': return 42;
    case 'E': return 43;
    case 'H': return 44;
    case 'V': return 45;
    case 'I': return 46;
    case 'W': return 47;
    case 'L': return 48;
    case 'N': return 49;
    case 'O': return 50;
    case '/': return 51;
    case 'B': return 52;
    case 'K': return 53;
    case 'D': return 54;
    case '>': return 55;
    default:  return 11;
    }
}

// When frame generation presented each of its last made frames, for the counter (to show the rate frame generation
// presents at beside the title's). Written and read on the presenting thread.
static u64 fg_shown_ts[64];
static unsigned fg_shown_head;
static void fg_note_shown(void)
{
    fg_shown_ts[fg_shown_head++ & 63] = now_ns();
}

// The pipeline queue as the PE side last told it (each present): pipelines queued and not made yet, and made so far.
static _Atomic u64 hud_pipes_left, hud_pipes_done;

// HUD coordinates are half-points, matching the original 2x layout. Use the full drawable
// for pixel density and only the picture viewport for placement. Keep thin strokes at least one pixel.
static void fit_fps_hud(struct fps_hud_uniform *hud, float width, float height, float view_w, float view_h)
{
    float sx = hud_window_points.width > 0 ? width / hud_window_points.width : 1.0f;
    float sy = hud_window_points.height > 0 ? height / hud_window_points.height : 1.0f;
    float minimum = 1.0f / hud->inv_target[2];
    hud->inv_target[0] = fmaxf(minimum, 0.5f * sx) / view_w;
    hud->inv_target[1] = fmaxf(minimum, 0.5f * sy) / view_h;
}

// macOS thermal pressure level (0 nominal, 1 moderate, 2 heavy, 3 trapping, 4 sleeping;
// from heavy on macOS lowers GPU clocks). Adapted from earlier GPL-3.0-or-later projects (see NOTICE).
static const char *hud_thermal_name(int level)
{
    switch (level) {
    case 0: return "nominal";
    case 1: return "moderate";
    case 2: return "heavy";
    case 3: return "trapping";
    case 4: return "sleeping";
    default: return "unknown";
    }
}

static int hud_read_thermal_level(void)
{
    static int thermal_token = -1;
    if (thermal_token == -1) {
        if (notify_register_check("com.apple.system.thermalpressurelevel", &thermal_token) != NOTIFY_STATUS_OK)
            thermal_token = -2;
    }
    uint64_t level = 0;
    if (thermal_token >= 0 && notify_get_state(thermal_token, &level) == NOTIFY_STATUS_OK)
        return (int)level;
    return (int)[NSProcessInfo processInfo].thermalState;
}

// The counter of a real frame. `fg_armed`: frame generation is on and this Mac has it (whether or not it made frames).
static void fill_fps_hud(struct fps_hud_uniform *hud, int fg_armed)
{
    static u64 ts[64];
    static int head = 0, count = 0;
    static double disp_fps = -1.0, disp_ms = -1.0, disp_shown = -1.0;
    static u64 last_update = 0;
    static double disp_cpu = -1.0, disp_ram_gb = -1.0;
    static int disp_thermal = -1;
    static u64 last_sys_update = 0;
    static int have_cpu = 0;
    static u64 prev_active = 0, prev_total = 0;
    static u64 prev_frame_ns = 0;
    static float graph_ms[48];
    static int graph_head = 0, graph_cnt = 0;
    static double total_ram_gb = 0.0;
    int hud_mode = hud_mode_now();
    int hud_style = (hud_mode == 1) ? 0 : 1;
    if (total_ram_gb <= 0.0) {
        uint64_t mem = 0; size_t mlen = sizeof(mem);
        if (sysctlbyname("hw.memsize", &mem, &mlen, NULL, 0) == 0 && mem > 0)
            total_ram_gb = (double)mem / 1073741824.0;
        else
            total_ram_gb = 16.0;
    }

    u64 now = now_ns();
    if (prev_frame_ns != 0 && now > prev_frame_ns) {
        double fms = (double)(now - prev_frame_ns) * 1e-6;
        if (fms >= 1.0 && fms <= 250.0) {
            graph_ms[graph_head] = (float)fms;
            graph_head = (graph_head + 1) % 48;
            if (graph_cnt < 48) graph_cnt++;
        }
    }
    prev_frame_ns = now;
    ts[head] = now;
    head = (head + 1) & 63;
    if (count < 64) count++;

    if (count >= 2 && (last_update == 0 || now - last_update >= 200000000ull)) {
        // Walk back up to ~500 ms (at least 2 samples) for a smooth live reading.
        int n = 1;
        u64 oldest = now;
        for (int i = 1; i < count; i++) {
            u64 t = ts[(head - 1 - i) & 63];
            if (now - t > 500000000ull && n >= 2) break;
            oldest = t;
            n++;
        }
        if (n >= 2 && now > oldest) {
            double dt = (double)(now - oldest) * 1e-9;
            disp_fps = (double)(n - 1) / dt;
            disp_ms = (disp_fps > 0.01) ? (1000.0 / disp_fps) : 999.9;
            // The pictures shown in the same stretch: the title's and the ones frame generation made between them.
            int made = 0;
            for (int i = 0; i < 64; i++) if (fg_shown_ts[i] > oldest && fg_shown_ts[i] <= now) made++;
            disp_shown = made ? (double)(n - 1 + made) / dt : -1.0;
            last_update = now;
        }
    }

    // The Mac's CPU (all cores, from the host's tick counts) and the program's memory (its physical footprint, the
    // figure Activity Monitor shows, Metal's buffers and textures in it), twice a second: two kernel calls.
    if (last_sys_update == 0 || now - last_sys_update >= 500000000ull) {
        last_sys_update = now;
        host_cpu_load_info_data_t cpu;
        mach_msg_type_number_t ccnt = HOST_CPU_LOAD_INFO_COUNT;
        if (host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, (host_info_t)&cpu, &ccnt) == KERN_SUCCESS) {
            u64 active = (u64)cpu.cpu_ticks[CPU_STATE_USER]
                       + (u64)cpu.cpu_ticks[CPU_STATE_SYSTEM]
                       + (u64)cpu.cpu_ticks[CPU_STATE_NICE];
            u64 total = active + (u64)cpu.cpu_ticks[CPU_STATE_IDLE];
            if (have_cpu && total > prev_total) {
                double pct = 100.0 * (double)(active - prev_active) / (double)(total - prev_total);
                if (pct < 0.0) pct = 0.0;
                if (pct > 100.0) pct = 100.0;
                disp_cpu = pct;
            }
            prev_active = active;
            prev_total = total;
            have_cpu = 1;
        }
        task_vm_info_data_t vm;
        mach_msg_type_number_t vcnt = TASK_VM_INFO_COUNT;
        if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &vcnt) == KERN_SUCCESS) {
            u64 bytes = vm.phys_footprint ? (u64)vm.phys_footprint : (u64)vm.resident_size;
            disp_ram_gb = (double)bytes / 1073741824.0;
        }
        int thermal = hud_read_thermal_level();
        if (thermal >= 0 && thermal != disp_thermal) {
            fprintf(stderr, "winmac_metal: thermal pressure level %d (%s)\n", thermal, hud_thermal_name(thermal));
        }
        disp_thermal = thermal;
    }

    // Rolling min/avg/max + true 1% low (2nd worst frame when >= 16 samples, else worst) from the 48-frame ring.
    float g_min = 999.9f, g_max = 0.0f, g_sum = 0.0f, g_p99 = 0.0f;
    float sorted[48];
    for (int i = 0; i < graph_cnt; i++) {
        float v = graph_ms[i];
        sorted[i] = v;
        if (v < g_min) g_min = v;
        if (v > g_max) g_max = v;
        g_sum += v;
    }
    for (int i = 1; i < graph_cnt; i++) {
        float key = sorted[i];
        int j = i - 1;
        while (j >= 0 && sorted[j] > key) { sorted[j + 1] = sorted[j]; j--; }
        sorted[j + 1] = key;
    }
    if (graph_cnt > 0) g_p99 = sorted[graph_cnt >= 16 ? graph_cnt - 2 : graph_cnt - 1];
    float g_avg = graph_cnt > 0 ? g_sum / (float)graph_cnt : (disp_ms >= 0.0 ? (float)disp_ms : 0.0f);
    if (graph_cnt == 0) g_min = g_max = g_p99 = 0.0f;
    float scale_max = g_max > 55.0f ? (g_max > 90.0f ? 100.0f : ceilf(g_max / 10.0f) * 10.0f) : 55.0f;
    float low_fps = g_p99 > 0.1f ? (1000.0f / g_p99) : 0.0f;
    int fg_fac = fg_armed ? fg_factor_now() : 0;

    // Rows are text with '\x01' dim, '\x02' status chip, and '\x03' ViceMac neon gradient.
    char row0[64], row1[48], row2[48], row3[48];
    int fps_len = 4;
    if (hud_style == 0) {
        if (disp_fps >= 0.0) {
            double f = disp_fps > 999.9 ? 999.9 : disp_fps;
            double m = disp_ms > 999.9 ? 999.9 : disp_ms;
            fps_len = snprintf(row0, sizeof(row0), "%4.1f", f);
            if (fps_len < 0 || fps_len > 8) fps_len = 5;
            if (disp_shown >= 0.0) {
                double g = disp_shown > 999.9 ? 999.9 : disp_shown;
                fps_len = 0;
                snprintf(row0, sizeof(row0), "\x02 %4.1f FG \x02\x01 | \x01%4.1f\x01 ms", g, m);
            } else if (fg_armed) {
                snprintf(row0 + fps_len, sizeof(row0) - (size_t)fps_len, "\x01 FPS | \x01%4.1f\x01 ms | FG idle", m);
            } else {
                snprintf(row0 + fps_len, sizeof(row0) - (size_t)fps_len, "\x01 FPS | \x01%4.1f\x01 ms", m);
            }
        } else {
            snprintf(row0, sizeof(row0), "--.-\x01 FPS | \x01--.-\x01 ms");
        }
    } else {
        fps_len = 0;
        if (disp_fps >= 0.0) {
            double f = disp_fps > 999.9 ? 999.9 : disp_fps;
            double m = disp_ms > 999.9 ? 999.9 : disp_ms;
            if (disp_shown >= 0.0) {
                double g = disp_shown > 999.9 ? 999.9 : disp_shown;
                snprintf(row0, sizeof(row0), "\x03VICEMAC\x03 \x02 %5.1f FG \x02 %4.1f\x01ms\x01", g, m);
            } else {
                snprintf(row0, sizeof(row0), "\x03VICEMAC\x03 \x02 %4.1f FPS \x02 %4.1f\x01ms\x01", f, m);
            }
        } else {
            snprintf(row0, sizeof(row0), "\x03VICEMAC\x03 \x02 --.- FPS \x02 --.-\x01ms\x01");
        }
    }
    char cpu[8], ram[8];
    if (disp_cpu >= 0.0) snprintf(cpu, sizeof(cpu), "%3.0f%%", disp_cpu); else snprintf(cpu, sizeof(cpu), " --%%");
    if (disp_ram_gb >= 0.0) snprintf(ram, sizeof(ram), "%4.1fG", disp_ram_gb > 99.9 ? 99.9 : disp_ram_gb);
    else snprintf(ram, sizeof(ram), "--.-G");
    if (disp_thermal >= 0) {
        int t = disp_thermal > 9 ? 9 : disp_thermal;
        snprintf(row1, sizeof(row1), "\x01" "CPU\x01 %s\x01 | RAM\x01 %s\x01 | HEAT\x01 %d", cpu, ram, t);
    } else {
        snprintf(row1, sizeof(row1), "\x01" "CPU\x01 %s\x01 | RAM\x01 %s", cpu, ram);
    }

    // The pipeline queue: a session runs from the first queued pipeline until the queue has been empty for 3 s. Its rows
    // are shown while pipelines are queued and 0.75 s after (so a queue emptied and filled again does not blink). ETA
    // from the last 20 s of progress.
    static u64 sess_start = 0, sess_done0 = 0, empty_since = 0, last_busy = 0;
    static u64 rate_t[48], rate_d[48];
    static int rate_head = 0, rate_n = 0;
    static u64 rate_last = 0;
    u64 pipes_left = atomic_load_explicit(&hud_pipes_left, memory_order_relaxed);
    u64 pipes_done = atomic_load_explicit(&hud_pipes_done, memory_order_relaxed);
    if (pipes_left > 0) last_busy = now;
    int compiling = pipes_left > 0 || (last_busy > 0 && now - last_busy < 750000000ull);
    if (compiling) {
        empty_since = 0;
        if (sess_start == 0) { sess_start = now; sess_done0 = pipes_done; rate_n = 0; }
    } else if (sess_start != 0) {
        if (empty_since == 0) empty_since = now;
        else if (now - empty_since > 3000000000ull) sess_start = 0;
    }
    if (sess_start != 0 && (rate_last == 0 || now - rate_last >= 500000000ull)) {
        rate_last = now;
        rate_t[rate_head] = now; rate_d[rate_head] = pipes_done;
        rate_head = (rate_head + 1) % 48;
        if (rate_n < 48) rate_n++;
    }
    row2[0] = row3[0] = 0;
    float bar_frac = 0.0f;
    if (compiling && sess_start != 0) {
        u64 done_s = pipes_done > sess_done0 ? pipes_done - sess_done0 : 0;
        snprintf(row2, sizeof(row2), "Pipelines %llu\x01 left | \x01%llu\x01 done",
                 (unsigned long long)pipes_left, (unsigned long long)done_s);
        u64 spent = (now - sess_start) / 1000000000ull;
        double rate = 0.0;
        if (rate_n >= 4) {
            int newest = (rate_head + 47) % 48, oldest = (rate_head + 48 - rate_n) % 48;
            double dt = (double)(rate_t[newest] - rate_t[oldest]) * 1e-9;
            if (dt > 0.5 && rate_d[newest] >= rate_d[oldest]) rate = (double)(rate_d[newest] - rate_d[oldest]) / dt;
        }
        char eta[16];
        if (pipes_left == 0) snprintf(eta, sizeof(eta), "0:00");
        else if (rate > 0.01) {
            u64 s = (u64)((double)pipes_left / rate);
            if (s >= 6000) snprintf(eta, sizeof(eta), "%llu:%02llu:%02llu", s / 3600, s / 60 % 60, s % 60);
            else snprintf(eta, sizeof(eta), "%llu:%02llu", s / 60, s % 60);
        } else snprintf(eta, sizeof(eta), "--:--");
        snprintf(row3, sizeof(row3), "\x01" "spent\x01 %llu:%02llu\x01 | ETA\x01 %s",
                 (unsigned long long)(spent / 60), (unsigned long long)(spent % 60), eta);
        u64 all = done_s + pipes_left;
        bar_frac = all ? (float)((double)done_s / (double)all) : 1.0f;
    }

    memset(hud, 0, sizeof(*hud));
    const char *rows[5];
    char pro_r1[48], pro_r2[48], pro_r3[48];
    if (hud_style == 0) {
        rows[0] = row0; rows[1] = row1; rows[2] = row2; rows[3] = row3; rows[4] = "";
    } else {
        double rf = disp_fps >= 0.0 ? (disp_fps > 999.9 ? 999.9 : disp_fps) : 0.0;
        if (disp_shown >= 0.0)
            snprintf(pro_r1, sizeof(pro_r1), "\x01RAW\x01 %4.1f\x01 | 1%%L\x01 %4.1f | %dx FG", rf, low_fps, fg_fac >= 2 ? fg_fac : 2);
        else if (fg_armed)
            snprintf(pro_r1, sizeof(pro_r1), "\x01RAW\x01 %4.1f\x01 | 1%%L\x01 %4.1f | IDLE", rf, low_fps);
        else
            snprintf(pro_r1, sizeof(pro_r1), "\x01NATIVE | 1%%L\x01 %4.1f | FG OFF", low_fps);
        // VODKA-style live resolution + GPU VRAM line from real Metal APIs.
        u64 pic = atomic_load_explicit(&picture_size, memory_order_relaxed);
        unsigned pw = (unsigned)(pic >> 32), ph = (unsigned)(pic & 0xFFFFFFFFu);
        double vram_gb = device ? (double)device.currentAllocatedSize / 1073741824.0 : 0.0;
        double ws_gb = device ? (double)device.recommendedMaxWorkingSetSize / 1073741824.0 : 0.0;
        const char *um = getenv("WINMAC_UPSCALER_MODE");
        if (um && um[0] && pw > 0 && ph > 0)
            snprintf(pro_r2, sizeof(pro_r2), "%s>%up\x01 | V\x01 %3.1f/%3.1fG", um, ph, vram_gb, ws_gb);
        else if (pw > 0 && ph > 0)
            snprintf(pro_r2, sizeof(pro_r2), "%ux%u\x01 | V\x01 %3.1f/%3.1fG", pw, ph, vram_gb, ws_gb);
        else
            snprintf(pro_r2, sizeof(pro_r2), "VRAM\x01 %4.1f / %4.1fG", vram_gb, ws_gb);
        rows[0] = row0;
        rows[1] = pro_r1;
        rows[2] = pro_r2;
        if (compiling && sess_start != 0) {
            rows[3] = row2;
            rows[4] = row3;
        } else {
            snprintf(pro_r3, sizeof(pro_r3), "\x01" "AVG\x01 %4.1f\x01 | LO\x01 %4.1f\x01 | HI\x01 %4.1f", g_avg, g_min, g_max);
            rows[3] = pro_r3;
            rows[4] = row1;
        }
    }
    uint32_t lens[5] = { 0, 0, 0, 0, 0 };
    for (int r = 0; r < 5; r++) {
        int dim = 0, chip = 0, brand = 0;
        for (const char *c = rows[r]; *c && lens[r] < 32; c++) {
            if (*c == '\x01') { dim = !dim; continue; }
            if (*c == '\x02') { chip = !chip; continue; }
            if (*c == '\x03') { brand = !brand; continue; }
            uint8_t g = hud_char_code(*c);
            if (brand) g |= 0xC0;
            else if (chip) g |= 0x40;
            else if (dim || *c == '|') g |= 0x80;
            hud->chars[32u * (uint32_t)r + lens[r]++] = g;
        }
    }
    hud->count0 = lens[0];
    hud->fps_chars = (uint32_t)fps_len;
    hud->count1 = lens[1];
    hud->count2 = lens[2];
    hud->count3 = lens[3];
    hud->count4 = lens[4];

    uint32_t max_len = hud_style == 0 ? 1u : 30u;
    for (int r = 0; r < 5; r++) if (lens[r] > max_len) max_len = lens[r];
    // WINMAC_METAL_HUD_SCALE=1 to 6 in half-points per glyph pixel (or live fn+F10 override).
    static float sc_env = -1.0f;
    if (sc_env < 0.0f) {
        const char *e = getenv("WINMAC_METAL_HUD_SCALE");
        int v = e ? atoi(e) : 0;
        sc_env = (v >= 1 && v <= 6) ? (float)v : 0.0f;
    }
    int sc_live = atomic_load_explicit(&hud_scale_live, memory_order_relaxed);
    float sc = (sc_live >= 1 && sc_live <= 6) ? (float)sc_live : (sc_env > 0.0f ? sc_env : 2.0f);
    float text_w = (float)(max_len * 6u - 1u);
    hud->bar_on = (compiling && sess_start != 0) ? 1u : 0u;
    hud->bar_frac = bar_frac;
    hud->bar_w = text_w;
    hud->meters[0] = disp_cpu >= 0.0 ? (float)(disp_cpu / 100.0) : 0.0f;
    hud->meters[1] = disp_ram_gb >= 0.0 ? (float)(disp_ram_gb / total_ram_gb) : 0.0f;
    hud->meters[2] = disp_thermal >= 0 ? (float)(disp_thermal > 4 ? 4 : disp_thermal) / 4.0f : 0.0f;
    hud->meters[3] = (float)fg_fac;
    hud->graph_stats[0] = (float)graph_head;
    hud->graph_stats[1] = (float)graph_cnt;
    hud->graph_stats[2] = scale_max;
    hud->graph_stats[3] = disp_shown >= 0.0 ? 1.0f : 0.0f;
    memcpy(hud->graph_ms, graph_ms, sizeof(graph_ms));
    float box_w, box_h;
    if (hud_style == 0) {
        box_w = (text_w + 10.0f) * sc;
        box_h = ((lens[2] > 0 ? 41.0f : 17.0f) + 6.0f) * sc;
    } else {
        // Padding 7 left + 7 right, 5 top + 5 bottom; graph 20.5..45.5; row 4 ends 76; gauges 78.5..81.5.
        box_w = (text_w + 14.0f) * sc;
        box_h = (81.5f + 10.0f) * sc;
    }
    float margin = 6.0f * sc;
    hud->rect[0] = margin;
    hud->rect[1] = margin;
    hud->rect[2] = box_w;
    hud->rect[3] = box_h;
    hud->inv_target[2] = sc;
    hud->inv_target[3] = (float)hud_style;

    if (disp_fps < 0.0 || disp_fps >= 28.0) {
        hud->color[0] = 0.35f; hud->color[1] = 0.96f; hud->color[2] = 0.55f; hud->color[3] = 1.0f;
    } else if (disp_fps >= 20.0) {
        hud->color[0] = 1.00f; hud->color[1] = 0.82f; hud->color[2] = 0.25f; hud->color[3] = 1.0f;
    } else {
        hud->color[0] = 1.00f; hud->color[1] = 0.38f; hud->color[2] = 0.35f; hud->color[3] = 1.0f;
    }
}

// `WINMAC_HDR` (hdr.h): with HDR10 output the present pipelines are BGR10A2, and present_fragment and
// present_linear_fragment come twice: converting an SDR picture to PQ, or showing the title's HDR10 plane as it is.
// hdr_pick_present puts the pair for this present's picture in present_pipeline and present_linear_pipeline.
static id<MTLRenderPipelineState> hdr_present_sdr[2], hdr_present_pq[2];
static id<MTLRenderPipelineState> hdr_pick_present(int pq)
{
    if (hdr_present_pq[0]) {
        present_pipeline = pq ? hdr_present_pq[0] : hdr_present_sdr[0];
        present_linear_pipeline = pq ? hdr_present_pq[1] : hdr_present_sdr[1];
    }
    return present_pipeline;
}

// `pq`: the picture is the title's HDR10 plane (present_args.pq); nothing changes for SDR output.
static id<MTLRenderPipelineState> make_present_pipeline(int pq)
{
    if (present_pipeline) return hdr_pick_present(pq);
    NSError *e = nil;
    int hdr = hdr_on();
    id<MTLLibrary> library = hdr ? hdr_library(PRESENT_SOURCE, 1, &e)
                                 : [device newLibraryWithSource:PRESENT_SOURCE options:nil error:&e];
    if (!library) {
        fprintf(stderr, "winmac_metal: present shader failed: %s\n", e.localizedDescription.UTF8String ?: "?");
        return nil;
    }
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [library newFunctionWithName:@"present_vertex"];
    d.fragmentFunction = [library newFunctionWithName:@"present_fragment"];
    d.colorAttachments[0].pixelFormat = hdr_present_format();
    present_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    d.fragmentFunction = [library newFunctionWithName:@"present_linear_fragment"];
    present_linear_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    if (hdr) {
        // The same two compiled without the conversion, for the HDR10 plane; the vertex program is the same.
        hdr_present_sdr[0] = present_pipeline;
        hdr_present_sdr[1] = present_linear_pipeline;
        id<MTLLibrary> as_is = hdr_library(PRESENT_SOURCE, 0, &e);
        d.fragmentFunction = [as_is newFunctionWithName:@"present_fragment"];
        hdr_present_pq[0] = d.fragmentFunction ? [device newRenderPipelineStateWithDescriptor:d error:&e] : nil;
        d.fragmentFunction = [as_is newFunctionWithName:@"present_linear_fragment"];
        hdr_present_pq[1] = d.fragmentFunction ? [device newRenderPipelineStateWithDescriptor:d error:&e] : nil;
        if (!present_pipeline || !present_linear_pipeline || !hdr_present_pq[0] || !hdr_present_pq[1]) {
            fprintf(stderr, "winmac_metal: WINMAC_HDR: HDR10 present pipelines failed: %s\n", e.localizedDescription.UTF8String ?: "?");
            hdr_present_pq[0] = nil;
        }
    }
    // Reject inconsistent intermediate colors in the existing presentation
    // pass, before drawing the HUD. Only the guard reads both rendered frames.
    const char *guard = getenv("WINMAC_METALFX_FG_GUARD");
    // Their thresholds are for SDR colours; frames made by interpolation are shown unguarded with HDR10 output.
    BOOL old_guard = guard && !strcmp(guard, "old"); // the guard before 22 Dec 2026: by luma, whatever moved
    if (guard && (!strcmp(guard, "1") || old_guard) && hdr)
        fprintf(stderr, "winmac_metal: WINMAC_HDR: FG colour and motion edge guards are off with HDR10 output\n");
    else if (guard && (!strcmp(guard, "1") || old_guard)) {
        d.fragmentFunction = [library newFunctionWithName:@"fg_guard_fragment"];
        fg_guard_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
        d.fragmentFunction = [library newFunctionWithName:@"fg_guard_split_fragment"];
        fg_guard_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
        const char *edge = getenv("WINMAC_METALFX_FG_EDGE");
        if (edge && !strcmp(edge, "1")) {
            d.fragmentFunction = [library newFunctionWithName:@"fg_edge_fragment"];
            fg_edge_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            d.fragmentFunction = [library newFunctionWithName:@"fg_edge_split_fragment"];
            fg_edge_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            fprintf(stderr, "winmac_metal: FG motion edge guard %s\n",
                    fg_edge_pipeline ? "enabled" : (e.localizedDescription.UTF8String ?: "unavailable"));
        }
        if (!old_guard) {
            d.fragmentFunction = [library newFunctionWithName:@"fg_moved_fragment"];
            fg_moved_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            d.fragmentFunction = [library newFunctionWithName:@"fg_moved_split_fragment"];
            fg_moved_split_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
            if (!fg_moved_pipeline || !fg_moved_split_pipeline) fprintf(stderr, "winmac_metal: FG motion-aware guard: %s\n", e.localizedDescription.UTF8String ?: "unavailable");
        }
        fprintf(stderr, "winmac_metal: FG color guard %s\n",
                fg_guard_pipeline ? "enabled" : (e.localizedDescription.UTF8String ?: "unavailable"));
    }
    // The overlay plane over it: lerp by the overlay's alpha (composite.rs).
    d.fragmentFunction = [library newFunctionWithName:@"overlay_fragment"];
    d.colorAttachments[0].blendingEnabled = YES;
    d.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
    d.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    d.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorZero;
    d.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOne;
    overlay_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    // Live FPS HUD overlay (drawn on top of game & UI overlay).
    d.vertexFunction = [library newFunctionWithName:@"fps_hud_vertex"];
    d.fragmentFunction = [library newFunctionWithName:@"fps_hud_fragment"];
    fps_hud_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    // The layer's own panels (entry 18): the counter's rectangle, a texture's texels in it.
    d.fragmentFunction = [library newFunctionWithName:@"panel_fragment"];
    d.colorAttachments[0].blendingEnabled = NO;
    panel_pipeline = [device newRenderPipelineStateWithDescriptor:d error:&e];
    return hdr_pick_present(pq);
}

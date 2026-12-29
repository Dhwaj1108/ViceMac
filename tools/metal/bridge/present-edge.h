// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from zidhuship/silvex (engine branch, tools/metal/bridge/present-edge.h).
// WINMAC_METAL_PRESENT_FILTER=edge: scales the finished output plane to the drawable using one
// 12-tap edge-directed fragment pass instead of Apple's MTLFXSpatialScaler (and skips the pre-copy).
// Flat areas (< 3/255 spread across the 12 taps) take a single bilinear tap.
// Silvex measured 0.2-0.7 ms vs 0.97 ms for MetalFX Spatial (29.66 vs 29.43 dB sharpness).
#pragma once

static NSString *const EDGE_COLOUR = @
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "constexpr sampler edge_sampler(filter::linear, address::clamp_to_edge);\n"
    "inline void look(thread half2 &dir, thread half &len, half w, half u, half l, half m, half r, half d) {\n"
    "    half mx = max(abs(r - m), abs(m - l)), dx = r - l;\n"
    "    half my = max(abs(d - m), abs(m - u)), dy = d - u;\n"
    "    dir += half2(dx, dy) * w;\n"
    "    half sx = saturate(abs(dx) / max(mx, 1e-3h)), sy = saturate(abs(dy) / max(my, 1e-3h));\n"
    "    len += (sx * sx + sy * sy) * w;\n"
    "}\n"
    "inline void tap(thread half3 &sum, thread half &all, half2 at, half2 dir, half2 stretch, half lobe, half clip, half3 c) {\n"
    "    half2 v = half2(dot(at, dir), dot(at, half2(-dir.y, dir.x))) * stretch;\n"
    "    half q = min(dot(v, v), clip), b = 0.4h * q - 1.0h, a = lobe * q - 1.0h;\n"
    "    half w = (1.5625h * b * b - 0.5625h) * a * a;\n"
    "    sum += c * w; all += w;\n"
    "}\n"
    "template <typename T> inline half3 edge_colour(texture2d<T> plane, float2 uv) {\n"
    "    float2 size = float2(plane.get_width(), plane.get_height()), texel = 1.0f / size;\n"
    "    float2 p = uv * size - 0.5f, base = floor(p);\n"
    "    half2 f = half2(p - base);\n"
    "    float2 at0 = (base + float2(1, -1)) * texel, at1 = (base + float2(0, 1)) * texel;\n"
    "    float2 at2 = (base + float2(2, 1)) * texel, at3 = (base + float2(1, 3)) * texel;\n"
    "    half4 g0 = half4(plane.gather(edge_sampler, at0, int2(0), component::y)), g1 = half4(plane.gather(edge_sampler, at1, int2(0), component::y));\n"
    "    half4 g2 = half4(plane.gather(edge_sampler, at2, int2(0), component::y)), g3 = half4(plane.gather(edge_sampler, at3, int2(0), component::y));\n"
    "    half4 low = min(min(half4(g0.xy, g3.zw), g1), g2), high = max(max(half4(g0.xy, g3.zw), g1), g2);\n"
    "    half2 low2 = min(low.xy, low.zw), high2 = max(high.xy, high.zw);\n"
    "    if (max(high2.x, high2.y) - min(low2.x, low2.y) < 3.0h / 255.0h)\n"
    "        return half3(plane.sample(edge_sampler, uv).rgb);\n"
    "    half4 r0 = half4(plane.gather(edge_sampler, at0, int2(0), component::x)), b0 = half4(plane.gather(edge_sampler, at0, int2(0), component::z));\n"
    "    half4 r1 = half4(plane.gather(edge_sampler, at1, int2(0), component::x)), b1 = half4(plane.gather(edge_sampler, at1, int2(0), component::z));\n"
    "    half4 r2 = half4(plane.gather(edge_sampler, at2, int2(0), component::x)), b2 = half4(plane.gather(edge_sampler, at2, int2(0), component::z));\n"
    "    half4 r3 = half4(plane.gather(edge_sampler, at3, int2(0), component::x)), b3 = half4(plane.gather(edge_sampler, at3, int2(0), component::z));\n"
    "    half2 dir = 0; half len = 0;\n"
    "    look(dir, len, (1 - f.x) * (1 - f.y), g0.x, g1.w, g1.z, g2.w, g1.y);\n"
    "    look(dir, len, f.x * (1 - f.y), g0.y, g1.z, g2.w, g2.z, g2.x);\n"
    "    look(dir, len, (1 - f.x) * f.y, g1.z, g1.x, g1.y, g2.x, g3.w);\n"
    "    look(dir, len, f.x * f.y, g2.w, g1.y, g2.x, g2.y, g3.z);\n"
    "    half r = dot(dir, dir);\n"
    "    dir = r < 1.0h / 32768.0h ? half2(1, 0) : dir * rsqrt(r);\n"
    "    len *= 0.5h; len *= len;\n"
    "    half2 stretch = half2(1 + (1 / max(abs(dir.x), abs(dir.y)) - 1) * len, 1 - 0.5h * len);\n"
    "    half lobe = 0.5h - 0.29h * len, clip = 1 / lobe;\n"
    "    half3 cb = half3(r0.x, g0.x, b0.x), cc = half3(r0.y, g0.y, b0.y), ci = half3(r1.x, g1.x, b1.x);\n"
    "    half3 cj = half3(r1.y, g1.y, b1.y), cf = half3(r1.z, g1.z, b1.z), ce = half3(r1.w, g1.w, b1.w);\n"
    "    half3 ck = half3(r2.x, g2.x, b2.x), cl = half3(r2.y, g2.y, b2.y), ch = half3(r2.z, g2.z, b2.z);\n"
    "    half3 cg = half3(r2.w, g2.w, b2.w), co = half3(r3.z, g3.z, b3.z), cn = half3(r3.w, g3.w, b3.w);\n"
    "    half3 c = 0; half all = 0;\n"
    "    tap(c, all, half2(0, -1) - f, dir, stretch, lobe, clip, cb); tap(c, all, half2(1, -1) - f, dir, stretch, lobe, clip, cc);\n"
    "    tap(c, all, half2(-1, 1) - f, dir, stretch, lobe, clip, ci); tap(c, all, half2(0, 1) - f, dir, stretch, lobe, clip, cj);\n"
    "    tap(c, all, half2(0, 0) - f, dir, stretch, lobe, clip, cf); tap(c, all, half2(-1, 0) - f, dir, stretch, lobe, clip, ce);\n"
    "    tap(c, all, half2(1, 1) - f, dir, stretch, lobe, clip, ck); tap(c, all, half2(2, 1) - f, dir, stretch, lobe, clip, cl);\n"
    "    tap(c, all, half2(2, 0) - f, dir, stretch, lobe, clip, ch); tap(c, all, half2(1, 0) - f, dir, stretch, lobe, clip, cg);\n"
    "    tap(c, all, half2(1, 2) - f, dir, stretch, lobe, clip, co); tap(c, all, half2(0, 2) - f, dir, stretch, lobe, clip, cn);\n"
    "    c /= all;\n"
    "    half3 mean = (cb + cc + ci + cj + cf + ce + ck + cl + ch + cg + co + cn) * half(1.0f / 12.0f);\n"
    "    half3 least = min(min(cf, cg), min(cj, ck)), most = max(max(cf, cg), max(cj, ck)), room = (most - least) * 0.15h;\n"
    "    return clamp(c + (c - mean) * 0.3h, least - room, most + room);\n"
    "}\n";

static NSString *const EDGE_SOURCE = @
    "struct V { float4 position [[position]]; float2 uv; };\n"
    "vertex V edge_vertex(uint id [[vertex_id]]) {\n"
    "    float2 uv = float2((id << 1) & 2, id & 2);\n"
    "    V v; v.position = float4(uv * float2(2, -2) + float2(-1, 1), 0, 1); v.uv = uv; return v;\n"
    "}\n"
    "fragment half4 edge_fragment(V v [[stage_in]], texture2d<half> plane [[texture(0)]]) {\n"
    "    return half4(edge_colour(plane, v.uv), 1);\n"
    "}\n";

static id<MTLRenderPipelineState> edge_pipeline;
static MTLPixelFormat edge_format;

static id<MTLRenderPipelineState> edge_present_pipeline(MTLPixelFormat format)
{
    static int failed;
    if (failed) return nil;
    if (edge_pipeline && edge_format == format) return edge_pipeline;
    NSError *e = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:[EDGE_COLOUR stringByAppendingString:EDGE_SOURCE] options:nil error:&e];
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [library newFunctionWithName:@"edge_vertex"];
    d.fragmentFunction = [library newFunctionWithName:@"edge_fragment"];
    d.colorAttachments[0].pixelFormat = format;
    edge_pipeline = library ? [device newRenderPipelineStateWithDescriptor:d error:&e] : nil;
    edge_format = format;
    failed = !edge_pipeline;
    fprintf(stderr, "winmac_metal: present filter edge %s\n",
            failed ? (e.localizedDescription.UTF8String ?: "unavailable") : "ready");
    return edge_pipeline;
}

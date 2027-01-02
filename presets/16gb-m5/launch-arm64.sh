#!/bin/bash
# ViceMac — Native ARM64 Launcher (16 GB Apple Silicon / M5)
# Copy to ~/Games/launch_gtavi_arm64.sh or run directly from the repo checkout.
# Keeps Rosetta fallback launcher (presets/16gb-m5/launch-16gb.sh) intact.

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
if [ -n "${WINMAC_REPO:-}" ]; then
  REPO="$WINMAC_REPO"
elif [ -f "$SCRIPT_DIR/../../Cargo.toml" ]; then
  REPO="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
elif [ -d "$HOME/Dev/ViceMac" ]; then
  REPO="$HOME/Dev/ViceMac"
else
  REPO="$HOME/Dev/WinMac"
fi
GAME_DIR="${WINMAC_GAME_DIR:-$HOME/Games/GTAVI}"
GAME_EXE="${WINMAC_GAME_EXE:-$GAME_DIR/game_scarlett_master.exe}"
WINE_DIR="${WINMAC_WINE_ARM64_DIR:-$HOME/Library/Caches/winmac-macos-arm64/target/wine-arm64}"
WINEPREFIX_DIR="${WINEPREFIX:-$REPO/target/wineprefix-arm64-play-crossarch}"
WINESERVER_BIN="$WINE_DIR/bin/wineserver"
BENCH_DIR="$REPO/bench-logs"
SETTINGS_INI="$HOME/Library/Application Support/WinMac/Saves/7952987A/settings.ini"

MODS_DIR="${WINMAC_MODS_DIR:-$HOME/Games/GTAVI_Mods}"
MOD_BIN_LINK="$REPO/target/arm64ec-pc-windows-msvc/release/xinput1_4.dll"
MOD_PLUGINS_LINK="$REPO/target/arm64ec-pc-windows-msvc/mods"

WINMAC_MODS="${WINMAC_MODS:-0}"
VICEMAC_FORCE_FG="${VICEMAC_FORCE_FG:-}"
export WINMAC_METALFX_FG_FACTOR="${WINMAC_METALFX_FG_FACTOR:-2}"
TEST_SECONDS=0
SKIP_QUIT_APPS=0
PREWARM_MODE="${WINMAC_PREWARM:-auto}"

while [ $# -gt 0 ]; do
  case "$1" in
    --mods) WINMAC_MODS=1; shift ;;
    --no-mods) WINMAC_MODS=0; shift ;;
    --test-seconds) TEST_SECONDS="${2:?--test-seconds requires integer seconds}"; shift 2 ;;
    --no-quit-apps) SKIP_QUIT_APPS=1; shift ;;
    --prewarm-recent) PREWARM_MODE="recent"; shift ;;
    --prewarm-only) PREWARM_MODE="only"; shift ;;
    --prewarm-pipelines) PREWARM_MODE="pipelines"; shift ;;
    --prewarm-full) PREWARM_MODE="full"; shift ;;
    --window) export WINMAC_APP=0; shift ;;
    --fullscreen) export WINMAC_APP=1; shift ;;
    --skip-intro) export WINMAC_SKIP_INTRO=1; shift ;;
    --uncap) export WINMAC_FRAME_RATE=120; shift ;;
    --30fps) export WINMAC_FRAME_RATE=30; shift ;;
    --40fps) export WINMAC_FRAME_RATE=40; shift ;;
    --54pct) export WINMAC_UPSCALER_MODE="54%"; shift ;;
    --58pct) export WINMAC_UPSCALER_MODE="58%"; shift ;;
    --fg4) export WINMAC_METALFX_FG_FACTOR=4; VICEMAC_FORCE_FG=4x; shift ;;
    --fg3) export WINMAC_METALFX_FG_FACTOR=3; VICEMAC_FORCE_FG=3x; shift ;;
    --fg2) export WINMAC_METALFX_FG_FACTOR=2; VICEMAC_FORCE_FG=2x; shift ;;
    --no-fg) VICEMAC_FORCE_FG=off; shift ;;
    --series-x-1080p)
      export WINMAC_CONSOLE=series-x
      export WINMAC_OUTPUT=1920x1080
      export WINMAC_UPSCALER=metalfx
      shift
      ;;
    --drops) export WINMAC_METALFX_DROPS=1; shift ;;
    --cpu-times) export WINMAC_METAL_CPU_TIMES=1; shift ;;
    -h|--help)
      echo "ViceMac Usage: $0 [--mods|--no-mods] [--fg2|--fg3|--fg4|--no-fg] [--skip-intro] [--30fps|--40fps|--uncap] [--54pct|--58pct] [--drops] [--cpu-times] [--prewarm-recent] [--test-seconds N] [--no-quit-apps]"
      exit 0
      ;;
    *)
      echo "ViceMac Usage: $0 [--mods|--no-mods] [--fg2|--fg3|--fg4|--no-fg] [--skip-intro] [--30fps|--40fps|--uncap] [--54pct|--58pct] [--drops] [--cpu-times] [--prewarm-recent] [--test-seconds N] [--no-quit-apps]" >&2
      exit 2
      ;;
  esac
done

[ -f "$GAME_EXE" ] || { echo "Error: game executable not found at $GAME_EXE" >&2; echo "Tip: Select your game folder in ViceMac.app (Setup -> Step 4) or set WINMAC_GAME_EXE." >&2; exit 1; }
if [ ! -f "$GAME_DIR/shaders.rpf" ]; then
  echo "[ViceMac] Warning: shaders.rpf not found beside $GAME_EXE — launch may fail if your game folder is incomplete." >&2
fi
[ -x "$WINE_DIR/bin/wine" ] || { echo "Error: ARM64 Wine not found at $WINE_DIR" >&2; echo "Tip: Open ViceMac.app -> Setup -> Step 5 -> ARM64 Wine (or switch to Rosetta fallback)." >&2; exit 1; }

# Native ARM64 Wine 12 + Apple CrossArchitecture.framework + ARM64EC WinMac environment
export WINMAC_WINE_ARM64=1
export WINMAC_ARM64_TRANSLATOR="${WINMAC_ARM64_TRANSLATOR:-crossarch}"
export WINMAC_ARM64EC=1
# Auto-discover llvm-mingw and libmetalirconverter instead of assuming one user's layout.
if [ -z "${WINMAC_LLVM_MINGW:-}" ]; then
  for _cand in "$REPO/target/llvm-mingw" "$HOME/Library/Caches/winmac-macos-arm64/target/llvm-mingw" "$HOME/Dev/llvm-mingw"; do
    if [ -x "$_cand/bin/arm64ec-w64-mingw32-clang" ]; then
      WINMAC_LLVM_MINGW="$_cand"
      break
    fi
  done
  WINMAC_LLVM_MINGW="${WINMAC_LLVM_MINGW:-$REPO/target/llvm-mingw}"
fi
export WINMAC_LLVM_MINGW
if [ -z "${AR_arm64ec_pc_windows_msvc:-}" ] && [ -x "$WINMAC_LLVM_MINGW/bin/llvm-ar" ]; then
  export AR_arm64ec_pc_windows_msvc="$WINMAC_LLVM_MINGW/bin/llvm-ar"
elif [ -z "${AR_arm64ec_pc_windows_msvc:-}" ] && [ -x /opt/homebrew/opt/llvm/bin/llvm-ar ]; then
  export AR_arm64ec_pc_windows_msvc=/opt/homebrew/opt/llvm/bin/llvm-ar
fi
# Leave WINMAC_MSC_LIB unset unless explicitly provided or present at /usr/local/lib,
# so tools/macos/repro-native.sh can auto-detect CrossOver Preview's arm64 dylib too.
if [ -z "${WINMAC_MSC_LIB:-}" ] && [ -f /usr/local/lib/libmetalirconverter.dylib ]; then
  export WINMAC_MSC_LIB=/usr/local/lib/libmetalirconverter.dylib
fi
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}"
export PATH="$HOME/.cargo/bin:$WINMAC_LLVM_MINGW/bin:$HOME/homebrew/bin:$PATH"
export WINEPREFIX="$WINEPREFIX_DIR"
export WINMAC_GPU=metal
export WINMAC_GAME_EXE="$GAME_EXE"
export WINMAC_PREWARM="$PREWARM_MODE"

# Auto-detect chip generation, cooling class (fanless Air vs active Pro/mini), and RAM
CHIP_BRAND="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
MODEL_NAME="$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ {print $2; exit}' || echo '')"
RAM_BYTES="$(sysctl -n hw.memsize 2>/dev/null || echo 17179869184)"
RAM_GB=$((RAM_BYTES / 1073741824))
IS_AIR=0
case "$MODEL_NAME" in *Air*) IS_AIR=1 ;; esac
IS_M12=0
case "$CHIP_BRAND" in *"Apple M1"*|*"Apple M2"*) IS_M12=1 ;; esac

# Set chip-tier defaults (explicit env vars or preset flags always win).
if [ "$IS_M12" -eq 1 ]; then
  PROFILE_LABEL="${CHIP_BRAND} (M1/M2 Smooth)"
  export WINMAC_APPLE78="${WINMAC_APPLE78:-1}"
  export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-0}"
  export WINMAC_METAL_TILE_KINDS="${WINMAC_METAL_TILE_KINDS:-0}"
  export WINMAC_SHADER_BITS="${WINMAC_SHADER_BITS:-0}"
  export WINMAC_FRAME_RATE="${WINMAC_FRAME_RATE:-60}"
  export WINMAC_UPSCALER_MODE="${WINMAC_UPSCALER_MODE:-50%}"
  export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.50}"
  export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.45}"
  export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.45}"
  export WINMAC_METAL_TEX_MIP_DROP="${WINMAC_METAL_TEX_MIP_DROP:-1}"
  export WINMAC_METAL_ANISOTROPY="${WINMAC_METAL_ANISOTROPY:-8}"
  export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-3}"
  export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-3}"
  export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-0}"
  export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.0}"
  export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-256}"
elif [ "$IS_AIR" -eq 1 ] && [ "$RAM_GB" -le 18 ]; then
  PROFILE_LABEL="${CHIP_BRAND} Air (Cool Sustained)"
  export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-1}"
  export WINMAC_FRAME_RATE="${WINMAC_FRAME_RATE:-60}"
  export WINMAC_UPSCALER_MODE="${WINMAC_UPSCALER_MODE:-50%}"
  export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.55}"
  export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.50}"
  export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.50}"
  export WINMAC_METAL_TEX_MIP_DROP="${WINMAC_METAL_TEX_MIP_DROP:-0}"
  export WINMAC_METAL_ANISOTROPY="${WINMAC_METAL_ANISOTROPY:-16}"
  export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-4}"
  export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-3}"
  export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-0}"
  export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.4}"
  export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-320}"
elif [ "$RAM_GB" -ge 24 ]; then
  PROFILE_LABEL="${CHIP_BRAND} ${RAM_GB}GB (High Headroom)"
  export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-1}"
  export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-9.0}"
  export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-512}"
else
  PROFILE_LABEL="${CHIP_BRAND} ${RAM_GB}GB (Active-Cooled)"
  export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-1}"
fi

# Tuned Apple Silicon defaults (any value already set above or by user wins)
export WINMAC_SET="${WINMAC_SET:-16gb}"
export WINMAC_CONSOLE="${WINMAC_CONSOLE:-series-s}"
export WINMAC_GRAPHICS_PRESET="${WINMAC_GRAPHICS_PRESET:-low}"
export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.65}"
export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.60}"
export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.60}"
export WINMAC_FRAME_RATE="${WINMAC_FRAME_RATE:-120}"
export WINMAC_HDR="${WINMAC_HDR:-0}"
export WINMAC_METAL_RETINA="${WINMAC_METAL_RETINA:-1}"
export WINMAC_METAL_PRESENT_FILTER="${WINMAC_METAL_PRESENT_FILTER:-edge}"
export WINMAC_UPSCALER_MODE="${WINMAC_UPSCALER_MODE:-54%}"
export WINMAC_METALFX_SHARPNESS="${WINMAC_METALFX_SHARPNESS:-0.90}"
export WINMAC_METALFX_FG="${WINMAC_METALFX_FG:-1}"
export WINMAC_METALFX_FG_CLEAN="${WINMAC_METALFX_FG_CLEAN:-1}"
# Only lock out F10's saved frame_generation choice when --fg2/--fg3/--fg4/--no-fg is passed on the CLI.
if [ -n "$VICEMAC_FORCE_FG" ]; then
  export WINMAC_METALFX_FG_EXPLICIT=1
  if [ "$VICEMAC_FORCE_FG" = "off" ]; then
    export WINMAC_METALFX_FG=0
  else
    export WINMAC_METALFX_FG=1
    export WINMAC_METALFX_FG_CLEAN=1
    export WINMAC_METALFX_FG_CLEAN_EXPLICIT=1
  fi
fi
export WINMAC_FSR4="${WINMAC_FSR4:-0}"
export WINMAC_FIDELITYFX_METALFX="${WINMAC_FIDELITYFX_METALFX:-temporal}"
export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-1}"
# Pixel-identical Metal 4 render-pass tile sizes (M3 Max family 9 + M5 family 10 1040x592 table;
# M5 A/B: 30.09 -> 31.39 real FPS med, gpu_ms 32.40 -> 31.80, worst_ms 52.5 -> 44.5, 0 GPU errors).
export WINMAC_METAL_TILE_KINDS="${WINMAC_METAL_TILE_KINDS:-1}"
# Verified on 16 GB Apple M5 (Round 3): exact dead-bit removal (+0.4 to +0.6 real FPS, -0.4 to -0.95 ms GPU,
# worst_ms 41 -> 34 ms, 0 GPU errors, 41-min drive playtest HEAT 0). Off on M1/M2 (untested).
export WINMAC_SHADER_BITS="${WINMAC_SHADER_BITS:-1}"
# Double-free reference race fix (ported from TheHandsomeShr3k/HybridMac 2d1ebf8, GPL-3.0): CPU-only, byte-verified.
export WINMAC_REFERENCE_FIX="${WINMAC_REFERENCE_FIX:-1}"

# Memory & streaming budget (16 GB unified memory)
export WINMAC_METAL_GOVERNOR="${WINMAC_METAL_GOVERNOR:-1}"
unset WINMAC_METAL_GOVERNOR_GB
export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.8}"
export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-384}"
# Adapted from dartersfloss/hayt #152 (16 GB unified memory trim): saves 192 MiB against ~2.4 GB swap pressure.
# Override with WINMAC_DSTORAGE_MEMCACHE=1 WINMAC_DSTORAGE_MEMCACHE_MB=192 to re-enable.
export WINMAC_DSTORAGE_MEMCACHE="${WINMAC_DSTORAGE_MEMCACHE:-0}"
export WINMAC_DSTORAGE_MEMCACHE_CHECK="${WINMAC_DSTORAGE_MEMCACHE_CHECK:-0}"
export WINMAC_DSTORAGE_MEMCACHE_MB="${WINMAC_DSTORAGE_MEMCACHE_MB:-0}"
export WINMAC_ELASTIC_BUDGET="${WINMAC_ELASTIC_BUDGET:-1}"
export WINMAC_ELASTIC_STREAM_BUDGET="${WINMAC_ELASTIC_STREAM_BUDGET:-1}"
unset WINMAC_STREAM_BUDGET

# Sharpness & texture filtering (keeps <=1024 BC3 skin/tattoo fix intact; MIP_DROP=0 keeps full top mips — watch swap on 16 GB)
export WINMAC_METAL_TEX_MIP_DROP="${WINMAC_METAL_TEX_MIP_DROP:-0}"
export WINMAC_METAL_MIP_COPY_WHOLE="${WINMAC_METAL_MIP_COPY_WHOLE:-1}"
# HybridMac 2026-12-29 M5 visual upgrade: 16x anisotropic filtering keeps roads & walls sharp far ahead.
export WINMAC_METAL_ANISOTROPY="${WINMAC_METAL_ANISOTROPY:-16}"
# Opt-in raindrop gray-box fix ported from TheHandsomeShr3k/HybridMac (enable with --drops).
export WINMAC_METALFX_DROPS="${WINMAC_METALFX_DROPS:-0}"

export WINMAC_METAL_THREAD_PRIORITY="${WINMAC_METAL_THREAD_PRIORITY:-1}"
export WINMAC_METAL_BARRIER_GROUPS="${WINMAC_METAL_BARRIER_GROUPS:-1}"
export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-5}"
export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-4}"
export WINMAC_WIRE_OVERLAY="${WINMAC_WIRE_OVERLAY:-1}"
export WINMAC_WIRE_OVERLAY_SAMPLES="${WINMAC_WIRE_OVERLAY_SAMPLES:-1}"
export WINMAC_METAL_TARGET_EVICT_ANY="${WINMAC_METAL_TARGET_EVICT_ANY:-1}"
export WINMAC_DEPTH_TWIN_POOL="${WINMAC_DEPTH_TWIN_POOL:-1}"
export WINMAC_METAL_EVICT_IDLE_WRAPS="${WINMAC_METAL_EVICT_IDLE_WRAPS:-1}"
# Batched Metal handle release & unmap runs (adapted from dartersfloss/hayt #196, GPL-3.0).
export WINMAC_METAL_RELEASE_BATCH="${WINMAC_METAL_RELEASE_BATCH:-1}"
export WINMAC_METAL_UNMAP_BATCH="${WINMAC_METAL_UNMAP_BATCH:-1}"
export WINMAC_DSP_ASYNC="${WINMAC_DSP_ASYNC:-0}"
export RAYS="${RAYS:-0}"
# Auto-enable Stage 3 RT refit, buffer copy, compaction, and top-level refit cadence
# whenever WINMAC_METAL_RT is active directly (without going through RAYS=1 / rays.sh).
if { [ -n "${WINMAC_METAL_RT:-}" ] && [ "${WINMAC_METAL_RT:-0}" != "0" ]; } || [ "${RAYS:-0}" != "0" ]; then
  export WINMAC_METAL_RT_REFIT="${WINMAC_METAL_RT_REFIT:-1}"
  export WINMAC_METAL_RT_COPY="${WINMAC_METAL_RT_COPY:-1}"
  export WINMAC_METAL_RT_COMPACT="${WINMAC_METAL_RT_COMPACT:-1}"
  if [ "$IS_M12" -eq 1 ]; then
    export WINMAC_METAL_RT_TOP_REFIT="${WINMAC_METAL_RT_TOP_REFIT:-120}"
  else
    case "$CHIP_BRAND" in
      *"Apple M5"*) export WINMAC_METAL_RT_TOP_REFIT="${WINMAC_METAL_RT_TOP_REFIT:-12}" ;;
      *)            export WINMAC_METAL_RT_TOP_REFIT="${WINMAC_METAL_RT_TOP_REFIT:-120}" ;;
    esac
  fi
  if [ "$RAM_GB" -le 18 ]; then
    export WINMAC_METAL_RT_POSITIONS_MB="${WINMAC_METAL_RT_POSITIONS_MB:-208}"
  else
    export WINMAC_METAL_RT_POSITIONS_MB="${WINMAC_METAL_RT_POSITIONS_MB:-512}"
  fi
fi
# Includes 32 dead ray-chain compute skips when RAYS=0 (adapted from dartersfloss/hayt #197, GPL-3.0).
export WINMAC_RAY_SKIP="${WINMAC_RAY_SKIP:-resolve,activate,shadow,chain}"
# Restore console float limits only in temporal indirect-light caches (prevents half-NaN/Inf water fireflies under NATIVE_F16=1).
export WINMAC_LIGHT_LIMITS="${WINMAC_LIGHT_LIMITS:-1}"
# Spread targetless lamp-grid sorting passes across all GPU cores (ported from HybridMac, GPL-3.0).
export WINMAC_M4_GRID_LAYERS="${WINMAC_M4_GRID_LAYERS:-16}"
export WINMAC_KEYS="${WINMAC_KEYS:-menu:Enter}"
export WINMAC_DISPATCH_CLAMPS="${WINMAC_DISPATCH_CLAMPS:-1}"
export WINMAC_AMBIENT="${WINMAC_AMBIENT:-estimate}"
# Lift crushed blacks under bridges, porch roofs, car sides, and camera-facing signs (0 GPU cost):
# tuned from 011913 screenshots (RUSTY ANCHOR fixed; porch chairs & sign backs lifted further without washing out sun).
export WINMAC_AMBIENT_FLOOR="${WINMAC_AMBIENT_FLOOR:-0.85}"
export WINMAC_AMBIENT_SKY="${WINMAC_AMBIENT_SKY:-0.36,0.01,0.4}"
export WINMAC_AMBIENT_MIX="${WINMAC_AMBIENT_MIX:-0.45,0.65,0.50,2.5}"
export WINMAC_AMBIENT_SHADE="${WINMAC_AMBIENT_SHADE:-0.35,0.6,0.1,0.45}"
export WINMAC_AMBIENT_REFLECT="${WINMAC_AMBIENT_REFLECT:-0.80}"
export WINMAC_AMBIENT_REFLECT_FLOOR="${WINMAC_AMBIENT_REFLECT_FLOOR:-0.40}"
export WINMAC_ALPHA_LIGHT="${WINMAC_ALPHA_LIGHT:-0}"
export WINMAC_METAL_F16_RNE="${WINMAC_METAL_F16_RNE:-0}"
export WINMAC_METAL_SINGLE_CLAMP="${WINMAC_METAL_SINGLE_CLAMP:-1}"
export WINMAC_METAL_INIT_PROBE_RAYS="${WINMAC_METAL_INIT_PROBE_RAYS:-1}"
export WINMAC_WAIT_FOR_CULL="${WINMAC_WAIT_FOR_CULL:-0}"
export WINMAC_DSTORAGE_ZLIB="${WINMAC_DSTORAGE_ZLIB:-1}"

# Skip disabled post-effects at shader source (verified in gtavi-arm64-20261229-223429.log)
export WINMAC_DEPTH_OF_FIELD="${WINMAC_DEPTH_OF_FIELD:-0}"
export WINMAC_DARK_EDGES="${WINMAC_DARK_EDGES:-0}"
export WINMAC_VIGNETTE="${WINMAC_VIGNETTE:-0}"
export WINMAC_HEAT_HAZE="${WINMAC_HEAT_HAZE:-0}"
export WINMAC_EFFECTS_AT_SOURCE="${WINMAC_EFFECTS_AT_SOURCE:-1}"
# Fuse main character neural-net jobs into 2 GPU jobs (verified in gtavi-arm64-20261230-110528.log: city cpu_gap 4.19 -> 1.50 ms)
export WINMAC_CHARACTER_GRAPH="${WINMAC_CHARACTER_GRAPH:-1}"

export WINMAC_METAL_HITCH_MS="${WINMAC_METAL_HITCH_MS:-0}"
export WINMAC_LIVE_BUDGET="${WINMAC_LIVE_BUDGET:-1}"
export WINMAC_METAL_MEMLOG="${WINMAC_METAL_MEMLOG:-1}"
export WINMAC_METAL_REFLECTION_OPT="${WINMAC_METAL_REFLECTION_OPT:-1}"
export WINMAC_METAL_AMBIENT_CACHED_GROUPS="${WINMAC_METAL_AMBIENT_CACHED_GROUPS:-1}"
export WINMAC_METAL_AMBIENT_OCCLUSION_UNROLL="${WINMAC_METAL_AMBIENT_OCCLUSION_UNROLL:-1}"
export WINMAC_SHADOW_26="${WINMAC_SHADOW_26:-1}"
export WINMAC_METAL_SYNC_SCRATCH="${WINMAC_METAL_SYNC_SCRATCH:-1}"
export WINMAC_PACKET_REUSE="${WINMAC_PACKET_REUSE:-1}"
export WINMAC_DSTORAGE_BATCH="${WINMAC_DSTORAGE_BATCH:-1}"
export WINMAC_XINPUT_ASYNC="${WINMAC_XINPUT_ASYNC:-1}"
unset WINMAC_HALVES_LOCAL_FOR
export WINMAC_WIND_STEPS="${WINMAC_WIND_STEPS:-2}"
# WinMac v0.1.22 M5 defaults: keep 7 zero-loss CPU shortcuts and 2 M5 GPU shortcuts (TWIN_JOIN stays 0 after local regression).
# Revert DIRECT_INDIRECT_COMPUTE=5 and ALIAS_BEFORE=1 / ALIAS_VISIBILITY=0 (414k extra barriers across 409k dispatches;
# +1.3 to +5.8 ms GPU regression in gtavi-arm64-20261230-211558.log vs gtavi-arm64-20261230-121132.log).
export WINMAC_METAL_DIRECT_INDIRECT_COMPUTE="${WINMAC_METAL_DIRECT_INDIRECT_COMPUTE:-0}"
unset WINMAC_MTL4_ALIAS_VISIBILITY
export WINMAC_MTL4_ALIAS_BEFORE="${WINMAC_MTL4_ALIAS_BEFORE:-0}"
export WINMAC_SLEEP_PLAIN="${WINMAC_SLEEP_PLAIN:-1}"
export WINMAC_TASK_YIELDS="${WINMAC_TASK_YIELDS:-1}"
export WINMAC_HIDDEN_CHECK="${WINMAC_HIDDEN_CHECK:-1}"
export WINMAC_BONE_MATRICES="${WINMAC_BONE_MATRICES:-1}"
export WINMAC_PATH_TABLE="${WINMAC_PATH_TABLE:-1}"
export WINMAC_MIXER_FILTER="${WINMAC_MIXER_FILTER:-1}"
export WINMAC_DETAIL_WITH_INPUT="${WINMAC_DETAIL_WITH_INPUT:-1}"
export WINMAC_METAL_BLIT_SCRATCH="${WINMAC_METAL_BLIT_SCRATCH:-1}"
export WINMAC_METAL_AMBIENT_FAST_TRIG="${WINMAC_METAL_AMBIENT_FAST_TRIG:-1}"
export WINMAC_METAL_TWIN_JOIN="${WINMAC_METAL_TWIN_JOIN:-0}"

# Native MetalFX 4 Frame Interpolator + half-res optical flow (avoids custom fg-own double car-rear ghosting)
export WINMAC_METALFX_FG_SETTLE="${WINMAC_METALFX_FG_SETTLE:-1}"
export WINMAC_METALFX_FG_FLOW_DIV="${WINMAC_METALFX_FG_FLOW_DIV:-2}"
export WINMAC_METALFX_FG_OWN="${WINMAC_METALFX_FG_OWN:-0}"
export WINMAC_METALFX_FG_ALONE="${WINMAC_METALFX_FG_ALONE:-0}"
# Lower FG input delay: disable M5's extra 2x pacing hold-back and skip generating during slow hitches.
export WINMAC_METALFX_FG_SPACING="${WINMAC_METALFX_FG_SPACING:-0}"
export WINMAC_METALFX_FG_HITCH_SKIP="${WINMAC_METALFX_FG_HITCH_SKIP:-1}"

export WINMAC_MTL4_PRESENT_WHEN_DONE="${WINMAC_MTL4_PRESENT_WHEN_DONE:-1}"
export WINMAC_AUDIO_PATIENCE_MS="${WINMAC_AUDIO_PATIENCE_MS:-1000}"
export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-1}"
export WINMAC_IDLE_TEXTURE_MEMORY="${WINMAC_IDLE_TEXTURE_MEMORY:-60}"
export WINMAC_XMA_QUIET="${WINMAC_XMA_QUIET:-1}"
export WINMAC_UPLOAD_HERE_KB="${WINMAC_UPLOAD_HERE_KB:-256}"
export WINMAC_METAL_SHADOW_WATCH="${WINMAC_METAL_SHADOW_WATCH:-1}"
export WINMAC_METAL_VIEW_POOL="${WINMAC_METAL_VIEW_POOL:-1}"
export WINMAC_LEAN_SHADERS="${WINMAC_LEAN_SHADERS:-1}"
# Cap pipeline wait at 50 ms on native M5 (overrides v0.1.21 PR #350 250 ms)
export WINMAC_GRAPHICS_BUDGET_MS="${WINMAC_GRAPHICS_BUDGET_MS:-50}"
export WINMAC_COMPUTE_BUDGET_MS="${WINMAC_COMPUTE_BUDGET_MS:-50}"
# Ported Silica 0.3.5: raise only confirmed command-list recording threads (importance 9 -> 14)
export WINMAC_LIST_PRIORITY="${WINMAC_LIST_PRIORITY:-1}"
export WINMAC_METAL_LAZY_STEP_MB="${WINMAC_METAL_LAZY_STEP_MB:-4}"
export WINMAC_WATCH_QUIET="${WINMAC_WATCH_QUIET:-1}"
export WINMAC_PIN_TABLES="${WINMAC_PIN_TABLES:-1}"
export WINMAC_AIM_TOGGLE="${WINMAC_AIM_TOGGLE:-1}"
export WINMAC_FLIGHT_MOUSE="${WINMAC_FLIGHT_MOUSE:-0}"
export WINMAC_LOG="${WINMAC_LOG:-info}"

# Optional shader replacements
if [ -z "${WINMAC_SHADER_REPLACE+x}" ]; then
  _shader_list=""
  for _h in 34fb51b8a0312e82 2dc364df5d3278b8 940c2635dc1312f4 f0c91b4d2578f5bf 0908c3a85098c08c a25ed0e3d4d521ba eae3498e6553afa8 b1317a69b11072be; do
    [ -f "$REPO/target/shader-replace/${_h}.compute.dxil" ] && _shader_list="${_shader_list:+${_shader_list},}${_h}"
  done
  [ -n "$_shader_list" ] && export WINMAC_SHADER_REPLACE="$_shader_list"
fi

# Ensure settings.ini always uses MetalFX temporal upscaler; keep F10's saved frame_generation (off/2x/3x/4x) unless a CLI flag overrides it.
mkdir -p "$(dirname "$SETTINGS_INI")"
if [ ! -f "$SETTINGS_INI" ]; then
  cat > "$SETTINGS_INI" <<EOF
upscaler = temporal
frame_generation = ${VICEMAC_FORCE_FG:-2x}
frame_generation_cleanup = on
present_filter = default
frame_rate = $WINMAC_FRAME_RATE
hdr = off
frame_counter = on
EOF
else
  python3 - "$SETTINGS_INI" "$VICEMAC_FORCE_FG" "${VICEMAC_FRAME_COUNTER:-}" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
fg = sys.argv[2]
fc = sys.argv[3]
txt = p.read_text()
def set_key(s, k, v):
    pat = rf"(?m)^\s*{re.escape(k)}\s*=.*$"
    rep = f"{k} = {v}"
    return re.sub(pat, rep, s) if re.search(pat, s) else s + f"\n{rep}\n"
txt = set_key(txt, "upscaler", "temporal")
txt = set_key(txt, "present_filter", "default")
if fc in ("on", "off"):
    txt = set_key(txt, "frame_counter", fc)
elif not re.search(r"(?m)^\s*frame_counter\s*=", txt):
    txt = set_key(txt, "frame_counter", "on")
if fg:
    txt = set_key(txt, "frame_generation", fg)
elif not re.search(r"(?m)^\s*frame_generation\s*=", txt):
    txt = set_key(txt, "frame_generation", "2x")
txt = set_key(txt, "frame_generation_cleanup", "on")
p.write_text(txt)
PY
fi

cleanup_mod_links() {
  [ -L "$MOD_BIN_LINK" ] && rm -f "$MOD_BIN_LINK"
  [ -L "$MOD_PLUGINS_LINK" ] && rm -f "$MOD_PLUGINS_LINK"
  return 0
}

strip_xinput_override() {
  local raw="${1:-}" out="" part=""
  local old_ifs="$IFS"
  IFS=';'
  for part in $raw; do
    case "$part" in
      ""|xinput1_4=*|xinput1_4) continue ;;
      *) out="${out:+${out};}${part}" ;;
    esac
  done
  IFS="$old_ifs"
  printf '%s' "$out"
}

configure_mods() {
  export WINMAC_MODS="${WINMAC_MODS:-0}"
  local cleaned
  cleaned="$(strip_xinput_override "${WINEDLLOVERRIDES:-}")"
  if [ "$WINMAC_MODS" = "1" ]; then
    if [ ! -f "$MODS_DIR/bin/xinput1_4.dll" ]; then
      echo "[ViceMac] Error: missing mod proxy at $MODS_DIR/bin/xinput1_4.dll" >&2
      echo "[ViceMac] Fix: open ViceMac.app -> Mods -> click 'Build xinput1_4.dll', or toggle Load Mods OFF." >&2
      exit 1
    fi
    if [ ! -f "$MODS_DIR/mods/ViceHook.dll" ] || [ ! -f "$MODS_DIR/mods/Kerosene.asi" ]; then
      echo "[ViceMac] Error: missing ViceHook.dll or Kerosene.asi in $MODS_DIR/mods" >&2
      echo "[ViceMac] Fix: open ViceMac.app -> Mods -> click '1-Click Install', or run with --no-mods." >&2
      exit 1
    fi
    if [ ! -f "$MODS_DIR/mods/ViceHook.ini" ]; then
      echo "[ViceMac] Note: create $MODS_DIR/mods/ViceHook.ini with [textures] storage_hook=0 (see presets/16gb-m5/ViceHook.example.ini) to avoid ARM64EC OpenFile detour crash." >&2
    fi
    mkdir -p "$(dirname "$MOD_BIN_LINK")"
    ln -sfn "$MODS_DIR/bin/xinput1_4.dll" "$MOD_BIN_LINK"
    ln -sfn "$MODS_DIR/mods" "$MOD_PLUGINS_LINK"
    export WINEDLLOVERRIDES="${cleaned:+${cleaned};}xinput1_4=n,b"
  else
    cleanup_mod_links
    export WINEDLLOVERRIDES="${cleaned:+${cleaned};}xinput1_4=b"
  fi
}

configure_mods

kill_tree() {
  local pid="$1" sig="${2:-TERM}" child
  for child in $(pgrep -P "$pid" 2>/dev/null || true); do
    kill_tree "$child" "$sig"
  done
  kill "-$sig" "$pid" 2>/dev/null || true
}

stop_game_cleanly() {
  [ -x "$WINESERVER_BIN" ] && WINEPREFIX="$WINEPREFIX_DIR" "$WINESERVER_BIN" -k 2>/dev/null || true
  if [ -n "${LAUNCH_PID:-}" ] && kill -0 "$LAUNCH_PID" 2>/dev/null; then
    kill_tree "$LAUNCH_PID" TERM
    sleep 2
    kill -0 "$LAUNCH_PID" 2>/dev/null && kill_tree "$LAUNCH_PID" KILL
  fi
  pkill -f "winmac\.exe|game_scarlett_master\.exe" 2>/dev/null || true
}

if [ "$PREWARM_MODE" = "recent" ]; then
  echo "[ViceMac] Warming recent Metal pipeline archive from seeded cache..."
  cd "$REPO" && exec env WINMAC_PREWARM=recent "$REPO/tools/macos/repro-native.sh" "$GAME_EXE"
fi
if [ "$PREWARM_MODE" = "only" ] || [ "$PREWARM_MODE" = "pipelines" ]; then
  echo "[ViceMac] Preparing shaders offline (mode=$PREWARM_MODE) with active chip-tier flags..."
  cd "$REPO" && exec env WINMAC_PREWARM="$PREWARM_MODE" WINMAC_PREWARM_WINDOW="${WINMAC_PREWARM_WINDOW:-0}" \
    WINEPREFIX="$WINEPREFIX_DIR" "$REPO/tools/macos/winmac.sh" run --execute "$GAME_EXE"
fi

if [ "$SKIP_QUIT_APPS" -eq 0 ] && pgrep -f "winmac\.exe|game_scarlett_master\.exe" >/dev/null 2>&1; then
  stop_game_cleanly
  sleep 2
fi

tag="gtavi-arm64-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BENCH_DIR"
log_file="$BENCH_DIR/$tag.log"
watch_log="$BENCH_DIR/$tag-watchdog.log"
NCPU="$(sysctl -n hw.ncpu 2>/dev/null || echo 10)"

_fg_label="F10 saved (default ${WINMAC_METALFX_FG_FACTOR}x)"
[ "$VICEMAC_FORCE_FG" = "off" ] && _fg_label="OFF (native)"
case "$VICEMAC_FORCE_FG" in 2x|3x|4x) _fg_label="$VICEMAC_FORCE_FG (CLI override)" ;; esac
_is_first_launch=1
if ls "$BENCH_DIR"/gtavi-arm64-*.log >/dev/null 2>&1 && grep -q "metal frame summary" "$BENCH_DIR"/gtavi-arm64-*.log 2>/dev/null; then
  _is_first_launch=0
fi

if [ -t 1 ]; then
  printf '\033[1;38;2;255;93;177m[ViceMac]\033[0m \033[1;38;2;88;184;255mNative ARM64 Launcher — %s\033[0m\n' "$PROFILE_LABEL"
  printf '\033[1;38;2;255;93;177m[ViceMac]\033[0m Console=%s FG=%s Scale=%s Cap=%s Crowd=%s Traffic=%s Draw=%s Aniso=%s MipDrop=%s Mods=%s\n' "$WINMAC_CONSOLE" "$_fg_label" "$WINMAC_UPSCALER_MODE" "$WINMAC_FRAME_RATE" "$WINMAC_CROWD_DENSITY" "$WINMAC_TRAFFIC_DENSITY" "$WINMAC_DRAW_SCALE" "$WINMAC_METAL_ANISOTROPY" "$WINMAC_METAL_TEX_MIP_DROP" "$WINMAC_MODS"
  printf '\033[1;38;2;180;123;255m[ViceMac]\033[0m Log: %s\n' "$log_file"
else
  echo "[ViceMac] Native ARM64 Launcher — $PROFILE_LABEL"
  echo "[ViceMac] Console=$WINMAC_CONSOLE FG=$_fg_label Scale=$WINMAC_UPSCALER_MODE Cap=$WINMAC_FRAME_RATE Crowd=$WINMAC_CROWD_DENSITY Traffic=$WINMAC_TRAFFIC_DENSITY Draw=$WINMAC_DRAW_SCALE Aniso=$WINMAC_METAL_ANISOTROPY MipDrop=$WINMAC_METAL_TEX_MIP_DROP Mods=$WINMAC_MODS"
  echo "[ViceMac] Log: $log_file"
fi
if [ "$_is_first_launch" -eq 1 ]; then
  echo ""
  echo "[ViceMac] First launch detected — building & warming up GPU shader pipelines."
  echo "[ViceMac] This takes ~2–6 minutes once (black screen / fps=0 at first is normal)."
  echo "[ViceMac] Please leave this Terminal window open. Later launches start much faster!"
  echo ""
else
  echo "[ViceMac] Starting game — first frame may take 15–90s while shaders warm up..."
fi

(
  cd "$REPO" || exit 1
  exec "$REPO/tools/macos/play-logged.sh" "$tag"
) &
LAUNCH_PID=$!
trap 'stop_game_cleanly; cleanup_mod_links; exit 130' INT TERM

elapsed=0
while kill -0 "$LAUNCH_PID" 2>/dev/null; do
  sleep 5
  elapsed=$((elapsed + 5))
  sys_cpu="$(ps -axo %cpu= 2>/dev/null | awk -v n="$NCPU" '{ s += $1 } END { printf "%.1f", s / n }')"
  g_cpu="$(ps -axo %cpu=,comm= 2>/dev/null | awk -v n="$NCPU" '/winmac|wine|game_scarlett|MTLCompilerService/ { s += $1 } END { printf "%.1f", s / n }')"
  b_cpu="$(ps -axo %cpu=,comm= 2>/dev/null | awk -v n="$NCPU" '/cargo|rustc|lld-link|dxc-d3dmetal/ { s += $1 } END { printf "%.1f", s / n }')"
  therm_limit="$(pmset -g therm 2>/dev/null | awk -F'= *' '/CPU_Speed_Limit/ { print int($2); exit }')"
  therm_limit="${therm_limit:-100}"
  swap_now="$(sysctl -n vm.swapusage 2>/dev/null | awk '{ for (i=1;i<=NF;i++) if ($i=="used") { v=$(i+2); u=substr(v,length(v),1); n=substr(v,1,length(v)-1)+0; if (u=="G") printf "%.0f",n*1024; else printf "%.0f",n } }')"
  fps_now="$(perl -pe 's/\e\[[0-9;]*m//g' "$log_file" 2>/dev/null | sed -n 's/.*metal frame summary.* fps=\([0-9.]*\).*/\1/p' | tail -n 1)"
  state_note=""
  if awk -v b="${b_cpu:-0}" 'BEGIN { exit !(b > 0.5) }'; then
    state_note=" build_cpu=${b_cpu}% (compiling winmac.exe)"
  elif [ -z "$fps_now" ] || [ "$fps_now" = "0" ]; then
    state_note=" (warming up shaders — please wait...)"
  fi
  line="$(date '+%H:%M:%S') t=${elapsed}s sys_cpu=${sys_cpu}% game_cpu=${g_cpu}%${state_note} therm_limit=${therm_limit} swap=${swap_now:-0}MiB fps=${fps_now:-0}"
  echo "[ViceMac Watchdog] $line"
  echo "$line" >> "$watch_log"
  if [ "$TEST_SECONDS" -gt 0 ] && [ "$elapsed" -ge "$TEST_SECONDS" ]; then
    echo "[ViceMac Watchdog] Test window (${TEST_SECONDS}s) done. Stopping..."
    stop_game_cleanly
    break
  fi
done

LAUNCH_RC=0
wait "$LAUNCH_PID" || LAUNCH_RC=$?
trap - INT TERM
cleanup_mod_links
# Surface the real crash/error automatically if the game exited before producing frames.
if [ -f "$log_file" ]; then
  _saw_fps="$(perl -pe 's/\e\[[0-9;]*m//g' "$log_file" 2>/dev/null | grep -m1 'metal frame summary' || true)"
  if [ -z "$_saw_fps" ] || { [ "$LAUNCH_RC" -ne 0 ] && [ "$TEST_SECONDS" -eq 0 ]; }; then
    echo ""
    echo "[ViceMac] Launch exited early (code=$LAUNCH_RC, no frames rendered). Last 40 lines of log:"
    echo "--------------------------------------------------------------------"
    tail -n 40 "$log_file"
    echo "--------------------------------------------------------------------"
    echo "[ViceMac] Full log: $log_file"
    if grep -q "llvm-ar" "$log_file" 2>/dev/null; then
      echo "[ViceMac] Fix: llvm-mingw missing — run: cd \"$REPO\" && ./tools/macos/setup-arm64.sh"
    elif grep -qi "libmetalirconverter" "$log_file" 2>/dev/null; then
      echo "[ViceMac] Fix: libmetalirconverter.dylib not found — install GPTK 4.0 beta 4 DMG or CrossOver Preview, then re-run setup-arm64.sh."
    elif grep -qi "xinput1_4" "$log_file" 2>/dev/null; then
      echo "[ViceMac] Fix: open ViceMac.app -> Mods -> click 'Build xinput1_4.dll', or toggle Load Mods OFF."
    elif grep -qi "shaders.rpf\|game_scarlett" "$log_file" 2>/dev/null; then
      echo "[ViceMac] Fix: verify your game folder contains both game_scarlett_master.exe and shaders.rpf."
    fi
  fi
fi
[ -x "$REPO/tools/macos/score-bench.sh" ] && [ -f "$log_file" ] && "$REPO/tools/macos/score-bench.sh" "$log_file" || true

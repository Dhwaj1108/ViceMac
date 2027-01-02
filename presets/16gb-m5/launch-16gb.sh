#!/bin/bash
# ViceMac — Rosetta 2 Fallback Launcher (16 GB Apple Silicon / M5)
# Features:
#   - Locked 30 FPS target, 1080p @ 50% internal via FSR 4.1.2 Lite-RG (or MetalFX temporal fallback)
#   - SDR default (WINMAC_HDR=0) to avoid blown-out sky/clouds on low EDR headroom; pass --hdr for fixed HDR10 (#596)
#   - WINMAC_METAL_TEX_MIP_DROP=1 with <=1024 BC3 skin protection (zero rainbow skin noise + fast upload_ms)
#   - Balanced world density (CROWD=0.60, TRAFFIC=0.60, DRAW_SCALE=0.50), water untouched
#   - Trackpad-friendly controls (aim_toggle=1, Z=LT / T=RT via controls.example.ini, Arrow-key arcade flight)
#
# Usage:
#   ./presets/16gb-m5/launch-16gb.sh [--hdr] [--mods] [--fsr4|--no-fsr4] [--visual|--low-preset] [--crowd 0.60] [--traffic 0.60]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd)"
GAME_EXE="${WINMAC_GAME_EXE:-$HOME/Games/GTAVI/game_scarlett_master.exe}"

# Override WinMac v0.1.19's hardcoded /opt/homebrew llvm-ar path on llvm-mingw setups
if [ ! -x /opt/homebrew/opt/llvm/bin/llvm-ar ]; then
  for _cand in "$REPO/target/llvm-mingw" "$HOME/Library/Caches/winmac-macos-arm64/target/llvm-mingw" "$HOME/Dev/llvm-mingw"; do
    if [ -x "$_cand/bin/llvm-ar" ]; then
      export AR_x86_64_pc_windows_gnullvm="${AR_x86_64_pc_windows_gnullvm:-$_cand/bin/llvm-ar}"
      break
    fi
  done
fi

# Validate game executable before invoking play-logged.sh
if [ ! -f "$GAME_EXE" ]; then
  echo "[ViceMac Rosetta] Error: game executable not found at $GAME_EXE" >&2
  echo "[ViceMac Rosetta] Tip: Select your game folder in ViceMac.app (Setup -> Step 4) or set WINMAC_GAME_EXE." >&2
  exit 1
fi
_GAME_DIR="$(dirname "$GAME_EXE")"
if [ ! -f "$_GAME_DIR/shaders.rpf" ]; then
  echo "[ViceMac Rosetta] Warning: shaders.rpf not found beside $GAME_EXE — game folder may be incomplete." >&2
fi

# Auto-detect chip generation & fanless Air for smooth defaults (overrides always win)
CHIP_BRAND="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
MODEL_NAME="$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ {print $2; exit}' || echo '')"
RAM_GB=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 17179869184) / 1073741824 ))
IS_AIR=0
case "$MODEL_NAME" in *Air*) IS_AIR=1 ;; esac
IS_M12=0
case "$CHIP_BRAND" in *"Apple M1"*|*"Apple M2"*) IS_M12=1 ;; esac
if [ "$IS_M12" -eq 1 ]; then
  export WINMAC_APPLE78="${WINMAC_APPLE78:-1}"
  export WINMAC_SHADER_BITS="${WINMAC_SHADER_BITS:-0}"
  export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.45}"
  export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.45}"
  export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.50}"
  export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-3}"
  export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-3}"
  export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-0}"
  export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.0}"
  export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-256}"
elif [ "$IS_AIR" -eq 1 ] && [ "$RAM_GB" -le 18 ]; then
  export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.50}"
  export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.50}"
  export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.55}"
  export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-4}"
  export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-3}"
  export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-0}"
  export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.4}"
  export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-320}"
fi

# Default tuned profile (override via env or CLI flags)
export WINMAC_SET="${WINMAC_SET:-16gb}"
export WINMAC_CONSOLE="${WINMAC_CONSOLE:-series-s}"
export WINMAC_FRAME_RATE="${WINMAC_FRAME_RATE:-30}"
export WINMAC_METALFX_FG="${WINMAC_METALFX_FG:-0}"
export WINMAC_METALFX_FG_CLEAN="${WINMAC_METALFX_FG_CLEAN:-0}"
export WINMAC_FIDELITYFX_METALFX="${WINMAC_FIDELITYFX_METALFX:-temporal}"
export WINMAC_PRESENT_MAX="${WINMAC_PRESENT_MAX:-1920x1080}"
export WINMAC_UPSCALER_MODE="${WINMAC_UPSCALER_MODE:-50%}"
export WINMAC_METALFX_SHARPNESS="${WINMAC_METALFX_SHARPNESS:-0.90}"
export WINMAC_METAL_RETINA="${WINMAC_METAL_RETINA:-1}"
export WINMAC_METAL_PRESENT_FILTER="${WINMAC_METAL_PRESENT_FILTER:-edge}"
export WINMAC_HDR="${WINMAC_HDR:-0}"
export WINMAC_HDR_MAX_NITS="${WINMAC_HDR_MAX_NITS:-600}"
export WINMAC_HDR_PAPER_WHITE="${WINMAC_HDR_PAPER_WHITE:-160}"
export WINMAC_HUD_STYLE="${WINMAC_HUD_STYLE:-classic}"
export WINMAC_METAL_FPS_OVERLAY="${WINMAC_METAL_FPS_OVERLAY:-1}"
export WINMAC_SETTINGS_MENU="${WINMAC_SETTINGS_MENU:-1}"

# FSR 4 Lite-RG if built, otherwise MetalFX temporal
if [ -s "$REPO/target/metal-fsr4/x86_64-windows/winmac_metal.dll" ]; then
  export WINMAC_FSR4="${WINMAC_FSR4:-1}"
  export WINMAC_FSR4_MODE="${WINMAC_FSR4_MODE:-lite-rg}"
else
  export WINMAC_FSR4="${WINMAC_FSR4:-0}"
fi

# 16 GB Metal memory, mip cache, and frame stability tuning
export WINMAC_APPLE9_MAX="${WINMAC_APPLE9_MAX:-1}"
export WINMAC_METAL4_CMD="${WINMAC_METAL4_CMD:-1}"
export WINMAC_MTL4_FX="${WINMAC_MTL4_FX:-1}"
export WINMAC_MTL4_BLIT_COALESCE="${WINMAC_MTL4_BLIT_COALESCE:-2}"
export WINMAC_METAL_MTL4_COMPILER="${WINMAC_METAL_MTL4_COMPILER:-1}"
export WINMAC_METAL_FWD_PROGRESS="${WINMAC_METAL_FWD_PROGRESS:-2}"
export WINMAC_METAL_CONTENTION_RELIEF="${WINMAC_METAL_CONTENTION_RELIEF:-1}"
export WINMAC_METAL_BARRIER_REACH="${WINMAC_METAL_BARRIER_REACH:-1}"
export WINMAC_METAL_BARRIER_FILTER="${WINMAC_METAL_BARRIER_FILTER:-1}"
export WINMAC_METAL_SCOPED_BARRIERS="${WINMAC_METAL_SCOPED_BARRIERS:-1}"
export WINMAC_METAL_BARRIER_GROUPS="${WINMAC_METAL_BARRIER_GROUPS:-1}"
export WINMAC_METAL_CONCURRENT_RUN="${WINMAC_METAL_CONCURRENT_RUN:-128}"
export WINMAC_SHADER_CLEAN="${WINMAC_SHADER_CLEAN:-1}"
# Verified on 16 GB Apple M5 (Round 3): dead-bit removal gives +0.4 to +0.6 real FPS, -0.4 to -0.95 ms GPU,
# tighter worst-frame spikes (41 -> 34 ms), 0 GPU errors, 41-min drive playtest HEAT 0. Off on M1/M2 (untested).
export WINMAC_SHADER_BITS="${WINMAC_SHADER_BITS:-1}"
export WINMAC_WATER_FIX="${WINMAC_WATER_FIX:-1}"
export WINMAC_FOG_FIX="${WINMAC_FOG_FIX:-1}"
export WINMAC_METALFX_TEMPORAL_CLAMP="${WINMAC_METALFX_TEMPORAL_CLAMP:-1}"
export WINMAC_METALFX_AUTO_EXPOSURE="${WINMAC_METALFX_AUTO_EXPOSURE:-1}"
export WINMAC_METAL_GOVERNOR="${WINMAC_METAL_GOVERNOR:-1}"
# Use macOS working-set auto cap (11.84 GiB -> 11.10 GiB target): 11.5 (10.78) caused 204-244 eviction passes/min in main city.
unset WINMAC_METAL_GOVERNOR_GB
export WINMAC_METAL_BUDGET_GB="${WINMAC_METAL_BUDGET_GB:-6.8}"
export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-384}"
# Safe with <=1024 BC3 protection in crates/winmac-gpu/src/metal/texture.rs
export WINMAC_METAL_TEX_MIP_DROP="${WINMAC_METAL_TEX_MIP_DROP:-1}"
export WINMAC_METAL_MIP_COPY_WHOLE="${WINMAC_METAL_MIP_COPY_WHOLE:-1}"
export WINMAC_METAL_THREAD_PRIORITY="${WINMAC_METAL_THREAD_PRIORITY:-1}"
export WINMAC_SUBRENDER_WORKERS="${WINMAC_SUBRENDER_WORKERS:-5}"
export WINMAC_DSTORAGE_MEMCACHE="${WINMAC_DSTORAGE_MEMCACHE:-1}"
export WINMAC_DSTORAGE_MEMCACHE_CHECK="${WINMAC_DSTORAGE_MEMCACHE_CHECK:-0}"
export WINMAC_DSTORAGE_MEMCACHE_MB="${WINMAC_DSTORAGE_MEMCACHE_MB:-192}"
export WINMAC_DSTORAGE_ZLIB="${WINMAC_DSTORAGE_ZLIB:-1}"
export WINMAC_DSTORAGE_BATCH="${WINMAC_DSTORAGE_BATCH:-1}"
export WINMAC_ELASTIC_BUDGET="${WINMAC_ELASTIC_BUDGET:-1}"
export WINMAC_ELASTIC_STREAM_BUDGET="${WINMAC_ELASTIC_STREAM_BUDGET:-1}"
export WINMAC_DEPTH_TWIN_POOL="${WINMAC_DEPTH_TWIN_POOL:-1}"
export WINMAC_METAL_EVICT_IDLE_WRAPS="${WINMAC_METAL_EVICT_IDLE_WRAPS:-1}"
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
export WINMAC_RAY_SKIP="${WINMAC_RAY_SKIP:-resolve,activate,shadow,chain}"
export WINMAC_LIGHT_LIMITS="${WINMAC_LIGHT_LIMITS:-1}"
export WINMAC_M4_GRID_LAYERS="${WINMAC_M4_GRID_LAYERS:-16}"

# Lighting & atmosphere (balanced for clean SDR sky/shadows)
export WINMAC_AMBIENT="${WINMAC_AMBIENT:-estimate}"
export WINMAC_AMBIENT_FLOOR="${WINMAC_AMBIENT_FLOOR:-0.28}"
export WINMAC_AMBIENT_SKY="${WINMAC_AMBIENT_SKY:-0.36,0.01,0.4}"
export WINMAC_AMBIENT_REFLECT="${WINMAC_AMBIENT_REFLECT:-0.80}"
export WINMAC_AMBIENT_REFLECT_FLOOR="${WINMAC_AMBIENT_REFLECT_FLOOR:-0.15}"
export WINMAC_ALPHA_LIGHT="${WINMAC_ALPHA_LIGHT:-0}"
export WINMAC_DEPTH_OF_FIELD="${WINMAC_DEPTH_OF_FIELD:-0}"
export WINMAC_DARK_EDGES="${WINMAC_DARK_EDGES:-0}"
export WINMAC_VIGNETTE="${WINMAC_VIGNETTE:-0}"
export WINMAC_HEAT_HAZE="${WINMAC_HEAT_HAZE:-0}"
export WINMAC_WIRE_OVERLAY="${WINMAC_WIRE_OVERLAY:-1}"
export WINMAC_WIRE_OVERLAY_SAMPLES="${WINMAC_WIRE_OVERLAY_SAMPLES:-1}"

# Visual / density preset
export WINMAC_GRAPHICS_PRESET="${WINMAC_GRAPHICS_PRESET:-low}"
export WINMAC_DRAW_SCALE="${WINMAC_DRAW_SCALE:-0.50}"
export WINMAC_CROWD_DENSITY="${WINMAC_CROWD_DENSITY:-0.60}"
export WINMAC_TRAFFIC_DENSITY="${WINMAC_TRAFFIC_DENSITY:-0.60}"
export WINMAC_METAL_REFLECTION_OPT="${WINMAC_METAL_REFLECTION_OPT:-1}"
export WINMAC_METAL_AMBIENT_CACHED_GROUPS="${WINMAC_METAL_AMBIENT_CACHED_GROUPS:-1}"
export WINMAC_METAL_AMBIENT_OCCLUSION_UNROLL="${WINMAC_METAL_AMBIENT_OCCLUSION_UNROLL:-1}"
export WINMAC_SHADOW_26="${WINMAC_SHADOW_26:-1}"
export WINMAC_METAL_SYNC_SCRATCH="${WINMAC_METAL_SYNC_SCRATCH:-1}"
export WINMAC_PACKET_REUSE="${WINMAC_PACKET_REUSE:-1}"
export WINMAC_METAL_F16_RNE="${WINMAC_METAL_F16_RNE:-0}"
export WINMAC_METAL_SINGLE_CLAMP="${WINMAC_METAL_SINGLE_CLAMP:-1}"
export WINMAC_METAL_INIT_PROBE_RAYS="${WINMAC_METAL_INIT_PROBE_RAYS:-1}"
export WINMAC_XINPUT_ASYNC="${WINMAC_XINPUT_ASYNC:-1}"
export WINMAC_DISPATCH_CLAMPS="${WINMAC_DISPATCH_CLAMPS:-1}"

# WinMac v0.1.19 measured M5 (Apple family 10) optimizations.
# WINMAC_HALVES_LOCAL_FOR=known is opt-in (--halves-fast): skipping cross-half sync on those 27 shaders
# caused distant building/road/signboard shadow flicker on 16 GB M5.
export WINMAC_WIND_STEPS="${WINMAC_WIND_STEPS:-2}"
export WINMAC_METAL_DIRECT_INDIRECT_COMPUTE="${WINMAC_METAL_DIRECT_INDIRECT_COMPUTE:-0}"
export WINMAC_TEXTURE_WORKERS="${WINMAC_TEXTURE_WORKERS:-4}"
export WINMAC_METALFX_FG_SETTLE="${WINMAC_METALFX_FG_SETTLE:-1}"
export WINMAC_METALFX_FG_FLOW_DIV="${WINMAC_METALFX_FG_FLOW_DIV:-2}"
export WINMAC_MTL4_PRESENT_WHEN_DONE="${WINMAC_MTL4_PRESENT_WHEN_DONE:-1}"
export WINMAC_AUDIO_PATIENCE_MS="${WINMAC_AUDIO_PATIENCE_MS:-1000}"
export WINMAC_FSR4_PREPARE="${WINMAC_FSR4_PREPARE:-1}"
# WinMac v0.1.20 safe M5 / 16 GB / lower-heat switches
export WINMAC_FULL_SUN_SHADOWS="${WINMAC_FULL_SUN_SHADOWS:-1}"
export WINMAC_IDLE_TEXTURE_MEMORY="${WINMAC_IDLE_TEXTURE_MEMORY:-60}"
export WINMAC_XMA_QUIET="${WINMAC_XMA_QUIET:-1}"
export WINMAC_UPLOAD_HERE_KB="${WINMAC_UPLOAD_HERE_KB:-256}"
export WINMAC_METAL_SHADOW_WATCH="${WINMAC_METAL_SHADOW_WATCH:-1}"
export WINMAC_METAL_VIEW_POOL="${WINMAC_METAL_VIEW_POOL:-1}"
# WinMac v0.1.21: map converted shader libraries & drop translated bytes after pipeline creation (-200+ MiB RAM on M5)
export WINMAC_LEAN_SHADERS="${WINMAC_LEAN_SHADERS:-1}"
# Override v0.1.21 PR #350 (16gb.txt 250 ms wait written for Rosetta M5 Air): cap at 50 ms on native M5 to stop quarter-second hitches
export WINMAC_GRAPHICS_BUDGET_MS="${WINMAC_GRAPHICS_BUDGET_MS:-50}"
export WINMAC_COMPUTE_BUDGET_MS="${WINMAC_COMPUTE_BUDGET_MS:-50}"
# Ported Silica 0.3.5 (238b202): raise only confirmed command-list recording threads (9->14) above job workers
export WINMAC_LIST_PRIORITY="${WINMAC_LIST_PRIORITY:-1}"
# Ported Silica01/Silica wins (GPL-3.0: ef81c10, 6362997, 22bebdb)
export WINMAC_METAL_LAZY_STEP_MB="${WINMAC_METAL_LAZY_STEP_MB:-4}"
export WINMAC_WATCH_QUIET="${WINMAC_WATCH_QUIET:-1}"
export WINMAC_PIN_TABLES="${WINMAC_PIN_TABLES:-1}"
export WINMAC_METALFX_FG_OWN="${WINMAC_METALFX_FG_OWN:-0}"
export WINMAC_METALFX_FG_ALONE="${WINMAC_METALFX_FG_ALONE:-0}"
export WINMAC_METALFX_FG_FACTOR="${WINMAC_METALFX_FG_FACTOR:-2}"
VICEMAC_FORCE_FG="${VICEMAC_FORCE_FG:-}"
if [ -n "${WINMAC_METAL_VIEW_USAGE:-}" ]; then export WINMAC_METAL_VIEW_USAGE; fi

# Controls
export WINMAC_AIM_TOGGLE="${WINMAC_AIM_TOGGLE:-1}"
export WINMAC_FLIGHT_MOUSE="${WINMAC_FLIGHT_MOUSE:-0}"
export WINMAC_PREWARM="${WINMAC_PREWARM:-auto}"
export WINMAC_REFERENCE_FIX="${WINMAC_REFERENCE_FIX:-1}"

while [ $# -gt 0 ]; do
  case "$1" in
    --hdr) export WINMAC_HDR=1; shift ;;
    --sdr) export WINMAC_HDR=0; shift ;;
    --fsr4) export WINMAC_FSR4=1; shift ;;
    --no-fsr4) export WINMAC_FSR4=0; shift ;;
    --wires) export WINMAC_WIRE_OVERLAY=1; shift ;;
    --safe-indirect) export WINMAC_METAL_DIRECT_INDIRECT_COMPUTE=0; shift ;;
    --fast-shadows) export WINMAC_FULL_SUN_SHADOWS=0; shift ;;
    --visual) export WINMAC_GRAPHICS_PRESET=visual; shift ;;
    --low-preset) export WINMAC_GRAPHICS_PRESET=low; shift ;;
    --compress) export WINMAC_METAL_VIEW_USAGE=3; shift ;;
    --halves-fast) export WINMAC_HALVES_LOCAL_FOR=known; shift ;;
    --fg4) export WINMAC_METALFX_FG_FACTOR=4 WINMAC_METALFX_FG_OWN=0 WINMAC_METALFX_FG_ALONE=0; VICEMAC_FORCE_FG=4x; shift ;;
    --fg3) export WINMAC_METALFX_FG_FACTOR=3 WINMAC_METALFX_FG_OWN=0 WINMAC_METALFX_FG_ALONE=0; VICEMAC_FORCE_FG=3x; shift ;;
    --fg2) export WINMAC_METALFX_FG_FACTOR=2 WINMAC_METALFX_FG_OWN=0 WINMAC_METALFX_FG_ALONE=0; VICEMAC_FORCE_FG=2x; shift ;;
    --no-fg) VICEMAC_FORCE_FG=off; shift ;;
    --fg-own) export WINMAC_METALFX_FG_OWN=1 WINMAC_METALFX_FG_ALONE=1; VICEMAC_FORCE_FG=2x; shift ;;
    --mfx-fg) export WINMAC_METALFX_FG_OWN=0 WINMAC_METALFX_FG_ALONE=0; shift ;;
    --fg-ab) export WINMAC_METALFX_FG_OWN=ab WINMAC_METALFX_FG_ALONE=0; shift ;;
    --direct-tex) export WINMAC_DIRECT_TEXTURES=1; shift ;;
    --ds-store) export WINMAC_DSTORAGE_STORE=bcpack; shift ;;
    --crowd) export WINMAC_CROWD_DENSITY="$2"; shift 2 ;;
    --traffic) export WINMAC_TRAFFIC_DENSITY="$2"; shift 2 ;;
    --skip-intro) export WINMAC_SKIP_INTRO=1; shift ;;
    --series-x-1080p)
      export WINMAC_CONSOLE=series-x
      export WINMAC_OUTPUT=1920x1080
      export WINMAC_UPSCALER=metalfx
      shift
      ;;
    --30fps) export WINMAC_FRAME_RATE=30; shift ;;
    --40fps) export WINMAC_FRAME_RATE=40; shift ;;
    --uncap) export WINMAC_FRAME_RATE=120; shift ;;
    --54pct) export WINMAC_UPSCALER_MODE="54%"; shift ;;
    --58pct) export WINMAC_UPSCALER_MODE="58%"; shift ;;
    --drops) export WINMAC_METALFX_DROPS=1; shift ;;
    --cpu-times) export WINMAC_METAL_CPU_TIMES=1; shift ;;
    --test-seconds) shift 2 ;;
    --no-quit-apps) shift ;;
    --prewarm-recent) export WINMAC_PREWARM="recent"; shift ;;
    --prewarm-only) export WINMAC_PREWARM="only"; shift ;;
    --prewarm-pipelines) export WINMAC_PREWARM="pipelines"; shift ;;
    --prewarm-full) export WINMAC_PREWARM="full"; shift ;;
    --no-mods) unset WINEDLLOVERRIDES || true; shift ;;
    --mods) export WINEDLLOVERRIDES="xinput1_4=n,b"; shift ;;
    -h|--help)
      echo "ViceMac Rosetta Usage: $0 [--mods|--no-mods] [--fg2|--fg3|--fg4|--no-fg] [--skip-intro] [--30fps|--40fps|--uncap] [--54pct|--58pct] [--series-x-1080p] [--hdr|--sdr] [--fsr4|--no-fsr4] [--visual|--low-preset] [--crowd N] [--traffic N]"
      exit 0
      ;;
    *) echo "Unknown flag: $1 (run with --help to see supported flags)" >&2; exit 2 ;;
  esac
done

SETTINGS_INI="$HOME/Library/Application Support/WinMac/Saves/7952987A/settings.ini"
mkdir -p "$(dirname "$SETTINGS_INI")"
if [ ! -f "$SETTINGS_INI" ]; then
  cat > "$SETTINGS_INI" <<EOF
upscaler = temporal
frame_generation = ${VICEMAC_FORCE_FG:-2x}
frame_generation_cleanup = on
present_filter = default
frame_rate = 120
hdr = off
frame_counter = on
EOF
else
  python3 - "$SETTINGS_INI" "$VICEMAC_FORCE_FG" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
fg = sys.argv[2]
txt = p.read_text()
def set_key(s, k, v):
    pat = rf"(?m)^\s*{re.escape(k)}\s*=.*$"
    rep = f"{k} = {v}"
    return re.sub(pat, rep, s) if re.search(pat, s) else s + f"\n{rep}\n"
txt = set_key(txt, "upscaler", "temporal")
txt = set_key(txt, "present_filter", "default")
txt = set_key(txt, "frame_counter", "on")
if fg:
    txt = set_key(txt, "frame_generation", fg)
elif not re.search(r"(?m)^\s*frame_generation\s*=", txt):
    txt = set_key(txt, "frame_generation", "2x")
txt = set_key(txt, "frame_generation_cleanup", "on")
p.write_text(txt)
PY
fi

export WINMAC_METALFX_FG="${WINMAC_METALFX_FG:-1}"
export WINMAC_METALFX_FG_CLEAN="${WINMAC_METALFX_FG_CLEAN:-1}"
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
export WINMAC_GAME_EXE="$GAME_EXE"
_fg_label="F10 saved (default ${WINMAC_METALFX_FG_FACTOR}x)"
[ "$VICEMAC_FORCE_FG" = "off" ] && _fg_label="OFF (native)"
case "$VICEMAC_FORCE_FG" in 2x|3x|4x) _fg_label="$VICEMAC_FORCE_FG (CLI override)" ;; esac
if [ -t 1 ]; then
  printf '\033[1;38;2;255;93;177m[ViceMac Rosetta]\033[0m FG=%s Preset=%s HDR=%s FSR4=%s(%s) Crowd=%s Traffic=%s Draw=%s\n' "$_fg_label" "$WINMAC_GRAPHICS_PRESET" "$WINMAC_HDR" "$WINMAC_FSR4" "${WINMAC_FSR4_MODE:-off}" "$WINMAC_CROWD_DENSITY" "$WINMAC_TRAFFIC_DENSITY" "$WINMAC_DRAW_SCALE"
else
  echo "[ViceMac Rosetta] FG=$_fg_label Preset=$WINMAC_GRAPHICS_PRESET HDR=$WINMAC_HDR FSR4=$WINMAC_FSR4(${WINMAC_FSR4_MODE:-off}) Crowd=$WINMAC_CROWD_DENSITY Traffic=$WINMAC_TRAFFIC_DENSITY Draw=$WINMAC_DRAW_SCALE"
fi
_log_tag="gtavi-rosetta-$(date +%Y%m%d-%H%M%S)"
_log_file="$REPO/bench-logs/${_log_tag}.log"
mkdir -p "$REPO/bench-logs"
echo "[ViceMac Rosetta] Chip: $CHIP_BRAND ($RAM_GB GB${IS_AIR:+, Air=$IS_AIR})"
echo "[ViceMac Rosetta] Log: $_log_file"
echo "[ViceMac Rosetta] First launch warms up GPU shaders (~2–6 min, black screen / fps=0 is normal) — please leave Terminal open!"
LAUNCH_RC=0
"$REPO/tools/macos/play-logged.sh" "$_log_tag" || LAUNCH_RC=$?
if [ -f "$_log_file" ]; then
  _saw_fps="$(perl -pe 's/\e\[[0-9;]*m//g' "$_log_file" 2>/dev/null | grep -m1 'metal frame summary' || true)"
  if [ "$LAUNCH_RC" -ne 0 ] || [ -z "$_saw_fps" ]; then
    echo ""
    echo "[ViceMac Rosetta] Launch exited early (code=$LAUNCH_RC, no frames rendered). Last 40 lines of log:"
    echo "--------------------------------------------------------------------"
    tail -n 40 "$_log_file"
    echo "--------------------------------------------------------------------"
    echo "[ViceMac Rosetta] Full log: $_log_file"
    if grep -q "llvm-ar" "$_log_file" 2>/dev/null; then
      echo "[ViceMac Rosetta] Fix: install Xcode CLT + run: cd \"$REPO\" && ./setup.sh"
    elif grep -qi "libmetalirconverter" "$_log_file" 2>/dev/null; then
      echo "[ViceMac Rosetta] Fix: install GPTK 4.0 beta 4 DMG or CrossOver Preview, then re-run ./setup.sh."
    fi
  fi
fi
exit "$LAUNCH_RC"

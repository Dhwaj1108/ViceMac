#!/bin/bash
# ViceMac one-command updater (preserves saves, shader cache, and game files).
# Usage: ./presets/16gb-m5/update.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
LLVM_MINGW="${WINMAC_LLVM_MINGW:-}"
if [ -z "$LLVM_MINGW" ]; then
  for _cand in "$REPO/target/llvm-mingw" "$HOME/Library/Caches/winmac-macos-arm64/target/llvm-mingw" "$HOME/Dev/llvm-mingw"; do
    if [ -x "$_cand/bin/llvm-ar" ]; then
      LLVM_MINGW="$_cand"
      break
    fi
  done
  LLVM_MINGW="${LLVM_MINGW:-$REPO/target/llvm-mingw}"
fi
WINE_ARM64="${WINMAC_WINE_ARM64_DIR:-$HOME/Library/Caches/winmac-macos-arm64/target/wine-arm64}"
MODS_DIR="${WINMAC_MODS_DIR:-$HOME/Games/GTAVI_Mods}"

echo "[ViceMac] Updating repository at $REPO ..."
git -C "$REPO" pull --ff-only origin main

if [ -x "$HOME/Games/launch_gtavi_arm64.sh" ] || [ -f "$HOME/Games/launch_gtavi_arm64.sh" ]; then
  cp "$REPO/presets/16gb-m5/launch-arm64.sh" "$HOME/Games/launch_gtavi_arm64.sh"
  chmod +x "$HOME/Games/launch_gtavi_arm64.sh"
  echo "[ViceMac] Updated ~/Games/launch_gtavi_arm64.sh (2x FG default, --fg3 opt-in)."
fi

if [ -x "$WINE_ARM64/bin/wine" ]; then
  echo "[ViceMac] Native ARM64 Wine detected — rebuilding ARM64 Metal bridge..."
  if [ -x "$LLVM_MINGW/bin/arm64ec-w64-mingw32-clang" ]; then
    (
      cd "$REPO"
      WINMAC_BRIDGE_ARCH=arm64 sh tools/macos/metal-bridge.sh "$REPO/target/metal-arm64" "$LLVM_MINGW/bin/arm64ec-w64-mingw32-clang"
    )
    echo "[ViceMac] Rebuilding ARM64EC ViceMac executable (may take a few minutes)..."
    (
      cd "$REPO"
      _dxc_env=()
      _dxc_lib="$REPO/target/wine-cx/lib/external/D3DMetal.framework/Versions/A/Resources/libdxcompiler.dylib"
      if [ -f "$REPO/target/dxc-d3dmetal" ] && [ -f "$_dxc_lib" ]; then
        _dxc_real="$(cd "$(dirname "$_dxc_lib")" && pwd -P)/libdxcompiler.dylib"
        _dxc_env=(DXC_LIB="$_dxc_real" WINMAC_HELPER_DXC="$REPO/target/dxc-d3dmetal")
      fi
      env -u SDKROOT -u CPATH "${_dxc_env[@]}" \
        PATH="$HOME/.cargo/bin:$LLVM_MINGW/bin:$HOME/homebrew/bin:$PATH" \
        WINMAC_LLVM_MINGW="$LLVM_MINGW" \
        AR_arm64ec_pc_windows_msvc="$LLVM_MINGW/bin/llvm-ar" \
        CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-4}" \
        cargo build --release -p winmac --target arm64ec-pc-windows-msvc
    )
  else
    echo "[ViceMac] llvm-mingw not found at $LLVM_MINGW — run ./tools/macos/setup-arm64.sh to rebuild."
  fi
  if [ -d "$MODS_DIR/mods" ] && ! grep -q "storage_hook=0" "$MODS_DIR/mods/ViceHook.ini" 2>/dev/null; then
    echo "[ViceMac] Warning: add [textures] storage_hook=0 to $MODS_DIR/mods/ViceHook.ini (see presets/16gb-m5/ViceHook.example.ini) before using --mods."
  fi
  echo "[ViceMac] Ready! Launch with:"
  echo "  ./presets/16gb-m5/launch-arm64.sh           # 2x FG default (low latency)"
  echo "  ./presets/16gb-m5/launch-arm64.sh --fg3     # 3x FG (open areas)"
  echo "  ./presets/16gb-m5/launch-arm64.sh --mods    # with mods (Kerosene/ViceHook)"
  echo "  ./presets/16gb-m5/launch-arm64.sh --no-fg   # pure native FPS"
else
  echo "[ViceMac] Native ARM64 Wine not found yet."
  if [ -x "$LLVM_MINGW/bin/x86_64-w64-mingw32-clang" ]; then
    echo "[ViceMac] Rebuilding Rosetta Metal bridge..."
    (
      cd "$REPO"
      sh tools/macos/metal-bridge.sh "$REPO/target/metal" "$LLVM_MINGW/bin/x86_64-w64-mingw32-clang"
    )
  fi
  echo "[ViceMac] For the best FPS, install GPTK 4.0 beta 4 and run ./tools/macos/setup-arm64.sh."
  echo "[ViceMac] Until then, launch with the Rosetta fallback (2x FG default):"
  echo "  ./presets/16gb-m5/launch-16gb.sh"
fi

if [ -f "$REPO/tools/macos/vicemac-app/build.sh" ]; then
  for _app in "$HOME/Applications/ViceMac.app" "/Applications/ViceMac.app"; do
    if [ -d "$_app" ] && [ -w "$(dirname "$_app")" ]; then
      echo "[ViceMac] Rebuilding $_app ..."
      sh "$REPO/tools/macos/vicemac-app/build.sh" "$_app" && xattr -dr com.apple.quarantine "$_app" 2>/dev/null || true
    fi
  done
fi

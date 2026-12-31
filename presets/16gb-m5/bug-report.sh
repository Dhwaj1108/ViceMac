#!/bin/bash
# ViceMac — One-Click Anonymized Bug Report Zipper (inspired by Tequila)
# Collects the latest session log, watchdog log, settings.ini, macOS/M5 specs,
# git version, and mod filenames (NO game files, NO saves, NO credentials).
# Output: ~/Desktop/ViceMac-bugreport-YYYYMMDD-HHMMSS.zip

set -euo pipefail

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

TS="$(date +%Y%m%d-%H%M%S)"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/vicemac-bugreport.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

OUT_ZIP="${1:-$HOME/Desktop/ViceMac-bugreport-$TS.zip}"
REPORT="$STAGE/vicemac-report-$TS"
mkdir -p "$REPORT"

anonymize() {
  sed -E "s|$HOME|~|g; s|/Users/[^/]+|/Users/<user>|g"
}

{
  echo "ViceMac Bug Report — $TS"
  echo "=========================="
  echo
  echo "macOS:"
  sw_vers
  echo
  echo "Hardware:"
  sysctl -n machdep.cpu.brand_string 2>/dev/null || true
  sysctl -n hw.memsize 2>/dev/null | awk '{ printf "RAM: %.1f GiB\n", $1 / 1073741824 }'
  sysctl -n hw.ncpu 2>/dev/null | awk '{ print "CPU cores: " $1 }'
  sysctl -n vm.swapusage 2>/dev/null || true
  pmset -g therm 2>/dev/null || true
  echo
  echo "Repository:"
  if [ -d "$REPO/.git" ]; then
    echo "HEAD: $(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo unknown)"
    git -C "$REPO" status -sb 2>/dev/null || true
  fi
  echo
  echo "Mods (filenames & hashes only):"
  MODS_DIR="${WINMAC_MODS_DIR:-$HOME/Games/GTAVI_Mods}"
  if [ -d "$MODS_DIR" ]; then
    find "$MODS_DIR" -maxdepth 2 -type f \( -name '*.dll' -o -name '*.asi' -o -name '*.ini' \) -print0 2>/dev/null | sort -z | xargs -0 shasum -a 256 2>/dev/null | anonymize || true
  else
    echo "(no mods folder)"
  fi
} > "$REPORT/system-info.txt"

SETTINGS_INI="$HOME/Library/Application Support/WinMac/Saves/7952987A/settings.ini"
if [ -f "$SETTINGS_INI" ]; then
  anonymize < "$SETTINGS_INI" > "$REPORT/settings.ini"
fi

if [ -d "$REPO/bench-logs" ]; then
  LATEST_LOG="$(ls -t "$REPO/bench-logs"/gtavi-arm64-*.log 2>/dev/null | grep -v watchdog | head -n 1 || true)"
  if [ -n "$LATEST_LOG" ]; then
    perl -pe 's/\e\[[0-9;]*m//g' "$LATEST_LOG" | anonymize > "$REPORT/$(basename "$LATEST_LOG")"
    WD="${LATEST_LOG%.log}-watchdog.log"
    [ -f "$WD" ] && anonymize < "$WD" > "$REPORT/$(basename "$WD")"
  fi
fi

(cd "$STAGE" && zip -qr "$OUT_ZIP" "$(basename "$REPORT")")
echo "[ViceMac] Saved anonymized bug report: $OUT_ZIP"
ls -lh "$OUT_ZIP"

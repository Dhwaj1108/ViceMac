#!/bin/bash
# Builds the native SwiftUI ViceMac.app launcher without requiring Xcode.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
OUT_APP="${1:-$HOME/Applications/ViceMac.app}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/vicemac-app.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$OUT_APP/Contents/MacOS" "$OUT_APP/Contents/Resources"

# Generate Vice City neon app icon (.icns) programmatically.
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
swift - "$ICONSET" <<'SWIFT'
import AppKit
import Foundation

let iconset = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]
for (px, name) in sizes {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let r = NSRect(x: 0, y: 0, width: px, height: px)
    let bg = NSBezierPath(roundedRect: r.insetBy(dx: CGFloat(px) * 0.06, dy: CGFloat(px) * 0.06),
                          xRadius: CGFloat(px) * 0.22, yRadius: CGFloat(px) * 0.22)
    NSGradient(colors: [
        NSColor(srgbRed: 0.09, green: 0.05, blue: 0.20, alpha: 1),
        NSColor(srgbRed: 0.03, green: 0.06, blue: 0.14, alpha: 1),
    ])!.draw(in: bg, angle: -45)
    bg.lineWidth = max(1, CGFloat(px) * 0.035)
    NSColor(srgbRed: 1.0, green: 0.36, blue: 0.69, alpha: 0.85).setStroke()
    bg.stroke()

    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: CGFloat(px) * 0.58, weight: .black),
        .foregroundColor: NSColor(srgbRed: 0.34, green: 0.78, blue: 1.0, alpha: 1),
    ]
    let s = "V" as NSString
    let sz = s.size(withAttributes: attrs)
    s.draw(at: NSPoint(x: (CGFloat(px) - sz.width) / 2, y: (CGFloat(px) - sz.height) / 2 + CGFloat(px) * 0.02), withAttributes: attrs)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(iconset)/\(name)"))
}
SWIFT
iconutil -c icns "$ICONSET" -o "$OUT_APP/Contents/Resources/AppIcon.icns"

cat > "$OUT_APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>ViceMac</string>
  <key>CFBundleIdentifier</key>
  <string>dev.vicemac.launcher</string>
  <key>CFBundleName</key>
  <string>ViceMac</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.34</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

# Bundle plain-text macOS gs:[0x20] xinput1_4 proxy source (compiled locally; no DLL shipped).
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd -P)"
if [[ -d "$REPO_ROOT/presets/16gb-m5/xinput-proxy" ]]; then
  rm -rf "$OUT_APP/Contents/Resources/xinput-proxy"
  mkdir -p "$OUT_APP/Contents/Resources/xinput-proxy"
  cp "$REPO_ROOT/presets/16gb-m5/xinput-proxy/xinput_gs20_fix.cpp" \
     "$REPO_ROOT/presets/16gb-m5/xinput-proxy/xinput1_4.def" \
     "$OUT_APP/Contents/Resources/xinput-proxy/"
fi

# Pin deployment target so builds on macOS betas (e.g. 27.4) open on macOS 14.0–27.x+.
MIN_MACOS="14.0"
swiftc -O -parse-as-library -target "arm64-apple-macosx${MIN_MACOS}" \
  -framework AppKit -framework SwiftUI -framework CryptoKit -framework Metal \
  "$SCRIPT_DIR/ViceMacApp.swift" \
  -o "$OUT_APP/Contents/MacOS/ViceMac"

# Verify Mach-O minos matches LSMinimumSystemVersion so incompatible builds never ship.
if command -v vtool >/dev/null 2>&1; then
  ACTUAL_MINOS="$(vtool -show-build "$OUT_APP/Contents/MacOS/ViceMac" | awk '/minos/ {print $2; exit}')"
  if [[ "$ACTUAL_MINOS" != "$MIN_MACOS" ]]; then
    echo "[error] ViceMac binary minos=$ACTUAL_MINOS (expected $MIN_MACOS)" >&2
    exit 1
  fi
fi

chmod +x "$OUT_APP/Contents/MacOS/ViceMac"
codesign --force --deep --sign - "$OUT_APP" >/dev/null 2>&1 || true
echo "[ok] Built $OUT_APP"

import AppKit
import CryptoKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// ViceMac — Native macOS SwiftUI Launcher Dashboard (100% original UI).
// Built on WinMac by sahib453 and the WinMac contributors (GPL-3.0).
// Contains no game files or proprietary third-party binaries.

enum ViceTheme: String, CaseIterable, Identifiable {
    case viceNeon = "Vice Neon"
    case midnightCyan = "Midnight Cyan"
    case stealthCarbon = "Stealth Carbon"
    var id: String { rawValue }

    var bgTop: Color {
        switch self {
        case .viceNeon: return Color(red: 0.055, green: 0.04, blue: 0.13)
        case .midnightCyan: return Color(red: 0.03, green: 0.07, blue: 0.11)
        case .stealthCarbon: return Color(red: 0.07, green: 0.075, blue: 0.085)
        }
    }
    var bgBottom: Color {
        switch self {
        case .viceNeon: return Color(red: 0.025, green: 0.028, blue: 0.075)
        case .midnightCyan: return Color(red: 0.02, green: 0.04, blue: 0.07)
        case .stealthCarbon: return Color(red: 0.045, green: 0.048, blue: 0.055)
        }
    }
    var cardBg: Color { Color.white.opacity(0.055) }
    var accentA: Color {
        switch self {
        case .viceNeon: return Color(red: 1.00, green: 0.36, blue: 0.69)
        case .midnightCyan: return Color(red: 0.22, green: 0.88, blue: 1.00)
        case .stealthCarbon: return Color(red: 0.82, green: 0.88, blue: 0.96)
        }
    }
    var accentB: Color {
        switch self {
        case .viceNeon: return Color(red: 0.34, green: 0.72, blue: 1.00)
        case .midnightCyan: return Color(red: 0.24, green: 0.96, blue: 0.62)
        case .stealthCarbon: return Color(red: 0.50, green: 0.62, blue: 0.78)
        }
    }
    var gradient: LinearGradient {
        LinearGradient(colors: [accentA, accentB], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct LaunchPreset: Identifiable, Hashable {
    let id: String
    let title: String
    let badge: String
    let subtitle: String
    let fgFlag: String
    let upscaler: String      // "" = auto chip-tier tuned by launcher
    let mipDrop: String       // "" = auto chip-tier tuned by launcher
    let drawScale: String     // "" = auto chip-tier tuned by launcher
    let shadowLift: String
    var console: String = ""  // "" = series-s default, "series-x" for Series X 1080p
    var output: String = ""   // e.g. "1920x1080"
    var upscalerBackend: String = "" // e.g. "metalfx"
}

let allPresets: [LaunchPreset] = [
    LaunchPreset(id: "balanced", title: "Balanced Daily (Auto)", badge: "2x FG",
                 subtitle: "Auto-tunes for M1/M2, Air & M5 • Cool & Smooth • 2x FG",
                 fgFlag: "--fg2", upscaler: "", mipDrop: "", drawScale: "", shadowLift: "0.85"),
    LaunchPreset(id: "seriesx1080", title: "Series X 1080p", badge: "QUALITY",
                 subtitle: "Higher detail & draw • 1080p MetalFX • 2x FG (~28 base on M5)",
                 fgFlag: "--fg2", upscaler: "", mipDrop: "0", drawScale: "0.65", shadowLift: "0.85",
                 console: "series-x", output: "1920x1080", upscalerBackend: "metalfx"),
    LaunchPreset(id: "quality", title: "Max Quality Native", badge: "NATIVE",
                 subtitle: "58% -> 1080p • Full Mips • Draw 0.70 • Zero FG Artifacts",
                 fgFlag: "--no-fg", upscaler: "58%", mipDrop: "0", drawScale: "0.70", shadowLift: "0.85"),
    LaunchPreset(id: "showcase", title: "120 FG Showcase", badge: "4x FG",
                 subtitle: "50% -> 1080p • Full Mips • Draw 0.65 • Smooth Reels/SS",
                 fgFlag: "--fg4", upscaler: "50%", mipDrop: "0", drawScale: "0.65", shadowLift: "0.85"),
    LaunchPreset(id: "latency", title: "Low Latency (M1/Air)", badge: "FAST",
                 subtitle: "50% -> 1080p • MIP Drop 1 • Draw 0.50 • Lowest Delay & Heat",
                 fgFlag: "--no-fg", upscaler: "50%", mipDrop: "1", drawScale: "0.50", shadowLift: "0.85"),
]

struct ModEntry: Identifiable {
    let id: String
    let name: String
    let path: String
    let present: Bool
    let shaShort: String
}

struct TelemetrySnapshot {
    var chip: String = "Apple Silicon"
    var ramGB: String = "16 GB"
    var swapMiB: String = "—"
    var thermal: String = "Nominal (0)"
    var repoCommit: String = "—"
    var latestFPS: String = "—"
    var latestLogPath: String = ""
    var storageHookSafe: Bool = false
    var keroseneVersion: String = "Not installed"
    var mods: [ModEntry] = []
    var allModsReady: Bool = false
}

struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
}

private struct GHRelease: Decodable {
    let tag_name: String
    let html_url: String?
    let assets: [GHAsset]
}

private struct GHAsset: Decodable {
    let name: String
    let browser_download_url: String
}

final class LauncherState: ObservableObject {
    @Published var theme: ViceTheme = .viceNeon
    @Published var selectedPreset: LaunchPreset = allPresets[0]
    @Published var useMods: Bool = true
    @Published var skipIntro: Bool = false
    @Published var useRosettaFallback: Bool = false
    @Published var showPalette: Bool = false
    @Published var paletteQuery: String = ""
    @Published var statusLine: String = "Ready"
    @Published var telemetry = TelemetrySnapshot()
    @Published var activeTab: String = "Home"

    @Published var gameExePath: String = ""
    @Published var hasShadersRpf: Bool = false
    @Published var isScanningGame: Bool = false
    @Published var repoPath: String = ""
    @Published var repoReady: Bool = false
    @Published var arm64WineReady: Bool = false
    @Published var rosettaWineReady: Bool = false
    @Published var isInstallingMods: Bool = false
    @Published var modProgressText: String = ""
    @Published var xcodeReady: Bool = false
    @Published var rosettaReady: Bool = false
    @Published var brewReady: Bool = false
    @Published var gptkReady: Bool = false
    @Published var gptkNote: String = ""

    // 1-click automated setup pipeline ("Goes by itself")
    enum AutoStepState: String { case pending = "Not started", running = "Running", done = "Done", skipped = "Skipped", failed = "Failed" }
    struct AutoSetupStep: Identifiable {
        let id: String
        let title: String
        var detail: String
        var state: AutoStepState = .pending
        var elapsedSec: Int = 0
    }
    @Published var isAutoSettingUp: Bool = false
    @Published var showSetupLog: Bool = false
    @Published var autoSetupStatus: String = ""
    @Published var autoSetupLogTail: String = ""
    @Published var autoSetupSteps: [AutoSetupStep] = [
        AutoSetupStep(id: "repo", title: "Source code of ViceMac", detail: "Clones or updates Dhwaj1108/ViceMac in ~/Dev/ViceMac"),
        AutoSetupStep(id: "wine", title: "Wine for ViceMac", detail: "Runs setup-arm64.sh (ARM64 Wine + CrossArchitecture + llvm-mingw)"),
        AutoSetupStep(id: "build", title: "Metal bridge & engine build", detail: "Builds ARM64 Metal bridge and winmac.exe (preserves cache)"),
        AutoSetupStep(id: "game", title: "Detect game folder", detail: "Scans for game_scarlett_master.exe + shaders.rpf"),
        AutoSetupStep(id: "app", title: "The app in Applications", detail: "Ensures ViceMac.app is installed cleanly outside Downloads"),
    ]
    private var autoSetupProc: Process? = nil
    private var autoSetupTimer: Timer? = nil
    private var autoSetupStart: Date? = nil
    private var autoSetupActiveIdx: Int = -1
    private var autoSetupStepStart: Date? = nil
    let autoSetupLogPath: String = "\(NSHomeDirectory())/Library/Logs/ViceMac-setup.log"

    // In-app self-updater (GitHub Releases)
    @Published var currentVersion: String = "0.1.29"
    @Published var autoProfileLabel: String = "Auto-Detecting Chip…"
    @Published var latestReleaseTag: String = ""
    @Published var latestAppZipURL: String = ""
    @Published var latestReleasePageURL: String = ""
    @Published var updateAvailable: Bool = false
    @Published var isCheckingUpdate: Bool = false
    @Published var isUpdatingApp: Bool = false
    @Published var updateStatusText: String = ""

    // Pre-launch low-memory check (adapted from TheHandsomeShr3k/HybridMac 974da29a, GPL-3.0).
    struct HeavyApp: Identifiable {
        let id: String
        let name: String
        let bundleID: String
        let gb: Double
        let app: NSRunningApplication
    }
    struct MemoryWarningState {
        let macGB: Double
        let gameGB: Double
        let macOSBaseGB: Double
        let apps: [HeavyApp]
        var selectedIDs: Set<String>
        var quitting: Bool = false
        var stillOpen: [String] = []
        var totalAppsGB: Double { apps.reduce(0) { $0 + $1.gb } }
        var selectedGB: Double { apps.reduce(0) { $0 + (selectedIDs.contains($1.id) ? $1.gb : 0) } }
        var fitsAfterQuit: Bool { gameGB + macOSBaseGB + (totalAppsGB - selectedGB) <= macGB }
    }
    @Published var memoryWarning: MemoryWarningState? = nil
    @Published var skipMemoryWarning: Bool = false

    let modsPath: String
    let settingsPath: String
    private let defaults = UserDefaults.standard
    private let gameExeKey = "vicemac.gameExePath"
    private let repoPathKey = "vicemac.repoPath"
    private let skipMemWarnKey = "vicemac.skipMemoryWarning"

    var gameDirPath: String {
        gameExePath.isEmpty ? "" : (gameExePath as NSString).deletingLastPathComponent
    }

    var launcherPath: String {
        let home = NSHomeDirectory()
        let repoLauncher = "\(repoPath)/presets/16gb-m5/launch-arm64.sh"
        if !repoPath.isEmpty && FileManager.default.fileExists(atPath: repoLauncher) {
            return repoLauncher
        }
        let installed = "\(home)/Games/launch_gtavi_arm64.sh"
        if FileManager.default.fileExists(atPath: installed) { return installed }
        return repoLauncher
    }

    var yourPartDoneCount: Int {
        (xcodeReady ? 1 : 0) + (rosettaReady ? 1 : 0) + (brewReady ? 1 : 0) + (gptkReady ? 1 : 0)
    }

    var yourPartReady: Bool { yourPartDoneCount == 4 }

    var setupStepsDone: Int {
        var n = 0
        if xcodeReady { n += 1 }
        if brewReady { n += 1 }
        if repoReady { n += 1 }
        if !gameExePath.isEmpty && FileManager.default.fileExists(atPath: gameExePath) { n += 1 }
        if arm64WineReady || rosettaWineReady { n += 1 }
        return n
    }

    var allSetupReady: Bool { setupStepsDone == 5 }

    init() {
        let home = NSHomeDirectory()
        modsPath = "\(home)/Games/GTAVI_Mods"
        settingsPath = "\(home)/Library/Application Support/WinMac/Saves/7952987A/settings.ini"
        skipMemoryWarning = defaults.bool(forKey: skipMemWarnKey)
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, !v.isEmpty {
            currentVersion = v
        }
        if let savedExe = defaults.string(forKey: gameExeKey), FileManager.default.fileExists(atPath: savedExe) {
            gameExePath = savedExe
            hasShadersRpf = FileManager.default.fileExists(atPath: "\((savedExe as NSString).deletingLastPathComponent)/shaders.rpf")
        }
        detectRepo()
        detectRuntimes()
        detectPrerequisites()
        if !allSetupReady {
            activeTab = "Setup"
        }
        refreshTelemetry()
        if gameExePath.isEmpty {
            scanForGame()
        }
        checkForAppUpdate(silent: true)
    }

    func detectPrerequisites() {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        let xPath = runShell("xcode-select -p 2>/dev/null")
        xcodeReady = !xPath.isEmpty && fm.fileExists(atPath: xPath)
        rosettaReady = fm.fileExists(atPath: "/Library/Apple/usr/libexec/oah/libRosettaRuntime")
            || runShell("/usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null && echo ok") == "ok"
        let brewPaths = ["/opt/homebrew/bin/brew", "\(home)/homebrew/bin/brew", "/usr/local/bin/brew"]
        brewReady = brewPaths.contains { fm.isExecutableFile(atPath: $0) }
        // Detect GPTK / libmetalirconverter already installed, mounted, or downloaded.
        if arm64WineReady || fm.fileExists(atPath: "/usr/local/lib/libmetalirconverter.dylib") {
            gptkReady = true
            gptkNote = arm64WineReady ? "Installed with ARM64 Wine" : "libmetalirconverter ready"
        } else {
            let vols = (try? fm.contentsOfDirectory(atPath: "/Volumes")) ?? []
            if let v = vols.first(where: { $0.localizedCaseInsensitiveContains("Evaluation environment") || $0.localizedCaseInsensitiveContains("Game Porting") }) {
                gptkReady = true
                gptkNote = "Mounted at /Volumes/\(v)"
            } else {
                let dls = (try? fm.contentsOfDirectory(atPath: "\(home)/Downloads")) ?? []
                if let d = dls.first(where: { $0.lowercased().hasSuffix(".dmg") && ($0.localizedCaseInsensitiveContains("game_porting") || $0.localizedCaseInsensitiveContains("game porting") || $0.localizedCaseInsensitiveContains("gptk") || $0.localizedCaseInsensitiveContains("evaluation")) }) {
                    gptkReady = true
                    gptkNote = "Found ~/Downloads/\(d)"
                } else {
                    let xoPaths = [
                        "/Applications/CrossOver Preview.app/Contents/SharedSupport/CrossOver/lib64/apple_gptk/external/D3DMetal.framework",
                        "\(home)/Applications/CrossOver Preview.app/Contents/SharedSupport/CrossOver/lib64/apple_gptk/external/D3DMetal.framework",
                    ]
                    if xoPaths.contains(where: { fm.fileExists(atPath: $0) }) {
                        gptkReady = true
                        gptkNote = "CrossOver Preview D3DMetal found"
                    } else {
                        gptkReady = false
                        gptkNote = "Download GPTK 4.0 beta 4 DMG once (free Apple ID)"
                    }
                }
            }
        }
    }

    func installXcodeTools() {
        runInTerminal("xcode-select --install", status: "Starting Xcode Command Line Tools installer...")
    }

    func installRosetta2() {
        runInTerminal("/usr/sbin/softwareupdate --install-rosetta --agree-to-license && echo 'Rosetta 2 installed! Return to ViceMac and click Recheck.'",
                      status: "Installing Rosetta 2 in Terminal...")
    }

    func installHomebrew() {
        runInTerminal("/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"",
                      status: "Opening official Homebrew installer in Terminal...")
    }

    func openBrewSite() {
        if let url = URL(string: "https://brew.sh") { NSWorkspace.shared.open(url) }
    }

    func openSetupLog() {
        let url = URL(fileURLWithPath: autoSetupLogPath)
        if !FileManager.default.fileExists(atPath: autoSetupLogPath) {
            try? FileManager.default.createDirectory(atPath: url.deletingLastPathComponent().path, withIntermediateDirectories: true)
            try? "ViceMac setup log (no auto-setup run yet)\n".write(to: url, atomically: true, encoding: .utf8)
        }
        NSWorkspace.shared.open(url)
    }

    func stopFullAutoSetup() {
        guard isAutoSettingUp else { return }
        if let p = autoSetupProc, p.isRunning {
            let pid = p.processIdentifier
            let killer = Process()
            killer.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            killer.arguments = ["-TERM", "-P", "\(pid)"]
            try? killer.run(); killer.waitUntilExit()
            p.terminate()
        }
        autoSetupTimer?.invalidate()
        autoSetupTimer = nil
        isAutoSettingUp = false
        autoSetupStatus = "Setup stopped by user"
        statusLine = autoSetupStatus
        if autoSetupActiveIdx >= 0 && autoSetupActiveIdx < autoSetupSteps.count && autoSetupSteps[autoSetupActiveIdx].state == .running {
            autoSetupSteps[autoSetupActiveIdx].state = .failed
            autoSetupSteps[autoSetupActiveIdx].detail = "Stopped"
        }
    }

    func startFullAutoSetup() {
        guard !isAutoSettingUp else { return }
        detectPrerequisites()
        detectRepo()
        detectRuntimes()
        if !xcodeReady {
            autoSetupStatus = "Finish Xcode Command Line Tools first (Your part step 1)"
            statusLine = autoSetupStatus
            return
        }
        if !brewReady {
            autoSetupStatus = "Install Homebrew first (Your part step 3)"
            statusLine = autoSetupStatus
            return
        }
        isAutoSettingUp = true
        autoSetupLogTail = ""
        autoSetupStatus = "Starting automatic setup..."
        statusLine = autoSetupStatus
        autoSetupStart = Date()
        autoSetupActiveIdx = -1
        for i in autoSetupSteps.indices {
            autoSetupSteps[i].state = .pending
            autoSetupSteps[i].elapsedSec = 0
        }

        let logURL = URL(fileURLWithPath: autoSetupLogPath)
        try? FileManager.default.createDirectory(atPath: logURL.deletingLastPathComponent().path, withIntermediateDirectories: true)
        try? "=== ViceMac Auto Setup \(Date()) ===\n".write(to: logURL, atomically: true, encoding: .utf8)

        autoSetupTimer?.invalidate()
        autoSetupTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isAutoSettingUp else { return }
            let idx = self.autoSetupActiveIdx
            if idx >= 0 && idx < self.autoSetupSteps.count, let s = self.autoSetupStepStart {
                self.autoSetupSteps[idx].elapsedSec = Int(Date().timeIntervalSince(s))
            }
        }

        let targetRepo = repoPath.isEmpty ? "\(NSHomeDirectory())/Dev/ViceMac" : repoPath
        let currentApp = Bundle.main.bundleURL.standardizedFileURL.path
        let needWine = !arm64WineReady
        let script = """
        set -euo pipefail
        export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/opt/homebrew/opt/rustup/bin:$HOME/homebrew/bin:/usr/local/bin:$PATH"
        REPO=\(sq(targetRepo))
        APP_SRC=\(sq(currentApp))

        echo "@@STEP:0:RUN@@Checking ViceMac source code..."
        if [ -d "$REPO/.git" ]; then
          echo "Found repo at $REPO — updating..."
          git -C "$REPO" pull --ff-only origin main 2>&1 || echo "Repo already up to date (or has local edits — keeping them)."
        else
          mkdir -p "$(dirname "$REPO")"
          git clone https://github.com/Dhwaj1108/ViceMac.git "$REPO"
        fi
        if [ -f "$REPO/presets/16gb-m5/launch-arm64.sh" ]; then
          mkdir -p "$HOME/Games"
          cp "$REPO/presets/16gb-m5/launch-arm64.sh" "$HOME/Games/launch_gtavi_arm64.sh"
          chmod +x "$HOME/Games/launch_gtavi_arm64.sh"
        fi
        echo "@@STEP:0:DONE@@Ready at $REPO"

        echo "@@STEP:1:RUN@@Checking Native ARM64 Wine & CrossArchitecture..."
        if [ \(needWine ? "1" : "0") -eq 1 ]; then
          if [ ! -x "$HOME/Library/Caches/winmac-macos-arm64/target/wine-arm64/bin/wine" ] && [ ! -x "$REPO/target/wine-arm64/bin/wine" ]; then
            cd "$REPO"
            ./tools/macos/setup-arm64.sh
          fi
        fi
        echo "@@STEP:1:DONE@@ARM64 Wine ready"

        echo "@@STEP:2:RUN@@Checking Metal bridge & engine binary..."
        cd "$REPO"
        MINGW=""
        for _c in "$REPO/target/llvm-mingw" "$HOME/Library/Caches/winmac-macos-arm64/target/llvm-mingw" "$HOME/Dev/llvm-mingw"; do
          if [ -x "$_c/bin/arm64ec-w64-mingw32-clang" ]; then MINGW="$_c"; break; fi
        done
        if [ -n "$MINGW" ] && [ -x "$HOME/Library/Caches/winmac-macos-arm64/target/wine-arm64/bin/wine" ]; then
          export WINMAC_LLVM_MINGW="$MINGW"
          [ -x "$MINGW/bin/llvm-ar" ] && export AR_arm64ec_pc_windows_msvc="$MINGW/bin/llvm-ar"
          export PATH="$HOME/.cargo/bin:$MINGW/bin:$PATH"
          if [ ! -f "$REPO/target/metal-arm64/arm64-unix/winmac_metal.dylib" ]; then
            WINMAC_BRIDGE_ARCH=arm64 sh tools/macos/metal-bridge.sh "$REPO/target/metal-arm64" "$MINGW/bin/arm64ec-w64-mingw32-clang"
          fi
          if [ ! -f "$REPO/target/arm64ec-pc-windows-msvc/release/winmac.exe" ]; then
            _dxc_env=""
            _dxc_lib="$REPO/target/wine-cx/lib/external/D3DMetal.framework/Versions/A/Resources/libdxcompiler.dylib"
            if [ -f "$REPO/target/dxc-d3dmetal" ] && [ -f "$_dxc_lib" ]; then
              _dxc_real="$(cd "$(dirname "$_dxc_lib")" && pwd -P)/libdxcompiler.dylib"
              env -u SDKROOT -u CPATH DXC_LIB="$_dxc_real" WINMAC_HELPER_DXC="$REPO/target/dxc-d3dmetal" CARGO_BUILD_JOBS=4 cargo build --release -p winmac --target arm64ec-pc-windows-msvc
            else
              env -u SDKROOT -u CPATH CARGO_BUILD_JOBS=4 cargo build --release -p winmac --target arm64ec-pc-windows-msvc
            fi
          fi
          echo "@@STEP:2:DONE@@Bridge & winmac.exe ready"
        else
          echo "@@STEP:2:DONE@@Skipped (ARM64 Wine or llvm-mingw will build on first launch)"
        fi

        echo "@@STEP:3:RUN@@Scanning for game folder..."
        echo "@@STEP:3:DONE@@Scan triggered in app"

        echo "@@STEP:4:RUN@@Checking ViceMac.app installation..."
        DEST="/Applications/ViceMac.app"
        [ -w "/Applications" ] || DEST="$HOME/Applications/ViceMac.app"
        if [ "$APP_SRC" != "$DEST" ] && [ -d "$APP_SRC" ]; then
          mkdir -p "$(dirname "$DEST")"
          rm -rf "$DEST.new" 2>/dev/null || true
          /usr/bin/ditto "$APP_SRC" "$DEST.new"
          [ -e "$DEST" ] && mv "$DEST" "$DEST.old"
          mv "$DEST.new" "$DEST"
          rm -rf "$DEST.old" 2>/dev/null || true
          /usr/bin/xattr -cr "$DEST" 2>/dev/null || true
          echo "@@STEP:4:DONE@@Installed to $DEST"
        else
          echo "@@STEP:4:DONE@@Already installed at $DEST"
        fi
        echo "@@ALL_DONE@@"
        """

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = ["-c", script]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            self.autoSetupProc = proc

            var buf = ""
            var logBuf = [String]()
            let logFH = try? FileHandle(forWritingTo: logURL)
            logFH?.seekToEndOfFile()

            let handleLine: (String) -> Void = { line in
                if let d = (line + "\n").data(using: .utf8) { try? logFH?.write(contentsOf: d) }
                if line.hasPrefix("@@STEP:") {
                    let rest = String(line.dropFirst(7))
                    let parts = rest.split(separator: "@@", maxSplits: 1, omittingEmptySubsequences: false)
                    let meta = String(parts[0]).split(separator: ":")
                    let msg = parts.count > 1 ? String(parts[1]) : ""
                    if meta.count >= 2, let idx = Int(meta[0]), idx >= 0 && idx < 5 {
                        let kind = String(meta[1])
                        DispatchQueue.main.async {
                            if kind == "RUN" {
                                self.autoSetupActiveIdx = idx
                                self.autoSetupStepStart = Date()
                                self.autoSetupSteps[idx].state = .running
                                if !msg.isEmpty { self.autoSetupSteps[idx].detail = msg }
                                self.autoSetupStatus = msg.isEmpty ? self.autoSetupSteps[idx].title : msg
                                self.statusLine = self.autoSetupStatus
                            } else if kind == "DONE" {
                                self.autoSetupSteps[idx].state = .done
                                if !msg.isEmpty { self.autoSetupSteps[idx].detail = msg }
                                if idx == 3 { self.scanForGame() }
                            }
                        }
                    }
                    return
                }
                if line == "@@ALL_DONE@@" { return }
                let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty { return }
                logBuf.append(clean)
                if logBuf.count > 120 { logBuf.removeFirst(logBuf.count - 120) }
                let tailText = logBuf.suffix(24).joined(separator: "\n")
                DispatchQueue.main.async {
                    self.autoSetupLogTail = tailText
                    if self.autoSetupActiveIdx >= 0 && self.autoSetupActiveIdx < self.autoSetupSteps.count && self.autoSetupSteps[self.autoSetupActiveIdx].state == .running {
                        self.autoSetupSteps[self.autoSetupActiveIdx].detail = String(clean.prefix(110))
                    }
                }
            }

            pipe.fileHandleForReading.readabilityHandler = { fh in
                let chunk = fh.availableData
                if chunk.isEmpty { return }
                if let str = String(data: chunk, encoding: .utf8) {
                    buf += str
                    while let nl = buf.firstIndex(of: "\n") {
                        let line = String(buf[..<nl])
                        buf.removeSubrange(...nl)
                        handleLine(line)
                    }
                }
            }

            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                handleLine("Failed to start setup: \(error.localizedDescription)")
            }
            pipe.fileHandleForReading.readabilityHandler = nil
            if !buf.isEmpty { handleLine(buf) }
            try? logFH?.close()

            let ok = proc.terminationStatus == 0
            DispatchQueue.main.async {
                self.autoSetupProc = nil
                self.autoSetupTimer?.invalidate()
                self.autoSetupTimer = nil
                self.isAutoSettingUp = false
                self.refreshTelemetry()
                if ok {
                    self.autoSetupStatus = "All automatic steps finished! Ready to play."
                    self.statusLine = self.autoSetupStatus
                } else {
                    if self.autoSetupActiveIdx >= 0 && self.autoSetupActiveIdx < self.autoSetupSteps.count && self.autoSetupSteps[self.autoSetupActiveIdx].state == .running {
                        self.autoSetupSteps[self.autoSetupActiveIdx].state = .failed
                    }
                    self.showSetupLog = true
                    self.autoSetupStatus = "Setup paused with an error — check the log below (or click Show Log)"
                    self.statusLine = self.autoSetupStatus
                }
            }
        }
    }

    private func findMingwDir() -> String? {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var cands = [
            "\(home)/Library/Caches/winmac-macos-arm64/target/llvm-mingw",
            "\(home)/Dev/llvm-mingw",
        ]
        if !repoPath.isEmpty {
            cands.insert("\(repoPath)/target/llvm-mingw", at: 0)
        }
        return cands.first { fm.isExecutableFile(atPath: "\($0)/bin/llvm-ar") }
    }

    private func findMingwCXX() -> String? {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        var cands = [
            "\(home)/Dev/llvm-mingw/bin/x86_64-w64-mingw32-clang++",
            "\(home)/Library/Caches/winmac-macos-arm64/target/llvm-mingw/bin/x86_64-w64-mingw32-clang++",
            "/opt/homebrew/bin/x86_64-w64-mingw32-g++",
            "/usr/local/bin/x86_64-w64-mingw32-g++",
        ]
        if !repoPath.isEmpty {
            cands.insert("\(repoPath)/target/llvm-mingw/bin/x86_64-w64-mingw32-clang++", at: 0)
        }
        return cands.first { fm.isExecutableFile(atPath: $0) }
    }

    @discardableResult
    func buildXinputProxyIfMissing(force: Bool = false) -> (Bool, String) {
        let fm = FileManager.default
        let outDll = "\(modsPath)/bin/xinput1_4.dll"
        if !force && fm.fileExists(atPath: outDll) {
            return (true, "xinput1_4.dll already present")
        }
        let repoSrcDir = repoPath.isEmpty ? "" : "\(repoPath)/presets/16gb-m5/xinput-proxy"
        let bundledSrcDir = Bundle.main.resourcePath.map { "\($0)/xinput-proxy" } ?? ""
        let srcDir = [repoSrcDir, bundledSrcDir].first {
            !$0.isEmpty
                && fm.fileExists(atPath: "\($0)/xinput_gs20_fix.cpp")
                && fm.fileExists(atPath: "\($0)/xinput1_4.def")
        }
        guard let dir = srcDir else {
            return (false, "Proxy source missing in presets/16gb-m5/xinput-proxy/ (click Update Repo or reinstall ViceMac.app)")
        }
        let cpp = "\(dir)/xinput_gs20_fix.cpp"
        let def = "\(dir)/xinput1_4.def"
        guard let cxx = findMingwCXX() else {
            return (false, "llvm-mingw not found yet — run Install ARM64 Wine (or brew install mingw-w64), then click Build xinput1_4.dll")
        }
        try? fm.createDirectory(atPath: "\(modsPath)/bin", withIntermediateDirectories: true)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: cxx)
        proc.arguments = ["-shared", "-O2", "-static-libgcc", "-static-libstdc++", cpp, def, "-o", outDll, "-Wl,--kill-at"]
        let errPipe = Pipe()
        proc.standardError = errPipe
        do { try proc.run() } catch { return (false, "Compiler failed to start: \(error.localizedDescription)") }
        proc.waitUntilExit()
        if proc.terminationStatus == 0 && fm.fileExists(atPath: outDll) {
            return (true, "Built xinput1_4.dll macOS proxy automatically")
        }
        let errTxt = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (false, "Proxy build failed: \(errTxt.prefix(120))")
    }

    func buildProxyAction() {
        isInstallingMods = true
        modProgressText = "Compiling macOS xinput1_4.dll proxy..."
        statusLine = modProgressText
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let (_, msg) = self.buildXinputProxyIfMissing(force: true)
            DispatchQueue.main.async {
                self.isInstallingMods = false
                self.modProgressText = msg
                self.statusLine = msg
                self.refreshTelemetry()
            }
        }
    }

    private func runShell(_ cmd: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", cmd]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func shortSHA256(_ path: String) -> String {
        guard let fh = FileHandle(forReadingAtPath: path) else { return "—" }
        defer { try? fh.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = fh.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().prefix(4).map { String(format: "%02x", $0) }.joined()
    }

    private func fullSHA256(_ url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = fh.readData(ofLength: 1024 * 1024)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func detectRepo() {
        let home = NSHomeDirectory()
        let fm = FileManager.default
        var candidates: [String] = []
        if let saved = defaults.string(forKey: repoPathKey) { candidates.append(saved) }
        candidates.append(contentsOf: [
            "\(home)/Dev/ViceMac",
            "\(home)/Dev/WinMac",
            "\(home)/Games/ViceMac",
            "\(home)/Documents/ViceMac",
        ])
        let appParent = ((Bundle.main.bundlePath as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent
        candidates.append(appParent)
        for c in candidates {
            if fm.fileExists(atPath: "\(c)/Cargo.toml") && fm.fileExists(atPath: "\(c)/presets/16gb-m5/launch-arm64.sh") {
                repoPath = c
                repoReady = true
                defaults.set(c, forKey: repoPathKey)
                return
            }
        }
        let standaloneLauncher = "\(home)/Games/launch_gtavi_arm64.sh"
        repoReady = fm.fileExists(atPath: standaloneLauncher)
        repoPath = ""
    }

    func detectRuntimes() {
        let home = NSHomeDirectory()
        let fm = FileManager.default
        let armCandidates = [
            "\(home)/Library/Caches/winmac-macos-arm64/target/wine-arm64/bin/wine",
            repoPath.isEmpty ? "" : "\(repoPath)/target/wine-arm64/bin/wine",
        ].filter { !$0.isEmpty }
        let cxCandidates = [
            "\(home)/Library/Caches/winmac-macos/target/wine-cx/bin/wine",
            repoPath.isEmpty ? "" : "\(repoPath)/target/wine-cx/bin/wine",
        ].filter { !$0.isEmpty }
        arm64WineReady = armCandidates.contains { fm.isExecutableFile(atPath: $0) }
        rosettaWineReady = cxCandidates.contains { fm.isExecutableFile(atPath: $0) }
        if !arm64WineReady && rosettaWineReady {
            useRosettaFallback = true
        }
    }

    private func runInTerminal(_ shellCmd: String, status: String) {
        let script = "tell application \"Terminal\" to do script \"\(shellCmd.replacingOccurrences(of: "\"", with: "\\\""))\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script, "-e", "tell application \"Terminal\" to activate"]
        try? proc.run()
        statusLine = status
    }

    func installArm64Wine() {
        if repoPath.isEmpty {
            cloneRepo()
            return
        }
        runInTerminal("cd '\(repoPath)' && ./tools/macos/setup-arm64.sh", status: "Running ARM64 Wine setup (setup-arm64.sh)...")
    }

    func installRosettaWine() {
        if repoPath.isEmpty {
            cloneRepo()
            return
        }
        runInTerminal("cd '\(repoPath)' && ./setup.sh", status: "Running Rosetta Wine setup (setup.sh)...")
    }

    func openGPTKDownload() {
        if let url = URL(string: "https://developer.apple.com/games/game-porting-toolkit/") {
            NSWorkspace.shared.open(url)
        }
    }

    private func sq(_ s: String) -> String {
        return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func parseVersion(_ raw: String) -> [Int] {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        if let dash = s.firstIndex(of: "-") { s = String(s[..<dash]) }
        return s.split(separator: ".").map { Int($0) ?? 0 }
    }

    private func isNewerVersion(_ candidate: String, than current: String) -> Bool {
        let a = parseVersion(candidate), b = parseVersion(current)
        let n = max(a.count, b.count)
        for i in 0..<n {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private func preferredInstallURL(from appURL: URL) -> URL {
        let fm = FileManager.default
        let std = appURL.standardizedFileURL
        let path = std.path
        let isTranslocated = path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
        let isTemp = path.hasPrefix(NSTemporaryDirectory()) || path.hasPrefix("/private/var/folders/")
        if std.pathExtension == "app" && !isTranslocated && !isTemp {
            return std
        }
        // Running from App Translocation, a DMG, or a temp folder: install cleanly into Applications.
        let systemApps = URL(fileURLWithPath: "/Applications")
        if fm.isWritableFile(atPath: systemApps.path) {
            return systemApps.appendingPathComponent("ViceMac.app")
        }
        let userApps = URL(fileURLWithPath: "\(NSHomeDirectory())/Applications")
        try? fm.createDirectory(at: userApps, withIntermediateDirectories: true)
        return userApps.appendingPathComponent("ViceMac.app")
    }

    private func resolveLatestReleaseFallback() -> (tag: String, zipURL: String, pageURL: String)? {
        guard let url = URL(string: "https://github.com/Dhwaj1108/ViceMac/releases/latest") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "HEAD"
        req.setValue("ViceMac-Updater/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        guard let (_, resp) = try? fetchSyncChecked(req),
              let finalURL = resp.url,
              finalURL.path.contains("/releases/tag/") else { return nil }
        let tag = finalURL.lastPathComponent
        guard !tag.isEmpty, tag != "latest" else { return nil }
        let zip = "https://github.com/Dhwaj1108/ViceMac/releases/download/\(tag)/ViceMac-macOS-arm64.zip"
        return (tag, zip, finalURL.absoluteString)
    }

    func checkForAppUpdate(silent: Bool = false) {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        if !silent {
            updateStatusText = "Checking GitHub for updates..."
            statusLine = updateStatusText
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            var found: (tag: String, zipURL: String, pageURL: String)?
            var errDetail = ""
            if let url = URL(string: "https://api.github.com/repos/Dhwaj1108/ViceMac/releases/latest") {
                var req = URLRequest(url: url, timeoutInterval: 15)
                req.setValue("ViceMac-Updater/\(self.currentVersion)", forHTTPHeaderField: "User-Agent")
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                do {
                    let (data, _) = try self.fetchSyncChecked(req)
                    if let rel = try? JSONDecoder().decode(GHRelease.self, from: data) {
                        let zip = rel.assets.first { $0.name.lowercased() == "vicemac-macos-arm64.zip" }
                            ?? rel.assets.first { $0.name.lowercased().hasSuffix(".zip") && $0.name.lowercased().contains("vicemac") }
                        let page = rel.html_url ?? "https://github.com/Dhwaj1108/ViceMac/releases/latest"
                        found = (rel.tag_name, zip?.browser_download_url ?? "", page)
                    } else {
                        errDetail = "unexpected GitHub response"
                    }
                } catch {
                    errDetail = error.localizedDescription
                }
            }
            // Fallback avoids GitHub API 60 req/hr unauthenticated rate limits.
            if found == nil || found?.zipURL.isEmpty == true {
                if let fb = self.resolveLatestReleaseFallback() {
                    found = fb
                }
            }
            DispatchQueue.main.async {
                self.isCheckingUpdate = false
                guard let rel = found else {
                    if !silent {
                        let suffix = errDetail.isEmpty ? "" : " (\(errDetail))"
                        self.updateStatusText = "Could not check GitHub right now\(suffix)"
                        self.statusLine = self.updateStatusText
                    }
                    return
                }
                self.latestReleaseTag = rel.tag
                self.latestReleasePageURL = rel.pageURL
                self.latestAppZipURL = rel.zipURL
                let newer = self.isNewerVersion(rel.tag, than: self.currentVersion) && !self.latestAppZipURL.isEmpty
                self.updateAvailable = newer
                if newer {
                    self.updateStatusText = "New update \(rel.tag) ready to install"
                    self.statusLine = self.updateStatusText
                } else if !silent {
                    self.updateStatusText = "ViceMac.app v\(self.currentVersion) is up to date"
                    self.statusLine = self.updateStatusText
                }
            }
        }
    }

    func installAppUpdateInPlace() {
        guard !isUpdatingApp else { return }
        guard !latestAppZipURL.isEmpty, let zipURL = URL(string: latestAppZipURL) else {
            if let u = URL(string: latestReleasePageURL) { NSWorkspace.shared.open(u) }
            return
        }
        let currentAppURL = Bundle.main.bundleURL.standardizedFileURL
        let destURL = preferredInstallURL(from: currentAppURL)
        let destPath = destURL.path
        let destParent = destURL.deletingLastPathComponent().path
        let userFallbackPath = "\(NSHomeDirectory())/Applications/ViceMac.app"

        isUpdatingApp = true
        updateStatusText = "Downloading ViceMac \(latestReleaseTag)..."
        statusLine = updateStatusText

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fail: (String) -> Void = { msg in
                DispatchQueue.main.async {
                    self.isUpdatingApp = false
                    self.updateStatusText = msg
                    self.statusLine = msg
                }
            }
            let setMsg: (String) -> Void = { m in
                DispatchQueue.main.async { self.updateStatusText = m; self.statusLine = m }
            }
            let fm = FileManager.default
            let tmp = fm.temporaryDirectory.appendingPathComponent("vicemac-selfupdate-\(UUID().uuidString)")
            do {
                try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            } catch {
                fail("Cannot create temp folder: \(error.localizedDescription)")
                return
            }
            let zipLocal = tmp.appendingPathComponent("ViceMac.zip")
            var req = URLRequest(url: zipURL, timeoutInterval: 120)
            req.setValue("ViceMac-Updater/\(self.currentVersion)", forHTTPHeaderField: "User-Agent")
            let data: Data
            do {
                let (fetched, _) = try self.fetchSyncChecked(req)
                data = fetched
            } catch {
                try? fm.removeItem(at: tmp)
                fail("Download failed: \(error.localizedDescription)")
                return
            }
            // Guard against HTML error pages or truncated downloads before touching the installed app.
            guard data.count > 100_000, data[data.startIndex] == 0x50, data[data.index(after: data.startIndex)] == 0x4B else {
                try? fm.removeItem(at: tmp)
                fail("Downloaded file is not a valid ViceMac zip — try Download Manually")
                return
            }
            do {
                try data.write(to: zipLocal, options: .atomic)
            } catch {
                try? fm.removeItem(at: tmp)
                fail("Could not write update zip: \(error.localizedDescription)")
                return
            }

            setMsg("Extracting & verifying \(self.latestReleaseTag)...")
            let unpack = tmp.appendingPathComponent("unpack")
            try? fm.createDirectory(at: unpack, withIntermediateDirectories: true)
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-x", "-k", zipLocal.path, unpack.path]
            try? ditto.run(); ditto.waitUntilExit()
            let newApp = unpack.appendingPathComponent("ViceMac.app")
            let newBin = newApp.appendingPathComponent("Contents/MacOS/ViceMac")
            let newPlist = newApp.appendingPathComponent("Contents/Info.plist")
            guard ditto.terminationStatus == 0,
                  fm.fileExists(atPath: newBin.path),
                  fm.fileExists(atPath: newPlist.path) else {
                try? fm.removeItem(at: tmp)
                fail("Archive missing ViceMac.app — try Download Manually")
                return
            }
            try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: newBin.path)
            let xattr = Process()
            xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            xattr.arguments = ["-cr", newApp.path]
            try? xattr.run(); xattr.waitUntilExit()

            let verify = Process()
            verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            verify.arguments = ["--verify", "--deep", "--strict", newApp.path]
            try? verify.run(); verify.waitUntilExit()
            guard verify.terminationStatus == 0 else {
                try? fm.removeItem(at: tmp)
                fail("Update signature check failed — aborted safely")
                return
            }
            let plistDict = NSDictionary(contentsOf: newPlist)
            let newVer = (plistDict?["CFBundleShortVersionString"] as? String) ?? ""
            guard !newVer.isEmpty else {
                try? fm.removeItem(at: tmp)
                fail("Update Info.plist missing version — aborted safely")
                return
            }

            let pid = ProcessInfo.processInfo.processIdentifier
            let logPath = "\(NSHomeDirectory())/Library/Logs/ViceMac-updater.log"
            let releaseURL = self.latestReleasePageURL.isEmpty ? "https://github.com/Dhwaj1108/ViceMac/releases/latest" : self.latestReleasePageURL
            // Place swap helper outside tmp so it can clean up tmp reliably after finishing.
            let scriptPath = "\(NSHomeDirectory())/Library/Caches/vicemac-swap-\(pid).sh"
            try? fm.createDirectory(atPath: "\(NSHomeDirectory())/Library/Caches", withIntermediateDirectories: true)
            try? fm.createDirectory(atPath: "\(NSHomeDirectory())/Library/Logs", withIntermediateDirectories: true)

            let swapScript = """
            #!/bin/sh
            set -u
            PID=\(pid)
            SRC=\(self.sq(newApp.path))
            DEST=\(self.sq(destPath))
            DEST_DIR=\(self.sq(destParent))
            USER_FALLBACK=\(self.sq(userFallbackPath))
            TMP_DIR=\(self.sq(tmp.path))
            LOG=\(self.sq(logPath))
            REL_URL=\(self.sq(releaseURL))
            EXPECT_VER=\(self.sq(newVer))
            SELF=\(self.sq(scriptPath))

            exec >>"$LOG" 2>&1
            echo "=== ViceMac self-update $(date) -> $EXPECT_VER ==="
            echo "SRC=$SRC DEST=$DEST"

            n=0
            while kill -0 "$PID" 2>/dev/null && [ "$n" -lt 75 ]; do
              sleep 0.2
              n=$((n + 1))
            done

            install_to() {
              _dst="$1"
              _dir="$(dirname "$_dst")"
              mkdir -p "$_dir" || return 1
              _stage="$_dir/.ViceMac-updating-$$.app"
              _bak="$_dir/.ViceMac-backup-$$.app"
              rm -rf "$_stage" "$_bak" 2>/dev/null || true
              # Use ditto so copying works across filesystems (e.g. /tmp -> /Applications or external volume).
              if ! /usr/bin/ditto "$SRC" "$_stage"; then
                rm -rf "$_stage" 2>/dev/null || true
                return 1
              fi
              chmod +x "$_stage/Contents/MacOS/ViceMac" 2>/dev/null || true
              /usr/bin/xattr -cr "$_stage" 2>/dev/null || true
              if [ -e "$_dst" ]; then
                if ! mv "$_dst" "$_bak"; then
                  rm -rf "$_stage" 2>/dev/null || true
                  return 1
                fi
              fi
              if ! mv "$_stage" "$_dst"; then
                [ -e "$_bak" ] && mv "$_bak" "$_dst" 2>/dev/null || true
                rm -rf "$_stage" 2>/dev/null || true
                return 1
              fi
              rm -rf "$_bak" 2>/dev/null || true
              /usr/bin/xattr -dr com.apple.quarantine "$_dst" 2>/dev/null || true
              return 0
            }

            FINAL=""
            if install_to "$DEST"; then
              FINAL="$DEST"
            else
              echo "Direct install to $DEST failed; requesting admin privileges..."
              _q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
              _cmd="mkdir -p $(_q "$DEST_DIR") && rm -rf $(_q "$DEST_DIR/.ViceMac-new.app") $(_q "$DEST_DIR/.ViceMac-old.app") && /usr/bin/ditto $(_q "$SRC") $(_q "$DEST_DIR/.ViceMac-new.app") && chmod +x $(_q "$DEST_DIR/.ViceMac-new.app/Contents/MacOS/ViceMac") && ([ ! -e $(_q "$DEST") ] || mv $(_q "$DEST") $(_q "$DEST_DIR/.ViceMac-old.app")) && mv $(_q "$DEST_DIR/.ViceMac-new.app") $(_q "$DEST") && rm -rf $(_q "$DEST_DIR/.ViceMac-old.app") && /usr/bin/xattr -cr $(_q "$DEST")"
              _osa_cmd="$(printf '%s' "$_cmd" | sed 's/\\\\/\\\\\\\\/g; s/"/\\\\"/g')"
              if /usr/bin/osascript -e "do shell script \\"$_osa_cmd\\" with administrator privileges"; then
                FINAL="$DEST"
              elif install_to "$USER_FALLBACK"; then
                echo "Fell back to $USER_FALLBACK"
                FINAL="$USER_FALLBACK"
              fi
            fi

            if [ -n "$FINAL" ]; then
              GOT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$FINAL/Contents/Info.plist" 2>/dev/null || true)"
              echo "Installed $FINAL version=$GOT (expected $EXPECT_VER)"
              if [ "$GOT" = "$EXPECT_VER" ]; then
                rm -rf "$TMP_DIR" "$SELF"
                /usr/bin/open -n "$FINAL"
                exit 0
              fi
            fi

            echo "Update failed — alerting user."
            /usr/bin/osascript -e "display alert \\"ViceMac Update Failed\\" message \\"Could not replace ViceMac.app automatically (check permissions in System Settings -> Privacy & Security -> App Management). Log: $LOG\\" as critical" 2>/dev/null || true
            /usr/bin/open "$REL_URL" 2>/dev/null || true
            rm -rf "$TMP_DIR" "$SELF"
            exit 1
            """
            do {
                try swapScript.write(toFile: scriptPath, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)
            } catch {
                try? fm.removeItem(at: tmp)
                fail("Could not prepare installer: \(error.localizedDescription)")
                return
            }

            let targetNote = (destPath == currentAppURL.path) ? "" : " to \(destURL.deletingLastPathComponent().lastPathComponent)"
            setMsg("Installing \(self.latestReleaseTag)\(targetNote) & restarting...")
            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/sh")
            helper.arguments = [scriptPath]
            do {
                try helper.run()
            } catch {
                try? fm.removeItem(at: tmp)
                try? fm.removeItem(atPath: scriptPath)
                fail("Could not start updater: \(error.localizedDescription)")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    func cloneRepo() {
        let dest = "\(NSHomeDirectory())/Dev/ViceMac"
        let cmd = "mkdir -p ~/Dev && git clone https://github.com/Dhwaj1108/ViceMac.git '\(dest)' && echo 'Done! Next run: ./presets/16gb-m5/launch-arm64.sh'"
        let script = "tell application \"Terminal\" to do script \"\(cmd.replacingOccurrences(of: "\"", with: "\\\""))\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script, "-e", "tell application \"Terminal\" to activate"]
        try? proc.run()
        statusLine = "Cloning ViceMac into ~/Dev/ViceMac..."
    }

    func scanForGame() {
        guard !isScanningGame else { return }
        isScanningGame = true
        statusLine = "Scanning folders for game executable..."
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let home = NSHomeDirectory()
            var roots = [
                URL(fileURLWithPath: "\(home)/Games"),
                URL(fileURLWithPath: "\(home)/Downloads"),
                URL(fileURLWithPath: "\(home)/Desktop"),
                URL(fileURLWithPath: "\(home)/Documents"),
            ]
            if let vols = try? fm.contentsOfDirectory(atPath: "/Volumes") {
                for v in vols where !v.hasPrefix(".") && v != "Macintosh HD" {
                    roots.append(URL(fileURLWithPath: "/Volumes/\(v)"))
                }
            }
            let skipNames: Set<String> = [
                ".git", "node_modules", "target", "DerivedData", "Library",
                "Caches", ".Trash", "Movies", "Music", "Pictures", "Applications",
            ]
            var bestExe: String?
            var bestScore = -1

            func visit(_ dir: URL, depth: Int) {
                if depth > 3 { return }
                guard let items = try? fm.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey],
                    options: [.skipsHiddenFiles]
                ) else { return }
                for item in items {
                    let name = item.lastPathComponent
                    if skipNames.contains(name) { continue }
                    guard let vals = try? item.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]) else { continue }
                    if vals.isSymbolicLink == true { continue }
                    if vals.isRegularFile == true {
                        let lower = name.lowercased()
                        if lower == "game_scarlett_master.exe" || (lower.hasPrefix("game_scarlett") && lower.hasSuffix(".exe")) {
                            let shaders = fm.fileExists(atPath: item.deletingLastPathComponent().appendingPathComponent("shaders.rpf").path)
                            let score = (lower == "game_scarlett_master.exe" ? 10 : 5) + (shaders ? 20 : 0)
                            if score > bestScore {
                                bestScore = score
                                bestExe = item.path
                            }
                        }
                    } else if vals.isDirectory == true && bestScore < 30 {
                        visit(item, depth: depth + 1)
                    }
                }
            }

            for root in roots where fm.fileExists(atPath: root.path) {
                if bestScore >= 30 { break }
                visit(root, depth: 0)
            }

            DispatchQueue.main.async {
                self.isScanningGame = false
                if let exe = bestExe {
                    self.setGameExe(exe)
                    self.statusLine = "Found \((exe as NSString).lastPathComponent) automatically"
                } else {
                    self.statusLine = "Game exe not found — click Browse…"
                }
            }
        }
    }

    private func setGameExe(_ path: String) {
        gameExePath = path
        let dir = (path as NSString).deletingLastPathComponent
        hasShadersRpf = FileManager.default.fileExists(atPath: "\(dir)/shaders.rpf")
        defaults.set(path, forKey: gameExeKey)
    }

    func browseForGame() {
        let panel = NSOpenPanel()
        panel.title = "Select game folder or game_scarlett_master.exe"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue {
                let candidate = url.appendingPathComponent("game_scarlett_master.exe").path
                if FileManager.default.fileExists(atPath: candidate) {
                    setGameExe(candidate)
                    statusLine = "Selected game folder"
                } else if let found = try? FileManager.default.contentsOfDirectory(atPath: url.path)
                    .first(where: { $0.lowercased().hasSuffix(".exe") && $0.lowercased().contains("scarlett") }) {
                    setGameExe(url.appendingPathComponent(found).path)
                    statusLine = "Selected \(found)"
                } else {
                    statusLine = "No game_scarlett*.exe found in that folder"
                }
            } else if url.pathExtension.lowercased() == "exe" {
                setGameExe(url.path)
                statusLine = "Selected \(url.lastPathComponent)"
            } else {
                statusLine = "Please select a folder or .exe file"
            }
        }
    }

    func refreshTelemetry() {
        detectRepo()
        detectRuntimes()
        detectPrerequisites()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            var snap = TelemetrySnapshot()
            let cpu = self.runShell("sysctl -n machdep.cpu.brand_string")
            snap.chip = cpu.isEmpty ? "Apple Silicon" : cpu
            let modelName = self.runShell("system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/ {print $2; exit}'")
            let memBytes = ProcessInfo.processInfo.physicalMemory
            let memGB = Int(Double(memBytes) / 1_073_741_824.0)
            snap.ramGB = "\(memGB) GB"
            let profileText: String
            if snap.chip.contains("M1") || snap.chip.contains("M2") {
                profileText = "M1/M2 Smooth (50% • Draw 0.50 • MIP Drop 1 • 60 cap)"
            } else if modelName.contains("Air") && memGB <= 18 {
                profileText = "MacBook Air Cool Sustained (50% • Draw 0.55 • 60 cap)"
            } else if memGB >= 24 {
                profileText = "24+ GB High Headroom (9.0 GB budget)"
            } else {
                profileText = "Active-Cooled 16 GB (54% • Draw 0.65 • Full Mips)"
            }
            let swapOut = self.runShell("sysctl -n vm.swapusage | awk '{for(i=1;i<=NF;i++) if($i==\"used\") print $(i+2)}'")
            snap.swapMiB = swapOut.isEmpty ? "0 MiB" : swapOut
            switch ProcessInfo.processInfo.thermalState {
            case .nominal: snap.thermal = "Nominal (0)"
            case .fair: snap.thermal = "Moderate (1)"
            case .serious: snap.thermal = "Heavy (2)"
            case .critical: snap.thermal = "Critical (3)"
            @unknown default: snap.thermal = "Unknown"
            }
            if !self.repoPath.isEmpty {
                let head = self.runShell("git -C '\(self.repoPath)' rev-parse --short HEAD 2>/dev/null")
                snap.repoCommit = head.isEmpty ? "—" : head
                let log = self.runShell("ls -t '\(self.repoPath)/bench-logs'/gtavi-arm64-*.log 2>/dev/null | grep -v watchdog | head -n 1")
                snap.latestLogPath = log
                if !log.isEmpty {
                    let fps = self.runShell("perl -pe 's/\\e\\[[0-9;]*m//g' '\(log)' | sed -n 's/.*metal frame summary.* fps=\\([0-9.]*\\).*/\\1/p' | tail -n 1")
                    snap.latestFPS = fps.isEmpty ? "—" : "\(fps) base"
                }
            }

            let iniPath = "\(self.modsPath)/mods/ViceHook.ini"
            if let ini = try? String(contentsOfFile: iniPath, encoding: .utf8) {
                snap.storageHookSafe = ini.contains("storage_hook=0") || ini.contains("storage_hook = 0")
            }
            let verPath = "\(self.modsPath)/mods/Kerosene/version.txt"
            if let ver = try? String(contentsOfFile: verPath, encoding: .utf8) {
                let clean = ver.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { snap.keroseneVersion = clean }
            }

            let expected = [
                ("xinput1_4", "Mod Proxy (xinput1_4.dll)", "\(self.modsPath)/bin/xinput1_4.dll"),
                ("vicehook", "ViceHook.dll", "\(self.modsPath)/mods/ViceHook.dll"),
                ("kerosene", "Kerosene.asi", "\(self.modsPath)/mods/Kerosene.asi"),
            ]
            snap.mods = expected.map { id, name, p in
                let ok = FileManager.default.fileExists(atPath: p)
                return ModEntry(id: id, name: name, path: p, present: ok, shaShort: ok ? self.shortSHA256(p) : "missing")
            }
            snap.allModsReady = snap.mods.allSatisfy(\.present) && snap.storageHookSafe
            DispatchQueue.main.async {
                self.telemetry = snap
                self.autoProfileLabel = profileText
            }
        }
    }

    func fixViceHookIni() {
        let iniPath = "\(modsPath)/mods/ViceHook.ini"
        let dir = (iniPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var text = (try? String(contentsOfFile: iniPath, encoding: .utf8)) ?? ""
        if text.contains("storage_hook") {
            text = text.replacingOccurrences(of: #"storage_hook\s*=\s*\d+"#, with: "storage_hook=0", options: .regularExpression)
        } else {
            text += (text.isEmpty ? "" : "\n") + "[textures]\nstorage_hook=0\n"
        }
        try? text.write(toFile: iniPath, atomically: true, encoding: .utf8)
        statusLine = "Updated ViceHook.ini -> storage_hook=0"
        refreshTelemetry()
    }

    // One-click official Kerosene + ViceHook installer (downloads directly from ACDevkit/Kerosene, verifies SHA-256).
    func installOfficialMods() {
        guard !isInstallingMods else { return }
        isInstallingMods = true
        modProgressText = "Checking latest official Kerosene release..."
        statusLine = modProgressText

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let setMsg: (String) -> Void = { msg in
                DispatchQueue.main.async { self.modProgressText = msg; self.statusLine = msg }
            }
            let finish: (String) -> Void = { msg in
                DispatchQueue.main.async {
                    self.isInstallingMods = false
                    self.modProgressText = msg
                    self.statusLine = msg
                    self.refreshTelemetry()
                }
            }

            let apis = [
                "https://api.github.com/repos/ACDevkit/Kerosene/releases?per_page=10",
                "https://git.kerosene.gg/api/v1/repos/ACDevKit/Kerosene/releases?limit=10",
            ]
            var zipAsset: GHAsset?
            var sumsAsset: GHAsset?
            var tag = ""
            for api in apis {
                guard let url = URL(string: api) else { continue }
                var req = URLRequest(url: url, timeoutInterval: 20)
                req.setValue("ViceMac-ModInstaller", forHTTPHeaderField: "User-Agent")
                guard let data = try? self.fetchSync(req),
                      let releases = try? JSONDecoder().decode([GHRelease].self, from: data) else { continue }
                for rel in releases {
                    let z = rel.assets.first { $0.name.lowercased().hasSuffix("victory-darner.zip") }
                    let s = rel.assets.first { $0.name.lowercased().contains("sha256sums") }
                    if let z = z, let s = s {
                        zipAsset = z; sumsAsset = s; tag = rel.tag_name; break
                    }
                }
                if zipAsset != nil { break }
            }

            guard let zAsset = zipAsset, let sAsset = sumsAsset,
                  let zURL = URL(string: zAsset.browser_download_url),
                  let sURL = URL(string: sAsset.browser_download_url) else {
                finish("Could not reach official Kerosene releases — check internet or use Import Zip")
                return
            }

            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vicemac-mods-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: tmp) }
            try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

            setMsg("Downloading \(zAsset.name)...")
            let zipLocal = tmp.appendingPathComponent(zAsset.name)
            guard let zipData = try? self.fetchSync(URLRequest(url: zURL, timeoutInterval: 120)),
                  let sumsData = try? self.fetchSync(URLRequest(url: sURL, timeoutInterval: 20)),
                  (try? zipData.write(to: zipLocal)) != nil else {
                finish("Download failed — try again or open kerosene.gg/download")
                return
            }

            setMsg("Verifying official SHA-256 checksum...")
            let sumsText = String(data: sumsData, encoding: .utf8) ?? ""
            var expectedHash: String?
            for line in sumsText.split(whereSeparator: \.isNewline) {
                let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                if parts.count >= 2 && parts.last!.hasSuffix(zAsset.name) {
                    expectedHash = String(parts[0]).lowercased()
                }
            }
            guard let want = expectedHash, let got = self.fullSHA256(zipLocal), got == want else {
                finish("SHA-256 checksum mismatch — install aborted for safety")
                return
            }

            setMsg("Unpacking Kerosene \(tag) into ~/Games/GTAVI_Mods...")
            let unpack = tmp.appendingPathComponent("unpack")
            try? FileManager.default.createDirectory(at: unpack, withIntermediateDirectories: true)
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            unzip.arguments = ["-o", "-q", zipLocal.path, "-d", unpack.path]
            try? unzip.run(); unzip.waitUntilExit()
            guard unzip.terminationStatus == 0 else {
                finish("Failed to unzip \(zAsset.name)")
                return
            }

            self.installFromExtractedFolder(unpack)
            // Always record installed Kerosene version tag (zip omits version.txt).
            let verDir = "\(self.modsPath)/mods/Kerosene"
            try? FileManager.default.createDirectory(atPath: verDir, withIntermediateDirectories: true)
            try? tag.write(toFile: "\(verDir)/version.txt", atomically: true, encoding: .utf8)

            // Automatically compile xinput1_4.dll macOS fiber-fix proxy from ViceMac's own source if missing.
            setMsg("Building macOS xinput1_4.dll proxy...")
            let (proxyOk, proxyMsg) = self.buildXinputProxyIfMissing(force: false)
            DispatchQueue.main.async { self.fixViceHookIni() }
            if proxyOk {
                finish("Installed Kerosene \(tag) + ViceHook + xinput1_4.dll (all ready!)")
            } else {
                finish("Installed Kerosene \(tag) (SHA-256 ok, storage_hook=0) • \(proxyMsg)")
            }
        }
    }

    private func fetchSyncChecked(_ req: URLRequest) throws -> (Data, HTTPURLResponse) {
        let sem = DispatchSemaphore(value: 0)
        var outData: Data?
        var outResp: HTTPURLResponse?
        var outErr: Error?
        URLSession.shared.dataTask(with: req) { d, r, e in
            outData = d; outResp = r as? HTTPURLResponse; outErr = e; sem.signal()
        }.resume()
        sem.wait()
        if let e = outErr { throw e }
        guard let resp = outResp else {
            throw NSError(domain: "ViceMacUpdater", code: -1, userInfo: [NSLocalizedDescriptionKey: "no HTTP response"])
        }
        guard (200...299).contains(resp.statusCode) else {
            throw NSError(domain: "ViceMacUpdater", code: resp.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(resp.statusCode)"])
        }
        return (outData ?? Data(), resp)
    }

    private func fetchSync(_ req: URLRequest) throws -> Data {
        let (data, _) = try fetchSyncChecked(req)
        return data
    }

    private func installFromExtractedFolder(_ root: URL) {
        let fm = FileManager.default
        let dstBin = "\(modsPath)/bin"
        let dstMods = "\(modsPath)/mods"
        try? fm.createDirectory(atPath: dstBin, withIntermediateDirectories: true)
        try? fm.createDirectory(atPath: dstMods, withIntermediateDirectories: true)

        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey]) else { return }
        while let obj = en.nextObject() as? URL {
            let name = obj.lastPathComponent
            let lower = name.lowercased()
            if lower == "kerosene.asi" || lower == "vicehook.dll" {
                let dst = URL(fileURLWithPath: "\(dstMods)/\(name)")
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: obj, to: dst)
            } else if lower == "xinput1_4.dll" {
                let dst = URL(fileURLWithPath: "\(dstBin)/xinput1_4.dll")
                try? fm.removeItem(at: dst)
                try? fm.copyItem(at: obj, to: dst)
            } else if name == "Kerosene" {
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: obj.path, isDirectory: &isDir), isDir.boolValue {
                    copyDirectoryPreservingIni(from: obj, to: URL(fileURLWithPath: "\(dstMods)/Kerosene"))
                    en.skipDescendants()
                }
            }
        }
    }

    private func copyDirectoryPreservingIni(from src: URL, to dst: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: dst, withIntermediateDirectories: true)
        guard let items = try? fm.contentsOfDirectory(at: src, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for item in items {
            let target = dst.appendingPathComponent(item.lastPathComponent)
            var isDir: ObjCBool = false
            fm.fileExists(atPath: item.path, isDirectory: &isDir)
            if isDir.boolValue {
                copyDirectoryPreservingIni(from: item, to: target)
            } else {
                // Keep existing user .ini settings/saved cars/outfits on update.
                if item.pathExtension.lowercased() == "ini" && fm.fileExists(atPath: target.path) { continue }
                try? fm.removeItem(at: target)
                try? fm.copyItem(at: item, to: target)
            }
        }
    }

    func importModArchiveOrFolder() {
        let panel = NSOpenPanel()
        panel.title = "Select Kerosene / ViceHook .zip or folder"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.zip, .folder]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        isInstallingMods = true
        modProgressText = "Importing \(url.lastPathComponent)..."
        statusLine = modProgressText
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue {
                self.installFromExtractedFolder(url)
            } else {
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vicemac-import-\(UUID().uuidString)")
                defer { try? FileManager.default.removeItem(at: tmp) }
                try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
                let uz = Process()
                uz.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
                uz.arguments = ["-o", "-q", url.path, "-d", tmp.path]
                try? uz.run(); uz.waitUntilExit()
                self.installFromExtractedFolder(tmp)
            }
            DispatchQueue.main.async {
                self.fixViceHookIni()
                self.isInstallingMods = false
                self.modProgressText = "Imported mods & applied storage_hook=0"
                self.statusLine = self.modProgressText
                self.refreshTelemetry()
            }
        }
    }

    func setSkipMemoryWarning(_ skip: Bool) {
        skipMemoryWarning = skip
        defaults.set(skip, forKey: skipMemWarnKey)
    }

    private func estimatedGameMemoryGB(for preset: LaunchPreset) -> Double {
        let fgExtra = preset.fgFlag == "--no-fg" ? 0.0 : 0.3
        let draw = Double(preset.drawScale) ?? 0.65
        let drawExtra = max(-0.2, min(0.6, (draw - 0.5) * 0.8))
        return 12.4 + fgExtra + drawExtra
    }

    private func detectMemoryWarning() -> MemoryWarningState? {
        guard !skipMemoryWarning else { return nil }
        let macGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        guard macGB > 0 else { return nil }

        let psOut = runShell("ps -axo pid=,ppid=,rss=")
        var children: [Int32: [Int32]] = [:]
        var rssKB: [Int32: Double] = [:]
        for line in psOut.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 3,
                  let pid = Int32(parts[0]),
                  let ppid = Int32(parts[1]),
                  let kb = Double(parts[2]) else { continue }
            rssKB[pid] = kb
            children[ppid, default: []].append(pid)
        }
        func subtreeRSS(_ root: Int32) -> Double {
            var total = 0.0
            var stack: [Int32] = [root]
            var seen: Set<Int32> = [root]
            while let p = stack.popLast() {
                total += rssKB[p] ?? 0
                for c in children[p] ?? [] where !seen.contains(c) {
                    seen.insert(c)
                    stack.append(c)
                }
            }
            return total
        }

        let selfID = Bundle.main.bundleIdentifier ?? "dev.vicemac.launcher"
        let excludedIDs: Set<String> = [
            selfID,
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.systemuiserver",
            "com.apple.controlcenter",
            "com.apple.notificationcenterui",
            "com.apple.Spotlight",
            "com.apple.loginwindow",
            "com.apple.Terminal",
        ]
        var heavy: [HeavyApp] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
            let bid = app.bundleIdentifier ?? ""
            if excludedIDs.contains(bid) { continue }
            let name = app.bundleURL?.deletingPathExtension().lastPathComponent
                ?? app.localizedName
                ?? "App"
            if name.hasPrefix("ViceMac") { continue }
            let gb = subtreeRSS(app.processIdentifier) / (1024.0 * 1024.0)
            if gb >= 0.25 {
                heavy.append(HeavyApp(id: "\(app.processIdentifier)", name: name, bundleID: bid, gb: (gb * 10).rounded() / 10, app: app))
            }
        }
        heavy.sort { $0.gb > $1.gb }
        let top = Array(heavy.prefix(6))
        let totalAppsGB = top.reduce(0) { $0 + $1.gb }
        let gameGB = estimatedGameMemoryGB(for: selectedPreset)
        let macOSBaseGB = min(2.6, macGB * 0.14)
        // Only interrupt when quitting open apps frees >= 1.5 GB AND the game wouldn't fit comfortably beside them.
        guard totalAppsGB >= 1.5, gameGB + macOSBaseGB + totalAppsGB > macGB else { return nil }
        return MemoryWarningState(
            macGB: macGB,
            gameGB: (gameGB * 10).rounded() / 10,
            macOSBaseGB: (macOSBaseGB * 10).rounded() / 10,
            apps: top,
            selectedIDs: Set(top.map(\.id))
        )
    }

    func launchGame() {
        if gameExePath.isEmpty || !FileManager.default.fileExists(atPath: gameExePath) {
            statusLine = "Select your game executable first"
            browseForGame()
            return
        }
        guard repoReady else {
            statusLine = "Clone ViceMac repo first (click Setup Repo)"
            return
        }
        let rosettaScript = "\(repoPath)/presets/16gb-m5/launch-16gb.sh"
        if useRosettaFallback && FileManager.default.fileExists(atPath: rosettaScript) && !rosettaWineReady {
            statusLine = "Rosetta Wine not found — click Setup Rosetta first"
            return
        }
        if !useRosettaFallback && !arm64WineReady {
            statusLine = "ARM64 Wine not installed — click Install ARM64 Wine (or switch to Rosetta fallback)"
            return
        }
        let shouldUseMods = useMods && telemetry.mods.allSatisfy(\.present)
        if !useRosettaFallback && useMods && !shouldUseMods {
            // Try compiling xinput1_4.dll automatically if Kerosene + ViceHook are present.
            let othersReady = telemetry.mods.filter { $0.id != "xinput1_4" }.allSatisfy(\.present)
            if othersReady {
                let (ok, msg) = buildXinputProxyIfMissing(force: false)
                refreshTelemetry()
                if !ok {
                    activeTab = "Mods"
                    statusLine = msg
                    return
                }
            } else {
                activeTab = "Mods"
                statusLine = "Mods missing — click Install Official Kerosene first, or toggle Load Mods off"
                return
            }
        }
        if !hasShadersRpf {
            statusLine = "Warning: shaders.rpf not found beside exe — verifying launch anyway"
        }
        if let warn = detectMemoryWarning() {
            memoryWarning = warn
            statusLine = "Memory tight — review open apps before launching"
            return
        }
        performLaunch()
    }

    func quitSelectedAppsAndLaunch() {
        guard var warn = memoryWarning, !warn.quitting else { return }
        let chosen = warn.apps.filter { warn.selectedIDs.contains($0.id) }
        guard !chosen.isEmpty else {
            memoryWarning = nil
            performLaunch()
            return
        }
        warn.quitting = true
        warn.stillOpen = []
        memoryWarning = warn
        for item in chosen {
            item.app.terminate()
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var remaining: [String] = []
            for _ in 0..<60 {
                let alive = chosen.filter { !$0.app.isTerminated }
                if alive.isEmpty { remaining = []; break }
                remaining = alive.map(\.name)
                Thread.sleep(forTimeInterval: 0.2)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                if remaining.isEmpty {
                    self.memoryWarning = nil
                    self.performLaunch()
                } else {
                    self.memoryWarning?.quitting = false
                    self.memoryWarning?.stillOpen = remaining
                }
            }
        }
    }

    func performLaunch() {
        guard repoReady else {
            statusLine = "Clone ViceMac repo first (click Setup Repo)"
            return
        }
        let rosettaScript = "\(repoPath)/presets/16gb-m5/launch-16gb.sh"
        if useRosettaFallback && FileManager.default.fileExists(atPath: rosettaScript) {
            if !rosettaWineReady {
                statusLine = "Rosetta Wine not found — click Setup Rosetta first"
                return
            }
            let p = selectedPreset
            let shouldUseMods = useMods && telemetry.mods.allSatisfy(\.present)
            // Guard against older repo checkouts whose launch-16gb.sh predates --no-mods / --mods / --fg2.
            let rosettaSrc = (try? String(contentsOfFile: rosettaScript, encoding: .utf8)) ?? ""
            var args = [rosettaScript]
            var outdatedNote = ""
            if rosettaSrc.contains("--no-mods") {
                args.append(shouldUseMods ? "--mods" : "--no-mods")
            } else {
                outdatedNote = " (tip: click Update Repo for latest flags)"
            }
            if rosettaSrc.contains(p.fgFlag) { args.append(p.fgFlag) }
            if skipIntro && rosettaSrc.contains("--skip-intro") { args.append("--skip-intro") }
            var envParts = [
                "WINMAC_GAME_EXE='\(gameExePath)'",
                "WINMAC_MODS_DIR='\(modsPath)'",
                "WINMAC_AMBIENT_FLOOR='\(p.shadowLift)'",
            ]
            if !p.drawScale.isEmpty { envParts.append("WINMAC_DRAW_SCALE='\(p.drawScale)'") }
            if !p.upscaler.isEmpty { envParts.append("WINMAC_UPSCALER_MODE='\(p.upscaler)'") }
            if !p.mipDrop.isEmpty { envParts.append("WINMAC_METAL_TEX_MIP_DROP='\(p.mipDrop)'") }
            if !p.console.isEmpty { envParts.append("WINMAC_CONSOLE='\(p.console)'") }
            if !p.output.isEmpty { envParts.append("WINMAC_OUTPUT='\(p.output)'") }
            if !p.upscalerBackend.isEmpty { envParts.append("WINMAC_UPSCALER='\(p.upscalerBackend)'") }
            if let mingw = findMingwDir() { envParts.append("WINMAC_LLVM_MINGW='\(mingw)'") }
            runInTerminal("\(envParts.joined(separator: " ")) \(args.map { "'\($0)'" }.joined(separator: " "))",
                          status: "Launching \(p.title) via Rosetta fallback (first launch warms shaders)\(outdatedNote)...")
            return
        }
        if !arm64WineReady {
            statusLine = "ARM64 Wine not installed — click Install ARM64 Wine (or switch to Rosetta fallback)"
            return
        }
        let p = selectedPreset
        let shouldUseMods = useMods && (telemetry.mods.allSatisfy(\.present) || FileManager.default.fileExists(atPath: "\(modsPath)/bin/xinput1_4.dll"))
        if useMods && !shouldUseMods {
            activeTab = "Mods"
            statusLine = "Mods missing — click Install Official Kerosene first, or toggle Load Mods off"
            return
        }
        var args = [launcherPath, shouldUseMods ? "--mods" : "--no-mods", p.fgFlag]
        if skipIntro { args.append("--skip-intro") }
        var envParts = [
            "WINMAC_GAME_DIR='\(gameDirPath)'",
            "WINMAC_GAME_EXE='\(gameExePath)'",
            "WINMAC_MODS_DIR='\(modsPath)'",
            "WINMAC_AMBIENT_FLOOR='\(p.shadowLift)'",
        ]
        if !p.upscaler.isEmpty { envParts.append("WINMAC_UPSCALER_MODE='\(p.upscaler)'") }
        if !p.mipDrop.isEmpty { envParts.append("WINMAC_METAL_TEX_MIP_DROP='\(p.mipDrop)'") }
        if !p.drawScale.isEmpty { envParts.append("WINMAC_DRAW_SCALE='\(p.drawScale)'") }
        if !p.console.isEmpty { envParts.append("WINMAC_CONSOLE='\(p.console)'") }
        if !p.output.isEmpty { envParts.append("WINMAC_OUTPUT='\(p.output)'") }
        if !p.upscalerBackend.isEmpty { envParts.append("WINMAC_UPSCALER='\(p.upscalerBackend)'") }
        if let mingw = findMingwDir() { envParts.append("WINMAC_LLVM_MINGW='\(mingw)'") }
        if !repoPath.isEmpty { envParts.insert("WINMAC_REPO='\(repoPath)'", at: 0) }
        let shellCmd = "\(envParts.joined(separator: " ")) \(args.map { "'\($0)'" }.joined(separator: " "))"
        let script = "tell application \"Terminal\" to do script \"\(shellCmd.replacingOccurrences(of: "\"", with: "\\\""))\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script, "-e", "tell application \"Terminal\" to activate"]
        try? proc.run()
        statusLine = "Launching \(p.title) (\(p.badge)) — first launch warms shaders (2–6 min)..."
    }

    func runUpdate() {
        guard !repoPath.isEmpty else { cloneRepo(); return }
        let script = "tell application \"Terminal\" to do script \"'\(repoPath)/presets/16gb-m5/update.sh'\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script, "-e", "tell application \"Terminal\" to activate"]
        try? proc.run()
        statusLine = "Running cache-preserving update.sh..."
    }

    func createBugReport() {
        guard !repoPath.isEmpty else { statusLine = "ViceMac repo not found"; return }
        statusLine = "Packing anonymized bug report..."
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let out = self.runShell("'\(self.repoPath)/presets/16gb-m5/bug-report.sh'")
            DispatchQueue.main.async {
                self.statusLine = out.isEmpty ? "Bug report failed" : "Saved bug report to Desktop"
                NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/Desktop"))
            }
        }
    }

    func openLatestLog() {
        guard !telemetry.latestLogPath.isEmpty else { statusLine = "No logs yet"; return }
        NSWorkspace.shared.open(URL(fileURLWithPath: telemetry.latestLogPath))
    }

    func openSettingsIni() {
        NSWorkspace.shared.open(URL(fileURLWithPath: settingsPath))
    }

    func openModsFolder() {
        try? FileManager.default.createDirectory(atPath: modsPath, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: modsPath))
    }

    func openRepo() {
        if let url = URL(string: "https://github.com/Dhwaj1108/ViceMac") {
            NSWorkspace.shared.open(url)
        }
    }

    func openKeroseneSite() {
        if let url = URL(string: "https://kerosene.gg/download/") {
            NSWorkspace.shared.open(url)
        }
    }

    var paletteCommands: [PaletteCommand] {
        var list = allPresets.map { preset in
            PaletteCommand(id: "preset-\(preset.id)", title: "Preset: \(preset.title)", subtitle: preset.subtitle, symbol: "gauge.with.dots.needle.67percent") {
                self.selectedPreset = preset
                self.statusLine = "Selected \(preset.title)"
            }
        }
        list.append(contentsOf: [
            PaletteCommand(id: "launch", title: "Launch ViceMac", subtitle: "Start game with current preset & auto-detected exe", symbol: "play.fill") { self.launchGame() },
            PaletteCommand(id: "scan-game", title: "Rescan Game Files", subtitle: "Auto-find game_scarlett_master.exe & shaders.rpf", symbol: "sparkle.magnifyingglass") { self.scanForGame() },
            PaletteCommand(id: "browse-game", title: "Browse Game Folder / .exe…", subtitle: "Manually pick game_scarlett_master.exe", symbol: "folder") { self.browseForGame() },
            PaletteCommand(id: "install-mods", title: "Install / Update Kerosene + ViceHook", subtitle: "1-click official release with SHA-256 verification", symbol: "arrow.down.circle.fill") { self.activeTab = "Mods"; self.installOfficialMods() },
            PaletteCommand(id: "import-mods", title: "Import Mod Zip / Folder…", subtitle: "Offline install into ~/Games/GTAVI_Mods", symbol: "square.and.arrow.down") { self.importModArchiveOrFolder() },
            PaletteCommand(id: "install-arm64", title: "Install ARM64 Wine (setup-arm64.sh)", subtitle: "Guided 1-click setup for GPTK 4.0 beta 4 + Native ARM64 Wine", symbol: "cpu.fill") { self.installArm64Wine() },
            PaletteCommand(id: "check-update", title: "Check for ViceMac.app Update", subtitle: "Checks GitHub Releases and updates in-place", symbol: "arrow.down.app.fill") { self.checkForAppUpdate(silent: false) },
            PaletteCommand(id: "update", title: "Update ViceMac Engine Repo", subtitle: "Git pull + preserve saves/shaders", symbol: "arrow.triangle.2.circlepath") { self.runUpdate() },
            PaletteCommand(id: "bug", title: "Export Bug Report (.zip)", subtitle: "Anonymized latest log + M5 specs to Desktop", symbol: "ladybug.fill") { self.createBugReport() },
            PaletteCommand(id: "log", title: "Open Latest Session Log", subtitle: "Inspect latest benchmark log", symbol: "doc.text.magnifyingglass") { self.openLatestLog() },
            PaletteCommand(id: "ini", title: "Open settings.ini", subtitle: "Edit saved F10 menu values", symbol: "slider.horizontal.3") { self.openSettingsIni() },
            PaletteCommand(id: "mods-toggle", title: useMods ? "Disable Mods" : "Enable Mods", subtitle: "Toggle ViceHook / Kerosene on launch", symbol: "puzzlepiece.extension") { self.useMods.toggle() },
            PaletteCommand(id: "fix-vh", title: "Fix ViceHook.ini (storage_hook=0)", subtitle: "Prevents ARM64EC OpenFile detour crash", symbol: "checkmark.shield") { self.fixViceHookIni() },
            PaletteCommand(id: "refresh", title: "Refresh Telemetry", subtitle: "Re-read swap, thermal, commit, and mod hashes", symbol: "arrow.clockwise") { self.refreshTelemetry() },
        ])
        for t in ViceTheme.allCases {
            list.append(PaletteCommand(id: "theme-\(t.rawValue)", title: "Theme: \(t.rawValue)", subtitle: "Switch launcher colors", symbol: "paintpalette") { self.theme = t })
        }
        return list
    }
}

struct ContentView: View {
    @StateObject private var state = LauncherState()

    var filteredCommands: [PaletteCommand] {
        let q = state.paletteQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return state.paletteCommands }
        return state.paletteCommands.filter { $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q) }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [state.theme.bgTop, state.theme.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                if state.updateAvailable {
                    updateBanner
                }
                Divider().overlay(Color.white.opacity(0.08))
                HStack(spacing: 0) {
                    sidebar
                    Divider().overlay(Color.white.opacity(0.08))
                    mainPanel
                }
                Divider().overlay(Color.white.opacity(0.08))
                footerBar
            }

            if state.showPalette {
                commandPaletteOverlay
            }
            if let warn = state.memoryWarning {
                memoryWarningOverlay(warn)
            }
        }
        .frame(minWidth: 940, minHeight: 640)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.refreshTelemetry()
        }
        .background(
            Button("") {
                state.paletteQuery = ""
                state.showPalette.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
            .opacity(0)
        )
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            Text("VICEMAC")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(state.theme.gradient)
            Text("16 GB Apple Silicon Studio")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.65))
            Text("• v\(state.currentVersion) (\(state.telemetry.repoCommit))")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(state.theme.accentB.opacity(0.9))
            Spacer()
            Button {
                state.checkForAppUpdate(silent: false)
            } label: {
                Image(systemName: state.updateAvailable ? "arrow.down.app.fill" : "arrow.clockwise")
                    .font(.system(size: 12))
                    .foregroundColor(state.updateAvailable ? .green : .white.opacity(0.75))
                    .padding(6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .help("Check for ViceMac.app updates")
            Button {
                state.paletteQuery = ""
                state.showPalette = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                    Text("Search…")
                    Text("⌘K").font(.system(size: 10, design: .monospaced)).opacity(0.7)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .foregroundColor(.white.opacity(0.85))

            Picker("", selection: $state.theme) {
                ForEach(ViceTheme.allCases) { t in Text(t.rawValue).tag(t) }
            }
            .pickerStyle(.menu)
            .frame(width: 138)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(["Setup", "Home", "Mods", "Tools"], id: \.self) { tab in
                Button {
                    state.activeTab = tab
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: tab == "Setup" ? "checklist" : tab == "Home" ? "play.rectangle.fill" : tab == "Mods" ? "puzzlepiece.extension.fill" : "wrench.and.screwdriver.fill")
                        Text(tab).font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if tab == "Setup" && !state.allSetupReady {
                            Text("\(state.setupStepsDone)/5")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Color.orange)
                                .clipShape(Capsule())
                        } else if tab == "Mods" && !state.telemetry.allModsReady {
                            Circle().fill(Color.orange).frame(width: 7, height: 7)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(state.activeTab == tab ? state.theme.accentA.opacity(0.22) : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(state.activeTab == tab ? state.theme.accentA.opacity(0.55) : Color.clear, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .foregroundColor(state.activeTab == tab ? .white : .white.opacity(0.68))
            }
            Spacer()
            VStack(alignment: .leading, spacing: 6) {
                Text("HOTKEYS").font(.system(size: 10, weight: .bold)).foregroundColor(.white.opacity(0.45))
                Text("F9   Cycle HUD").font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.75))
                Text("F10  Live Menu").font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.75))
                Text("⌘K   Search").font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.75))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(14)
        .frame(width: 175)
    }

    private var mainPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                telemetryStrip
                if state.activeTab == "Setup" {
                    setupTab
                } else if state.activeTab == "Home" {
                    homeTab
                } else if state.activeTab == "Mods" {
                    modsTab
                } else {
                    toolsTab
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var telemetryStrip: some View {
        HStack(spacing: 12) {
            metricTile("CHIP", state.telemetry.chip)
            metricTile("MEMORY", "\(state.telemetry.ramGB) • Swap \(state.telemetry.swapMiB)")
            metricTile("THERMAL", state.telemetry.thermal)
            metricTile("LAST LOG", state.telemetry.latestFPS)
        }
    }

    private func metricTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 9.5, weight: .bold)).foregroundColor(state.theme.accentB.opacity(0.9))
            Text(value).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.white).lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(state.theme.cardBg)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.09), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var gameLocationCard: some View {
        HStack(spacing: 12) {
            Image(systemName: state.gameExePath.isEmpty ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundColor(state.gameExePath.isEmpty ? .orange : .green)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.gameExePath.isEmpty ? "Game Executable Not Found" : "Game Detected Automatically")
                    .font(.system(size: 12.5, weight: .bold)).foregroundColor(.white)
                Text(state.gameExePath.isEmpty ? "Scans ~/Games, ~/Downloads, ~/Desktop, ~/Documents & external SSDs" : "\(state.gameExePath)\(state.hasShadersRpf ? "  •  shaders.rpf ✓" : "")")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if !state.repoReady {
                Button("Setup Repo") { state.cloneRepo() }.buttonStyle(.borderedProminent)
            }
            Button(state.isScanningGame ? "Scanning…" : "Rescan") { state.scanForGame() }
                .disabled(state.isScanningGame)
                .buttonStyle(.bordered)
            Button("Browse…") { state.browseForGame() }
                .buttonStyle(.bordered)
        }
        .padding(12)
        .background(state.theme.cardBg)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(state.gameExePath.isEmpty ? Color.orange.opacity(0.45) : Color.green.opacity(0.3), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var setupTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isAutoSettingUp ? "Installing ViceMac…" : "One-Click Setup (\(state.setupStepsDone)/5 Ready)")
                        .font(.system(size: 16, weight: .black)).foregroundColor(.white)
                    Text(state.yourPartReady
                         ? "Your part is done. Click Run Auto Setup and the rest runs by itself inside the app."
                         : "Finish the 4 quick items in 'Your part', then click Run Auto Setup — everything else runs automatically.")
                        .font(.system(size: 11.5)).foregroundColor(.white.opacity(0.68))
                }
                Spacer()
                Button("Recheck") { state.refreshTelemetry() }.buttonStyle(.bordered)
            }

            // Section 1: "Your part" (macOS permissions / Apple downloads)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Your part").font(.system(size: 12.5, weight: .bold)).foregroundColor(state.theme.accentB)
                    Spacer()
                    Text("\(state.yourPartDoneCount)/4 done").font(.system(size: 10.5, design: .monospaced)).foregroundColor(.white.opacity(0.6))
                }
                setupCompactRow("Apple's developer tools (Xcode CLT)", done: state.xcodeReady) {
                    Button("Install") { state.installXcodeTools() }.buttonStyle(.borderedProminent)
                }
                setupCompactRow("Rosetta 2", done: state.rosettaReady) {
                    Button("Install") { state.installRosetta2() }.buttonStyle(.borderedProminent)
                }
                setupCompactRow("Homebrew", done: state.brewReady) {
                    HStack(spacing: 6) {
                        Button("Install") { state.installHomebrew() }.buttonStyle(.borderedProminent)
                        Button("brew.sh") { state.openBrewSite() }.buttonStyle(.bordered)
                    }
                }
                setupCompactRow("Apple's Game Porting Toolkit (GPTK 4 DMG)", done: state.gptkReady, note: state.gptkNote) {
                    Button("Get DMG") { state.openGPTKDownload() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(12)
            .background(state.theme.cardBg)
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(state.yourPartReady ? Color.green.opacity(0.32) : Color.white.opacity(0.10), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 11))

            // Section 2: "Goes by itself" (1-click automated in-app installer)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Goes by itself").font(.system(size: 12.5, weight: .bold)).foregroundColor(state.theme.accentA)
                    Spacer()
                    if !state.autoSetupStatus.isEmpty {
                        Text(state.autoSetupStatus)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                ForEach(state.autoSetupSteps) { step in
                    HStack(spacing: 10) {
                        Group {
                            switch step.state {
                            case .done, .skipped:
                                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            case .running:
                                ProgressView().controlSize(.small)
                            case .failed:
                                Image(systemName: "xmark.circle.fill").foregroundColor(.red)
                            case .pending:
                                Image(systemName: "circle").foregroundColor(.white.opacity(0.35))
                            }
                        }
                        .frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(step.title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.white)
                            Text(step.detail).font(.system(size: 10, design: .monospaced)).foregroundColor(.white.opacity(0.58)).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(step.state == .running ? String(format: "%d:%02d", step.elapsedSec / 60, step.elapsedSec % 60) : step.state.rawValue)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundColor(step.state == .done ? .green : (step.state == .failed ? .red : .white.opacity(0.6)))
                    }
                }
                HStack(spacing: 10) {
                    if state.isAutoSettingUp {
                        Button("Stop") { state.stopFullAutoSetup() }.buttonStyle(.bordered)
                    } else {
                        Button {
                            state.startFullAutoSetup()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "bolt.fill")
                                Text("RUN 1-CLICK AUTO SETUP").font(.system(size: 12, weight: .black))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(state.theme.gradient)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                        .disabled(!state.xcodeReady || !state.brewReady)
                    }
                    Button(state.showSetupLog ? "Hide Log" : "Show Log") { state.showSetupLog.toggle() }.buttonStyle(.bordered)
                    Button("Open Log File") { state.openSetupLog() }.buttonStyle(.bordered)
                    Spacer()
                    Button("Rosetta Setup") { state.installRosettaWine() }.buttonStyle(.bordered)
                }
                .padding(.top, 4)
                if state.showSetupLog && !state.autoSetupLogTail.isEmpty {
                    ScrollView {
                        Text(state.autoSetupLogTail)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white.opacity(0.82))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 110)
                    .background(Color.black.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(12)
            .background(state.theme.cardBg)
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(state.isAutoSettingUp ? state.theme.accentA.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 11))

            setupStepRow(4, "Game Folder & Executable",
                         state.gameExePath.isEmpty ? "Needs game_scarlett_master.exe + shaders.rpf" : "\(state.gameExePath)\(state.hasShadersRpf ? " • shaders.rpf ✓" : "")",
                         done: !state.gameExePath.isEmpty && FileManager.default.fileExists(atPath: state.gameExePath)) {
                HStack(spacing: 8) {
                    Button("Rescan") { state.scanForGame() }.buttonStyle(.bordered)
                    Button("Browse…") { state.browseForGame() }.buttonStyle(.borderedProminent)
                }
            }

            setupStepRow(6, "Mods — Kerosene + ViceHook + Proxy (Optional)",
                         state.telemetry.allModsReady ? "All mod files & storage_hook=0 ready (Kerosene \(state.telemetry.keroseneVersion))" : "1-click installs official Kerosene, ViceHook, xinput1_4.dll proxy & crash fix",
                         done: state.telemetry.allModsReady) {
                HStack(spacing: 8) {
                    Button(state.isInstallingMods ? "Installing…" : "1-Click Install") {
                        state.activeTab = "Mods"
                        state.installOfficialMods()
                    }
                    .disabled(state.isInstallingMods)
                    .buttonStyle(.bordered)
                }
            }

            if state.allSetupReady {
                Button {
                    state.activeTab = "Home"
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("ALL 5 STEPS READY — GO TO LAUNCH")
                            .font(.system(size: 13, weight: .black))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 22).padding(.vertical, 11)
                    .background(state.theme.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func setupCompactRow<Actions: View>(_ title: String, done: Bool, note: String = "", @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundColor(done ? .green : .orange)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.white)
                if !done && !note.isEmpty {
                    Text(note).font(.system(size: 10, design: .monospaced)).foregroundColor(.white.opacity(0.58)).lineLimit(1)
                }
            }
            Spacer()
            if done {
                Text("Done").font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundColor(.green)
            } else {
                actions()
            }
        }
    }

    private func setupStepRow<Actions: View>(_ num: Int, _ title: String, _ detail: String, done: Bool, @ViewBuilder actions: () -> Actions) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(done ? Color.green.opacity(0.22) : Color.orange.opacity(0.20))
                    .frame(width: 28, height: 28)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(.green)
                } else {
                    Text("\(num)").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(.orange)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                Text(detail).font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2).truncationMode(.middle)
            }
            Spacer()
            if !done || num == 4 || num == 6 {
                actions()
            }
        }
        .padding(12)
        .background(state.theme.cardBg)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(done ? Color.green.opacity(0.32) : Color.orange.opacity(0.38), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var updateBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundColor(.black)
            Text("ViceMac \(state.latestReleaseTag) is available — update right inside the app!")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(.black)
            Spacer()
            Button {
                if let u = URL(string: state.latestReleasePageURL) { NSWorkspace.shared.open(u) }
            } label: {
                Text("Release Notes")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white.opacity(0.35))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            Button {
                state.installAppUpdateInPlace()
            } label: {
                Text(state.isUpdatingApp ? "Updating…" : "Update App Now")
                    .font(.system(size: 12, weight: .black))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Color.black.opacity(0.85))
                    .clipShape(Capsule())
            }
            .disabled(state.isUpdatingApp)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(state.theme.gradient)
    }

    private var runtimeLocationCard: some View {
        HStack(spacing: 12) {
            Image(systemName: (state.arm64WineReady || (state.useRosettaFallback && state.rosettaWineReady)) ? "cpu.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 16))
                .foregroundColor((state.arm64WineReady || (state.useRosettaFallback && state.rosettaWineReady)) ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.arm64WineReady ? "Native ARM64 Wine Ready" : (state.rosettaWineReady ? "Rosetta Wine Ready (ARM64 Wine Missing)" : "Wine Runtime Not Installed Yet"))
                    .font(.system(size: 12.5, weight: .bold)).foregroundColor(.white)
                Text(state.arm64WineReady
                     ? (state.useRosettaFallback ? "Tip: turn Rosetta OFF for best FPS on native ARM64 Wine" : "ARM64 Wine 12 + CrossArchitecture ready for max FPS")
                     : "Click Install ARM64 Wine to run setup-arm64.sh (requires Apple GPTK 4.0 beta 4 DMG once)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.65))
            }
            Spacer()
            if !state.arm64WineReady {
                Button("Install ARM64 Wine") { state.installArm64Wine() }.buttonStyle(.borderedProminent)
                Button("GPTK DMG") { state.openGPTKDownload() }.buttonStyle(.bordered)
                if !state.rosettaWineReady {
                    Button("Setup Rosetta") { state.installRosettaWine() }.buttonStyle(.bordered)
                }
            }
            if state.rosettaWineReady {
                Toggle("Rosetta", isOn: $state.useRosettaFallback)
                    .toggleStyle(.switch)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .padding(12)
        .background(state.theme.cardBg)
        .overlay(RoundedRectangle(cornerRadius: 11).stroke((state.arm64WineReady || (state.useRosettaFallback && state.rosettaWineReady)) ? Color.green.opacity(0.3) : Color.orange.opacity(0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11))
    }

    private var homeTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            gameLocationCard
            runtimeLocationCard
            HStack {
                Text("Performance Presets").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                Spacer()
                Text("Auto Profile: \(state.autoProfileLabel)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(state.theme.accentB.opacity(0.95))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(allPresets) { preset in
                    let active = state.selectedPreset.id == preset.id
                    Button {
                        state.selectedPreset = preset
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(preset.title).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                                Spacer()
                                Text(preset.badge)
                                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                                    .foregroundColor(.black)
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(active ? state.theme.gradient : LinearGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                                    .clipShape(Capsule())
                            }
                            Text(preset.subtitle).font(.system(size: 11.5)).foregroundColor(.white.opacity(0.68))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(active ? state.theme.accentA.opacity(0.14) : state.theme.cardBg)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(active ? state.theme.accentA.opacity(0.85) : Color.white.opacity(0.09), lineWidth: active ? 1.5 : 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 20) {
                Toggle("Load Mods (ViceHook / Kerosene)", isOn: $state.useMods)
                    .toggleStyle(.switch)
                    .foregroundColor(.white.opacity(0.9))
                Toggle("Skip Intro", isOn: $state.skipIntro)
                    .toggleStyle(.switch)
                    .foregroundColor(.white.opacity(0.9))
                Spacer()
                if !state.telemetry.allModsReady {
                    Button {
                        state.activeTab = "Mods"
                    } label: {
                        Label("Install Mods", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.orange)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(state.theme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack(spacing: 10) {
                Image(systemName: "flame.fill").font(.system(size: 14)).foregroundColor(state.theme.accentB)
                Text("First launch warms up GPU shader pipelines (2–6 min, black screen / fps=0 at first is normal). Keep Terminal open — later launches start fast! Auto-tunes for M1/M2, Air & M5.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
            }
            .padding(10)
            .background(state.theme.accentB.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(state.theme.accentB.opacity(0.28), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))

            HStack(spacing: 12) {
                Button {
                    state.launchGame()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text("LAUNCH \(state.selectedPreset.title.uppercased())")
                            .font(.system(size: 13.5, weight: .black))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 26).padding(.vertical, 12)
                    .background(state.theme.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                Button { state.runUpdate() } label: {
                    Label("Update (Keep Cache)", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain).foregroundColor(.white)

                Button { state.createBugReport() } label: {
                    Label("Bug Report .zip", systemImage: "ladybug.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain).foregroundColor(.white)
            }
        }
    }

    private var modsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Built-In Mod Installer & Verification").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                    Text("Fetches official Kerosene + ViceHook directly from ACDevkit/Kerosene (SHA-256 verified) • Version: \(state.telemetry.keroseneVersion)")
                        .font(.system(size: 11)).foregroundColor(.white.opacity(0.6))
                }
                Spacer()
                Button("Refresh") { state.refreshTelemetry() }.buttonStyle(.bordered)
            }

            HStack(spacing: 10) {
                Button {
                    state.installOfficialMods()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.isInstallingMods ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill")
                        Text(state.isInstallingMods ? "Installing…" : "1-Click Install / Update Kerosene + ViceHook")
                            .font(.system(size: 12.5, weight: .bold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(state.theme.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(state.isInstallingMods)
                .buttonStyle(.plain)

                Button("Import Zip / Folder…") { state.importModArchiveOrFolder() }.buttonStyle(.bordered)
                if let proxy = state.telemetry.mods.first(where: { $0.id == "xinput1_4" }), !proxy.present {
                    Button("Build xinput1_4.dll") { state.buildProxyAction() }
                        .disabled(state.isInstallingMods)
                        .buttonStyle(.borderedProminent)
                }
                Button("Open Mods Folder") { state.openModsFolder() }.buttonStyle(.bordered)
                Button("kerosene.gg") { state.openKeroseneSite() }.buttonStyle(.bordered)
            }

            if !state.modProgressText.isEmpty {
                Text(state.modProgressText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(state.theme.accentB)
                    .padding(.horizontal, 4)
            }

            ForEach(state.telemetry.mods) { mod in
                HStack {
                    Image(systemName: mod.present ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(mod.present ? .green : .red)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mod.name).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                        Text(mod.path).font(.system(size: 10.5, design: .monospaced)).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    Text("sha256: \(mod.shaShort)").font(.system(size: 11, design: .monospaced)).foregroundColor(state.theme.accentB)
                }
                .padding(12)
                .background(state.theme.cardBg)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack {
                Image(systemName: state.telemetry.storageHookSafe ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(state.telemetry.storageHookSafe ? .green : .orange)
                Text(state.telemetry.storageHookSafe ? "ViceHook.ini has storage_hook=0 (ARM64EC safe)" : "ViceHook.ini missing storage_hook=0 — click Fix to prevent OpenFile crash")
                    .font(.system(size: 12.5)).foregroundColor(.white.opacity(0.9))
                Spacer()
                if !state.telemetry.storageHookSafe {
                    Button("Fix Now") { state.fixViceHookIni() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(12)
            .background(state.theme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text("Note: No third-party mod binaries are bundled in ViceMac's Git repo — the 1-click installer pulls Kerosene + ViceHook from the official release (SHA-256 verified), compiles ViceMac's macOS xinput1_4.dll gs:[0x20] proxy from presets/16gb-m5/xinput-proxy/, preserves your .ini saves, and writes storage_hook=0 automatically.")
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.5))
        }
    }

    private var toolsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics & Files").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
            toolRow("Check for ViceMac.app Update", state.updateStatusText.isEmpty ? "Current version: v\(state.currentVersion) • Checks GitHub Releases and updates in-place." : state.updateStatusText, "arrow.down.app.fill") {
                if state.updateAvailable { state.installAppUpdateInPlace() } else { state.checkForAppUpdate(silent: false) }
            }
            toolRow("Install / Repair ARM64 Wine", "Runs tools/macos/setup-arm64.sh (for GPTK 4.0 beta 4 / Native ARM64 Wine).", "cpu.fill") { state.installArm64Wine() }
            toolRow("Install / Repair Rosetta Wine Fallback", "Runs ./setup.sh if you prefer Rosetta 2 / CrossOver Wine instead of ARM64.", "arrow.triangle.branch") { state.installRosettaWine() }
            toolRow("Rescan Game Files", "Searches ~/Games, ~/Downloads, ~/Desktop, ~/Documents, and external SSDs for game_scarlett_master.exe.", "sparkle.magnifyingglass") { state.scanForGame() }
            toolRow("Export Anonymized Bug Report (.zip)", "Packs latest session log, watchdog, settings.ini, M5 specs, and mod hashes.", "ladybug.fill") { state.createBugReport() }
            toolRow("Update ViceMac (Preserve Saves & Shaders)", "Runs presets/16gb-m5/update.sh without wiping game files or pipeline caches.", "arrow.triangle.2.circlepath") { state.runUpdate() }
            toolRow("Open Latest Benchmark Log", "Opens your newest gtavi-arm64-*.log.", "doc.text") { state.openLatestLog() }
            toolRow("Open settings.ini", "Opens your live F10 settings file.", "slider.horizontal.3") { state.openSettingsIni() }
            toolRow("Open Mods Folder", "Opens ~/Games/GTAVI_Mods in Finder.", "folder") { state.openModsFolder() }
            toolRow("Open GitHub Repo", "github.com/Dhwaj1108/ViceMac (GPL-3.0, credits WinMac by sahib453)", "link") { state.openRepo() }
            toolRow(state.skipMemoryWarning ? "Re-enable Low-RAM Pre-Launch Check" : "Pre-Launch Low-RAM Check: ON",
                    "Warns before launching when background apps take too much unified memory.", "memorychip.fill") {
                state.setSkipMemoryWarning(!state.skipMemoryWarning)
                state.statusLine = state.skipMemoryWarning ? "Pre-launch low-RAM check disabled" : "Pre-launch low-RAM check enabled"
            }
        }
    }

    private func toolRow(_ title: String, _ sub: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16)).foregroundColor(state.theme.accentA).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                    Text(sub).font(.system(size: 11)).foregroundColor(.white.opacity(0.6))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.white.opacity(0.4))
            }
            .padding(14)
            .background(state.theme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }

    private var footerBar: some View {
        HStack {
            Text(state.statusLine).font(.system(size: 11)).foregroundColor(.white.opacity(0.75))
            Spacer()
            Text("Built on WinMac by sahib453 & contributors • GPL-3.0 • No game files included")
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.45))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
    }

    private func memoryWarningOverlay(_ warn: LauncherState.MemoryWarningState) -> some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "memorychip.fill").font(.system(size: 18)).foregroundColor(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Memory is tight before launch").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                        Text(String(format: "Preset needs ~%.1f GB of your %.0f GB. Open apps hold %.1f GB.", warn.gameGB, warn.macGB, warn.totalAppsGB))
                            .font(.system(size: 11.5)).foregroundColor(.white.opacity(0.7))
                    }
                    Spacer()
                }
                VStack(spacing: 6) {
                    ForEach(warn.apps) { item in
                        let checked = warn.selectedIDs.contains(item.id)
                        Button {
                            guard !warn.quitting else { return }
                            if checked {
                                state.memoryWarning?.selectedIDs.remove(item.id)
                            } else {
                                state.memoryWarning?.selectedIDs.insert(item.id)
                            }
                            state.memoryWarning?.stillOpen = []
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: checked ? "checkmark.square.fill" : "square")
                                    .foregroundColor(checked ? state.theme.accentA : .white.opacity(0.45))
                                Text(item.name).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.white)
                                Spacer()
                                Text(String(format: "%.1f GB", item.gb))
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.75))
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color.white.opacity(checked ? 0.08 : 0.03))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !warn.stillOpen.isEmpty {
                    Text("Still open: \(warn.stillOpen.joined(separator: ", ")) (maybe asking to save unsaved work).")
                        .font(.system(size: 11)).foregroundColor(.orange)
                } else {
                    Text(String(format: "Quitting selected frees %.1f GB — %@", warn.selectedGB, warn.fitsAfterQuit ? "game fits cleanly." : "still tight, but reduces swap stutters."))
                        .font(.system(size: 11)).foregroundColor(warn.fitsAfterQuit ? .green : .white.opacity(0.65))
                }
                Text("Works just like ⌘Q so apps can ask you to save before closing. No app names are ever logged.")
                    .font(.system(size: 10)).foregroundColor(.white.opacity(0.45))
                HStack(spacing: 10) {
                    Button("Don't Ask Again") {
                        state.setSkipMemoryWarning(true)
                        state.memoryWarning = nil
                        state.performLaunch()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    Button("Cancel") { state.memoryWarning = nil }.buttonStyle(.bordered)
                    Button("Launch Anyway") {
                        state.memoryWarning = nil
                        state.performLaunch()
                    }
                    .buttonStyle(.bordered)
                    Button {
                        state.quitSelectedAppsAndLaunch()
                    } label: {
                        Text(warn.quitting ? "Quitting…" : "Quit Selected & Launch")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(state.theme.gradient)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(warn.quitting)
                }
            }
            .padding(20)
            .frame(width: 520)
            .background(state.theme.bgTop.opacity(0.98))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(state.theme.gradient, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.65), radius: 28, y: 12)
        }
    }

    private var commandPaletteOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { state.showPalette = false }
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(state.theme.accentB)
                    TextField("Search presets, mods, themes, actions…", text: $state.paletteQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundColor(.white)
                    Button("Esc") { state.showPalette = false }.buttonStyle(.plain).font(.system(size: 11, design: .monospaced)).foregroundColor(.white.opacity(0.5))
                }
                .padding(14)
                Divider().overlay(Color.white.opacity(0.1))
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(filteredCommands) { cmd in
                            Button {
                                cmd.action()
                                state.showPalette = false
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: cmd.symbol).foregroundColor(state.theme.accentA).frame(width: 20)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cmd.title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                                        Text(cmd.subtitle).font(.system(size: 11)).foregroundColor(.white.opacity(0.55))
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 320)
            }
            .frame(width: 520)
            .background(state.theme.bgTop.opacity(0.97))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(state.theme.gradient, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.6), radius: 28, y: 12)
        }
    }
}

@main
struct ViceMacApp: App {
    var body: some Scene {
        WindowGroup("ViceMac") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
    }
}

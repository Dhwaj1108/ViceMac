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
    let upscaler: String
    let mipDrop: String
    let drawScale: String
    let shadowLift: String
}

let allPresets: [LaunchPreset] = [
    LaunchPreset(id: "balanced", title: "Balanced Daily", badge: "2x FG",
                 subtitle: "54% -> 1080p • Full Mips • Draw 0.65 • Snappy & Sharp",
                 fgFlag: "--fg2", upscaler: "54%", mipDrop: "0", drawScale: "0.65", shadowLift: "0.85"),
    LaunchPreset(id: "quality", title: "Max Quality Native", badge: "NATIVE",
                 subtitle: "58% -> 1080p • Full Mips • Draw 0.70 • Zero FG Artifacts",
                 fgFlag: "--no-fg", upscaler: "58%", mipDrop: "0", drawScale: "0.70", shadowLift: "0.85"),
    LaunchPreset(id: "showcase", title: "120 FG Showcase", badge: "4x FG",
                 subtitle: "50% -> 1080p • Full Mips • Draw 0.65 • Smooth Reels/SS",
                 fgFlag: "--fg4", upscaler: "50%", mipDrop: "0", drawScale: "0.65", shadowLift: "0.85"),
    LaunchPreset(id: "latency", title: "Low Latency", badge: "FAST",
                 subtitle: "50% -> 1080p • MIP Drop 1 • Draw 0.50 • Lowest Delay",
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
    @Published var isInstallingMods: Bool = false
    @Published var modProgressText: String = ""

    let modsPath: String
    let settingsPath: String
    private let defaults = UserDefaults.standard
    private let gameExeKey = "vicemac.gameExePath"
    private let repoPathKey = "vicemac.repoPath"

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

    init() {
        let home = NSHomeDirectory()
        modsPath = "\(home)/Games/GTAVI_Mods"
        settingsPath = "\(home)/Library/Application Support/WinMac/Saves/7952987A/settings.ini"
        if let savedExe = defaults.string(forKey: gameExeKey), FileManager.default.fileExists(atPath: savedExe) {
            gameExePath = savedExe
            hasShadersRpf = FileManager.default.fileExists(atPath: "\((savedExe as NSString).deletingLastPathComponent)/shaders.rpf")
        }
        detectRepo()
        refreshTelemetry()
        if gameExePath.isEmpty {
            scanForGame()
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
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            var snap = TelemetrySnapshot()
            let cpu = self.runShell("sysctl -n machdep.cpu.brand_string")
            snap.chip = cpu.isEmpty ? "Apple Silicon" : cpu
            let memBytes = ProcessInfo.processInfo.physicalMemory
            snap.ramGB = String(format: "%.0f GB", Double(memBytes) / 1_073_741_824.0)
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
            DispatchQueue.main.async { self.telemetry = snap }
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
            DispatchQueue.main.async { self.fixViceHookIni() }
            finish("Installed Kerosene \(tag) (SHA-256 verified, storage_hook=0 set)")
        }
    }

    private func fetchSync(_ req: URLRequest) throws -> Data {
        let sem = DispatchSemaphore(value: 0)
        var outData: Data?
        var outErr: Error?
        URLSession.shared.dataTask(with: req) { d, _, e in
            outData = d; outErr = e; sem.signal()
        }.resume()
        sem.wait()
        if let e = outErr { throw e }
        return outData ?? Data()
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
        let p = selectedPreset
        let shouldUseMods = useMods && telemetry.mods.allSatisfy(\.present)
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
            "WINMAC_UPSCALER_MODE='\(p.upscaler)'",
            "WINMAC_METAL_TEX_MIP_DROP='\(p.mipDrop)'",
            "WINMAC_DRAW_SCALE='\(p.drawScale)'",
            "WINMAC_AMBIENT_FLOOR='\(p.shadowLift)'",
        ]
        if !repoPath.isEmpty { envParts.insert("WINMAC_REPO='\(repoPath)'", at: 0) }
        let shellCmd = "\(envParts.joined(separator: " ")) \(args.map { "'\($0)'" }.joined(separator: " "))"
        let script = "tell application \"Terminal\" to do script \"\(shellCmd.replacingOccurrences(of: "\"", with: "\\\""))\""
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script, "-e", "tell application \"Terminal\" to activate"]
        try? proc.run()
        statusLine = "Launching \(p.title) (\(p.badge))..."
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
            PaletteCommand(id: "update", title: "Update ViceMac", subtitle: "Git pull + preserve saves/shaders", symbol: "arrow.triangle.2.circlepath") { self.runUpdate() },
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
            Text("• \(state.telemetry.repoCommit)")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(state.theme.accentB.opacity(0.9))
            Spacer()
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
            ForEach(["Home", "Mods", "Tools"], id: \.self) { tab in
                Button {
                    state.activeTab = tab
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: tab == "Home" ? "play.rectangle.fill" : tab == "Mods" ? "puzzlepiece.extension.fill" : "wrench.and.screwdriver.fill")
                        Text(tab).font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if tab == "Mods" && !state.telemetry.allModsReady {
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
                if state.activeTab == "Home" {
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

    private var homeTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            gameLocationCard
            Text("Performance Presets").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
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

            Text("Note: No third-party mod binaries are bundled in ViceMac's Git repo — the 1-click installer pulls directly from the official Kerosene release (with SHA-256 verification) and preserves your existing .ini settings, outfits, and saved cars. If xinput1_4.dll is not included in the zip, place your macOS ViceHook xinput1_4.dll proxy in ~/Games/GTAVI_Mods/bin/.")
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.5))
        }
    }

    private var toolsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics & Files").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
            toolRow("Rescan Game Files", "Searches ~/Games, ~/Downloads, ~/Desktop, ~/Documents, and external SSDs for game_scarlett_master.exe.", "sparkle.magnifyingglass") { state.scanForGame() }
            toolRow("Export Anonymized Bug Report (.zip)", "Packs latest session log, watchdog, settings.ini, M5 specs, and mod hashes.", "ladybug.fill") { state.createBugReport() }
            toolRow("Update ViceMac (Preserve Saves & Shaders)", "Runs presets/16gb-m5/update.sh without wiping game files or pipeline caches.", "arrow.triangle.2.circlepath") { state.runUpdate() }
            toolRow("Open Latest Benchmark Log", "Opens your newest gtavi-arm64-*.log.", "doc.text") { state.openLatestLog() }
            toolRow("Open settings.ini", "Opens your live F10 settings file.", "slider.horizontal.3") { state.openSettingsIni() }
            toolRow("Open Mods Folder", "Opens ~/Games/GTAVI_Mods in Finder.", "folder") { state.openModsFolder() }
            toolRow("Open GitHub Repo", "github.com/Dhwaj1108/ViceMac (GPL-3.0, credits WinMac by sahib453)", "link") { state.openRepo() }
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

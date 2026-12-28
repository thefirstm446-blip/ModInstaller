import Foundation
import SwiftUI

struct FolderStat: Identifiable, Hashable {
    let name: String
    let files: Int
    var id: String { name }
}

struct InstallSummary: Identifiable, Sendable {
    let id = UUID()
    let total: Int
    let replaced: Int
    let verified: Int
    let unmatched: [String]
}

struct RestoreSummary: Identifiable, Sendable {
    let id = UUID()
    let restored: Int
    let failed: Int
}

/// Main folders detected inside a MOD folder or a game resource folder.
let requiredFolderNames = ["Ages", "AssetRefs", "Databin", "Prefab_Characters"]
/// Optional extra folder that is copied when it exists.
let optionalFolderNames = ["Thanos"]
let allFolderNames = requiredFolderNames + optionalFolderNames

@MainActor
final class ModInstallerModel: ObservableObject {
    @Published var modName = ""
    @Published var modReady = false
    @Published var modPath = ""
    @Published var modFolders: [FolderStat] = []
    @Published var modMissingFolders: [String] = []
    @Published var modTotalFiles = 0
    @Published var gameName = ""
    @Published var gameReady = false
    @Published var gamePath = ""
    @Published var gameRootDisplay = ""
    @Published var gameFolders: [String] = []
    @Published var progress: Double = 0
    @Published var replacedCount = 0
    @Published var totalToReplace = 0
    @Published var isWorking = false
    @Published var statusText = "เลือกโฟลเดอร์เกม และโฟลเดอร์ MOD ก่อนครับ"
    @Published var errorMessage: String?
    @Published var installSummary: InstallSummary?
    @Published var restoreSummary: RestoreSummary?
    @Published var backupCount = 0

    private let fm = FileManager.default
    private let defaults = UserDefaults.standard
    private let gameBookmarkKey = "gameFolderBookmark"
    private let gameRootRelKey = "gameRootRelativePath"
    private let gameNameKey = "gameFolderName"
    private let gameInAppKey = "gameRootInAppDocuments"
    private let gamePathKey = "gameFolderPath"
    private let modNameKey = "modName"
    private let modPathKey = "modFolderPath"
    private let modBookmarkKey = "modFolderBookmark"

    /// Names of the folders the user puts inside the app folder (Files app > On My iPhone > MOD Installer).
    static let appGameFolderNames = ["game", "rov"]
    static let appModFolderNames = ["mod", "mods"]

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var currentModURL: URL {
        documentsURL.appendingPathComponent("CurrentMod", isDirectory: true)
    }

    var backupsURL: URL {
        documentsURL.appendingPathComponent("Backups", isDirectory: true)
    }

    var gameInAppFolder: Bool { defaults.bool(forKey: gameInAppKey) }

    var canInstall: Bool {
        guard modReady && gameReady && !isWorking else { return false }
        return gameInAppFolder || defaults.data(forKey: gameBookmarkKey) != nil
    }

    init() {
        gameName = defaults.string(forKey: gameNameKey) ?? ""
        gamePath = defaults.string(forKey: gamePathKey) ?? ""
        gameRootDisplay = defaults.string(forKey: gameRootRelKey) ?? ""
        let inApp = defaults.bool(forKey: gameInAppKey)
        let appPath = inApp && !gameRootDisplay.isEmpty
            ? documentsURL.appendingPathComponent(gameRootDisplay, isDirectory: true).path
            : ""
        var appFolderExists = false
        if !appPath.isEmpty {
            var isDir: ObjCBool = false
            appFolderExists = fm.fileExists(atPath: appPath, isDirectory: &isDir) && isDir.boolValue
        }
        if (defaults.data(forKey: gameBookmarkKey) != nil || (inApp && appFolderExists)) && !gameRootDisplay.isEmpty {
            gameReady = true
            gameFolders = defaults.stringArray(forKey: "gameFolderList") ?? []
            statusText = "พร้อมติดตั้ง: เลือก MOD แล้วกด INSTALL MOD"
        } else if inApp {
            // The Game folder in the app folder was removed.
            gameName = ""
            gamePath = ""
            gameRootDisplay = ""
            defaults.removeObject(forKey: gameInAppKey)
            defaults.set("", forKey: gameRootRelKey)
        }
        if fm.fileExists(atPath: currentModURL.path) {
            let files = (try? Self.collectFiles(root: currentModURL)) ?? []
            if !files.isEmpty {
                modName = defaults.string(forKey: modNameKey) ?? "MOD"
                modPath = defaults.string(forKey: modPathKey) ?? ""
                modReady = true
                modTotalFiles = files.count
                var stats: [FolderStat] = []
                for name in allFolderNames {
                    let count = files.filter { $0.rel.hasPrefix(name + "/") }.count
                    if count > 0 { stats.append(FolderStat(name: name, files: count)) }
                }
                modFolders = stats
                modMissingFolders = requiredFolderNames.filter { name in !stats.contains(where: { $0.name == name }) }
            }
        }
        refreshBackups()
        refreshAppFolderListing()
    }

    // MARK: - Select MOD folder

    func selectMod(url: URL) {
        guard !isWorking else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            if let denied = Self.accessError(for: url, scoped: scoped) { throw denied }
            guard let detected = Self.detectResourceRoot(url) else {
                let inside = Self.topLevelPreview(url)
                throw NSError(domain: "ModInstaller", code: 1, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์ MOD ใน '\(url.lastPathComponent)': ต้องมี Ages, AssetRefs, Databin หรือ Prefab_Characters (พบ: \(inside))"])
            }
            let container = detected.root

            if fm.fileExists(atPath: currentModURL.path) {
                try fm.removeItem(at: currentModURL)
            }
            try fm.createDirectory(at: currentModURL, withIntermediateDirectories: true)

            var stats: [FolderStat] = []
            var total = 0
            for name in allFolderNames {
                let src = container.appendingPathComponent(name, isDirectory: true)
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: src.path, isDirectory: &isDir), isDir.boolValue else { continue }
                let files = try Self.collectFiles(root: src)
                let dstRoot = currentModURL.appendingPathComponent(name, isDirectory: true)
                try fm.createDirectory(at: dstRoot, withIntermediateDirectories: true)
                for f in files {
                    let dst = dstRoot.appendingPathComponent(f.rel)
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
                    try fm.copyItem(at: f.url, to: dst)
                }
                stats.append(FolderStat(name: name, files: files.count))
                total += files.count
            }
            guard total > 0 else {
                throw NSError(domain: "ModInstaller", code: 3, userInfo: [NSLocalizedDescriptionKey: "โฟลเดอร์ MOD ไม่มีไฟล์"])
            }

            modName = url.lastPathComponent
            modPath = container.standardizedFileURL.path
            modFolders = stats
            modMissingFolders = requiredFolderNames.filter { name in !stats.contains(where: { $0.name == name }) }
            modTotalFiles = total
            modReady = true
            defaults.set(modName, forKey: modNameKey)
            defaults.set(modPath, forKey: modPathKey)
            if let bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
                defaults.set(bookmark, forKey: modBookmarkKey)
            }
            installSummary = nil
            restoreSummary = nil
            errorMessage = nil
            progress = 0
            replacedCount = 0
            totalToReplace = 0
            statusText = "MOD พร้อม: \(total) ไฟล์ ใน \(stats.count) โฟลเดอร์"
        } catch {
            modName = ""
            modPath = ""
            modReady = false
            modFolders = []
            modMissingFolders = []
            modTotalFiles = 0
            errorMessage = "เลือก MOD ไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    // MARK: - Select Game folder

    func selectGame(url: URL) {
        guard !isWorking else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            if let denied = Self.accessError(for: url, scoped: scoped) { throw denied }
            guard let detected = Self.detectResourceRoot(url) else {
                let inside = Self.topLevelPreview(url)
                throw NSError(domain: "ModInstaller", code: 4, userInfo: [NSLocalizedDescriptionKey: "ไม่ใช่โฟลเดอร์เกม: ไม่พบ Ages, AssetRefs, Databin หรือ Prefab_Characters ใน '\(url.lastPathComponent)' (พบ: \(inside))"])
            }
            let gameRoot = detected.root
            let rel = Self.relativePath(of: gameRoot, from: url)
            let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            let display = rel.isEmpty ? url.lastPathComponent : url.lastPathComponent + "/" + rel
            applyGame(name: url.lastPathComponent, rootRel: rel, path: url.path, display: display, found: detected.found, bookmark: bookmark, inApp: false)
            installSummary = nil
            restoreSummary = nil
            errorMessage = nil
        } catch {
            errorMessage = "เลือกโฟลเดอร์เกมไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    private func applyGame(name: String, rootRel: String, path: String, display: String, found: [String], bookmark: Data?, inApp: Bool) {
        if let b = bookmark {
            defaults.set(b, forKey: gameBookmarkKey)
        } else {
            defaults.removeObject(forKey: gameBookmarkKey)
        }
        defaults.set(rootRel, forKey: gameRootRelKey)
        defaults.set(inApp, forKey: gameInAppKey)
        defaults.set(name, forKey: gameNameKey)
        defaults.set(path, forKey: gamePathKey)
        defaults.set(found, forKey: "gameFolderList")
        gameName = name
        gamePath = path
        gameRootDisplay = display
        gameFolders = found
        gameReady = true
        let missing = requiredFolderNames.filter { n in !found.contains(n) }
        if missing.isEmpty {
            statusText = "โฟลเดอร์เกมถูกต้อง: พบครบ 4 โฟลเดอร์หลัก"
        } else {
            statusText = "โฟลเดอร์เกมถูกต้อง (ขาด: \(missing.joined(separator: ", ")))"
        }
    }

    // MARK: - App folder method (Files app > On My iPhone > MOD Installer)

    /// Finds the Game and Mod folders in the app's own Documents folder and selects them.
    /// This works without the system folder picker and without any extra permission.
    func scanAppFolders() {
        guard !isWorking else { return }
        errorMessage = nil
        let gameDir = Self.findAppFolder(names: Self.appGameFolderNames, in: documentsURL)
        let modDir = Self.findAppFolder(names: Self.appModFolderNames, in: documentsURL)

        var gameMessage: String?
        var modMessage: String?

        if let g = gameDir {
            if let detected = Self.detectResourceRoot(g) {
                let rel = Self.relativePath(of: detected.root, from: documentsURL)
                applyGame(name: g.lastPathComponent, rootRel: rel, path: documentsURL.appendingPathComponent(rel).path, display: rel, found: detected.found, bookmark: nil, inApp: true)
            } else {
                gameMessage = "โฟลเดอร์ '\(g.lastPathComponent)' ในโฟลเดอร์แอปไม่มีโฟลเดอร์เกม (Ages, AssetRefs, Databin, Prefab_Characters) ไฟล์ที่พบ: \(Self.topLevelPreview(g))"
            }
        } else {
            gameMessage = "ไม่พบโฟลเดอร์ Game ในโฟลเดอร์แอป (Documents) วางโฟลเดอร์เกมไว้ในโฟลเดอร์ ROV MOD INSTALLER แล้วตั้งชื่อว่า Game"
        }

        if let m = modDir {
            selectMod(url: m)
            if !modReady, modMessage == nil {
                modMessage = errorMessage
                errorMessage = nil
            }
        } else {
            modMessage = "ไม่พบโฟลเดอร์ Mod ในโฟลเดอร์แอป (Documents) วางโฟลเดอร์ MOD ไว้ในโฟลเดอร์ ROV MOD INSTALLER แล้วตั้งชื่อว่า Mod"
        }

        if modMessage != nil {
            errorMessage = modMessage
            statusText = gameMessage == nil ? "พบโฟลเดอร์เกมแล้ว แต่ยังไม่พบ MOD" : "ยังไม่พร้อมติดตั้ง"
        } else if let gm = gameMessage {
            errorMessage = gm
            statusText = "พบ MOD แล้ว แต่ยังไม่พบโฟลเดอร์เกม"
        } else if gameReady && modReady {
            installSummary = nil
            restoreSummary = nil
            statusText = "พร้อมติดตั้ง: พบโฟลเดอร์เกมและ MOD ในโฟลเดอร์แอป"
        }
    }

    nonisolated static func findAppFolder(names: [String], in root: URL) -> URL? {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        let skipped: Set<String> = ["currentmod", "backups"]
        for item in items {
            let name = item.lastPathComponent
            let lower = name.lowercased()
            if skipped.contains(lower) { continue }
            guard names.contains(where: { lower == $0 || lower.hasPrefix($0 + " ") || lower.hasPrefix($0 + "-") || lower.hasPrefix($0 + "_") }) else { continue }
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { return item }
        }
        return nil
    }

    /// Names of the folders inside the app folder, for the UI hints.
    @Published var appFolderListing = ""

    func refreshAppFolderListing() {
        let items = ((try? fm.contentsOfDirectory(atPath: documentsURL.path)) ?? [])
            .filter { !$0.hasPrefix(".") && !$0.hasPrefix("_") }
            .sorted()
        appFolderListing = items.isEmpty ? "(ยังไม่มีอะไร)" : items.joined(separator: ", ")
    }

    // MARK: - Install

    func install() {
        guard !isWorking else { return }
        let inApp = defaults.bool(forKey: gameInAppKey)
        let bookmark = defaults.data(forKey: gameBookmarkKey)
        guard let relRoot = defaults.string(forKey: gameRootRelKey), inApp || bookmark != nil else {
            errorMessage = "ยังไม่ได้เลือกโฟลเดอร์เกม"
            return
        }
        guard modReady else {
            errorMessage = "ยังไม่ได้เลือกโฟลเดอร์ MOD"
            return
        }
        isWorking = true
        progress = 0
        replacedCount = 0
        totalToReplace = 0
        installSummary = nil
        restoreSummary = nil
        errorMessage = nil
        statusText = "กำลังตรวจสอบไฟล์..."

        Task.detached(priority: .userInitiated) {
            var isStale = false
            var scopedURL: URL?
            defer { scopedURL?.stopAccessingSecurityScopedResource() }
            do {
                let fm = FileManager.default
                let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let modRoot = docs.appendingPathComponent("CurrentMod", isDirectory: true)
                let gameRoot: URL
                if inApp {
                    // Game folder inside the app's own folder: direct access, no permission needed.
                    gameRoot = docs.appendingPathComponent(relRoot, isDirectory: true)
                } else {
                    guard let bookmark = bookmark else {
                        throw NSError(domain: "ModInstaller", code: 9, userInfo: [NSLocalizedDescriptionKey: "ไม่พบข้อมูลโฟลเดอร์เกม กรุณาเลือกโฟลเดอร์เกมใหม่"])
                    }
                    let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                    if picked.startAccessingSecurityScopedResource() {
                        scopedURL = picked
                    } else if (try? FileManager.default.contentsOfDirectory(at: picked, includingPropertiesForKeys: nil, options: [])) == nil {
                        throw NSError(domain: "ModInstaller", code: 15, userInfo: [NSLocalizedDescriptionKey: "iOS ไม่อนุญาตให้เข้าถึงโฟลเดอร์เกมที่บันทึกไว้ กรุณากด SELECT GAME FOLDER ใหม่"])
                    }
                    if isStale, let fresh = try? picked.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
                        UserDefaults.standard.set(fresh, forKey: "gameFolderBookmark")
                    }
                    gameRoot = relRoot.isEmpty ? picked : picked.appendingPathComponent(relRoot, isDirectory: true)
                }

                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: gameRoot.path, isDirectory: &isDir), isDir.boolValue else {
                    throw NSError(domain: "ModInstaller", code: 10, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์เกมอีกครั้ง กรุณาเลือกโฟลเดอร์เกมใหม่"])
                }
                guard Self.detectResourceRoot(gameRoot) != nil || Self.existingFolders(in: gameRoot).count > 0 else {
                    throw NSError(domain: "ModInstaller", code: 11, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโครงสร้างโฟลเดอร์เกมในตำแหน่งที่บันทึกไว้"])
                }

                let files = try Self.collectFiles(root: modRoot)
                let total = files.count
                if total == 0 {
                    throw NSError(domain: "ModInstaller", code: 12, userInfo: [NSLocalizedDescriptionKey: "ไม่พบไฟล์ในโฟลเดอร์ MOD"])
                }

                // Match destination files by relative path. Files with no match are reported, not written.
                var matched: [(rel: String, src: URL, dst: URL)] = []
                var unmatched: [String] = []
                for f in files {
                    let dst = gameRoot.appendingPathComponent(f.rel)
                    var destIsDir: ObjCBool = false
                    if fm.fileExists(atPath: dst.path, isDirectory: &destIsDir), !destIsDir.boolValue {
                        matched.append((f.rel, f.url, dst))
                    } else {
                        unmatched.append(f.rel)
                    }
                }
                guard !matched.isEmpty else {
                    throw NSError(domain: "ModInstaller", code: 13, userInfo: [NSLocalizedDescriptionKey: "ไม่พบไฟล์ปลายทางที่ตรงกันในเกมเลย (MOD มี \(total) ไฟล์) ตรวจสอบว่าเลือกโฟลเดอร์เกมถูกต้อง"])
                }

                // Backup original files before overwriting.
                let session = Self.timestamp()
                let backupDir = docs.appendingPathComponent("Backups", isDirectory: true).appendingPathComponent(session, isDirectory: true)
                let backupFilesDir = backupDir.appendingPathComponent("files", isDirectory: true)
                try fm.createDirectory(at: backupFilesDir, withIntermediateDirectories: true)
                var backedUp: [String] = []
                do {
                    for item in matched {
                        let b = backupFilesDir.appendingPathComponent(item.rel)
                        try fm.createDirectory(at: b.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try fm.copyItem(at: item.dst, to: b)
                        backedUp.append(item.rel)
                    }
                } catch {
                    try? fm.removeItem(at: backupDir)
                    throw NSError(domain: "ModInstaller", code: 14, userInfo: [NSLocalizedDescriptionKey: "สำรองไฟล์เดิมไม่สำเร็จ: \(error.localizedDescription)"])
                }
                let manifest: [String: Any] = [
                    "session": session,
                    "gameRoot": relRoot,
                    "files": backedUp,
                    "createdAt": ISO8601DateFormatter().string(from: Date())
                ]
                if let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) {
                    try? data.write(to: backupDir.appendingPathComponent("manifest.json"))
                }

                await MainActor.run {
                    self.totalToReplace = matched.count
                    self.statusText = "กำลังแทนที่ไฟล์..."
                }

                var replaced = 0
                var verified = 0
                var failures: [String] = []
                for (index, item) in matched.enumerated() {
                    do {
                        // Overwrite the existing file in place: no folder is removed or recreated.
                        let data = try Data(contentsOf: item.src)
                        try data.write(to: item.dst, options: [])
                        if fm.contentsEqual(atPath: item.src.path, andPath: item.dst.path) {
                            verified += 1
                        } else {
                            failures.append("ตรวจสอบไม่ตรง: \(item.rel)")
                        }
                        replaced += 1
                    } catch {
                        failures.append("\(item.rel): \(error.localizedDescription)")
                    }
                    let done = index + 1
                    let p = Double(done) / Double(max(matched.count, 1))
                    await MainActor.run {
                        self.progress = p
                        self.replacedCount = done
                        self.statusText = "กำลังแทนที่ \(done)/\(matched.count) ไฟล์"
                    }
                }

                if !failures.isEmpty || verified != matched.count {
                    // Roll back every matched file from backup.
                    var rollbackFailed = 0
                    for item in matched {
                        let b = backupFilesDir.appendingPathComponent(item.rel)
                        if let data = try? Data(contentsOf: b), (try? data.write(to: item.dst, options: [])) != nil {
                            // restored
                        } else {
                            rollbackFailed += 1
                        }
                    }
                    if rollbackFailed == 0 {
                        try? fm.removeItem(at: backupDir)
                    }
                    let first = failures.first ?? ""
                    let rollbackText = rollbackFailed == 0
                        ? "คืนค่าไฟล์เดิมจาก backup แล้ว"
                        : "คืนค่า backup ไม่สำเร็จ \(rollbackFailed) ไฟล์"
                    let message = "ติดตั้งล้มเหลว \(failures.count) ไฟล์ • \(rollbackText)\n\(first)"
                    await MainActor.run {
                        self.isWorking = false
                        self.errorMessage = message
                        self.statusText = "ติดตั้งไม่สำเร็จ"
                        self.refreshBackups()
                    }
                    return
                }

                let summary = InstallSummary(total: total, replaced: matched.count, verified: verified, unmatched: unmatched)
                await MainActor.run {
                    self.isWorking = false
                    self.progress = 1
                    self.installSummary = summary
                    self.statusText = "ติดตั้ง MOD สำเร็จ"
                    self.refreshBackups()
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.isWorking = false
                    self.errorMessage = "ติดตั้งไม่สำเร็จ: \(message)"
                    self.statusText = "ติดตั้งไม่สำเร็จ"
                }
            }
        }
    }

    // MARK: - Restore

    func refreshBackups() {
        let dirs = (try? fm.contentsOfDirectory(at: backupsURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        backupCount = dirs.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }.count
    }

    func restoreLatest() {
        guard !isWorking else { return }
        let inApp = defaults.bool(forKey: gameInAppKey)
        let bookmark = defaults.data(forKey: gameBookmarkKey)
        guard inApp || bookmark != nil else {
            errorMessage = "ยังไม่ได้เลือกโฟลเดอร์เกม"
            return
        }
        let sessions = ((try? fm.contentsOfDirectory(at: backupsURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        guard let latest = sessions.first else {
            errorMessage = "ไม่พบไฟล์สำรอง"
            return
        }
        isWorking = true
        progress = 0
        restoreSummary = nil
        installSummary = nil
        errorMessage = nil
        statusText = "กำลังคืนค่าไฟล์เดิม..."

        Task.detached(priority: .userInitiated) {
            var isStale = false
            var scopedURL: URL?
            defer { scopedURL?.stopAccessingSecurityScopedResource() }
            do {
                let fm = FileManager.default
                let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]

                var relGameRoot = ""
                if let data = try? Data(contentsOf: latest.appendingPathComponent("manifest.json")),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    relGameRoot = json["gameRoot"] as? String ?? ""
                }
                let gameRoot: URL
                if inApp {
                    let rel = relGameRoot.isEmpty ? (UserDefaults.standard.string(forKey: "gameRootRelativePath") ?? "") : relGameRoot
                    gameRoot = docs.appendingPathComponent(rel, isDirectory: true)
                } else {
                    guard let bookmark = bookmark else {
                        throw NSError(domain: "ModInstaller", code: 19, userInfo: [NSLocalizedDescriptionKey: "ไม่พบข้อมูลโฟลเดอร์เกม กรุณาเลือกโฟลเดอร์เกมใหม่"])
                    }
                    let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                    if picked.startAccessingSecurityScopedResource() {
                        scopedURL = picked
                    } else if (try? FileManager.default.contentsOfDirectory(at: picked, includingPropertiesForKeys: nil, options: [])) == nil {
                        throw NSError(domain: "ModInstaller", code: 25, userInfo: [NSLocalizedDescriptionKey: "iOS ไม่อนุญาตให้เข้าถึงโฟลเดอร์เกมที่บันทึกไว้ กรุณากด SELECT GAME FOLDER ใหม่"])
                    }
                    gameRoot = relGameRoot.isEmpty ? picked : picked.appendingPathComponent(relGameRoot, isDirectory: true)
                }
                guard fm.fileExists(atPath: gameRoot.path) else {
                    throw NSError(domain: "ModInstaller", code: 20, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์เกมสำหรับคืนค่า"])
                }

                let backupFilesDir = latest.appendingPathComponent("files", isDirectory: true)
                guard fm.fileExists(atPath: backupFilesDir.path) else {
                    throw NSError(domain: "ModInstaller", code: 21, userInfo: [NSLocalizedDescriptionKey: "ไม่พบไฟล์สำรองในชุดนี้"])
                }
                let all = try Self.collectFiles(root: backupFilesDir)
                let total = all.count
                var restored = 0
                var failed = 0
                for (index, item) in all.enumerated() {
                    let dest = gameRoot.appendingPathComponent(item.rel)
                    do {
                        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                        let data = try Data(contentsOf: item.url)
                        try data.write(to: dest, options: [])
                        restored += 1
                    } catch {
                        failed += 1
                    }
                    let p = Double(index + 1) / Double(max(total, 1))
                    await MainActor.run {
                        self.progress = p
                        self.statusText = "กำลังคืนค่า \(index + 1)/\(total) ไฟล์"
                    }
                }
                if failed == 0 {
                    try? fm.removeItem(at: latest)
                }
                let summary = RestoreSummary(restored: restored, failed: failed)
                await MainActor.run {
                    self.isWorking = false
                    self.progress = 1
                    self.restoreSummary = summary
                    self.statusText = failed == 0 ? "คืนค่าไฟล์เดิมสำเร็จ" : "คืนค่าเสร็จ แต่มีบางไฟล์ล้มเหลว"
                    self.refreshBackups()
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.isWorking = false
                    self.errorMessage = "คืนค่าไม่สำเร็จ: \(message)"
                    self.statusText = "คืนค่าไม่สำเร็จ"
                }
            }
        }
    }

    // MARK: - Helpers

    /// Returns an error when the app cannot read the picked folder.
    nonisolated static func accessError(for url: URL, scoped: Bool) -> NSError? {
        let fm = FileManager.default
        do {
            _ = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])
        } catch {
            let reason = scoped
                ? error.localizedDescription
                : "iOS ไม่อนุญาตให้แอปเข้าถึงโฟลเดอร์นี้"
            return NSError(domain: "ModInstaller", code: 33, userInfo: [NSLocalizedDescriptionKey: "อ่านโฟลเดอร์ '\(url.lastPathComponent)' ไม่ได้: \(reason)"])
        }
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue {
            return NSError(domain: "ModInstaller", code: 32, userInfo: [NSLocalizedDescriptionKey: "'\(url.lastPathComponent)' ไม่ใช่โฟลเดอร์"])
        }
        return nil
    }

    nonisolated static func existingFolders(in root: URL) -> [String] {
        let fm = FileManager.default
        var out: [String] = []
        for name in allFolderNames {
            var isDir: ObjCBool = false
            let p = root.appendingPathComponent(name, isDirectory: true).path
            if fm.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue {
                out.append(name)
            }
        }
        return out
    }

    /// Finds the folder that holds the main folders (Databin, Ages, AssetRefs, Prefab_Characters).
    /// Searches every subfolder up to 8 levels deep.
    nonisolated static func detectResourceRoot(_ url: URL) -> (root: URL, found: [String])? {
        let fm = FileManager.default
        var best: (root: URL, found: [String], score: Int, depth: Int)?
        var queue: [(URL, Int)] = [(url.standardizedFileURL, 0)]
        while !queue.isEmpty {
            let (dir, depth) = queue.removeFirst()
            let found = existingFolders(in: dir)
            let score = found.filter { requiredFolderNames.contains($0) }.count
            if score > 0 {
                if best == nil || score > best!.score || (score == best!.score && depth < best!.depth) {
                    best = (dir, found, score, depth)
                }
                if score == requiredFolderNames.count {
                    return (dir, found)
                }
            }
            if depth >= 8 { continue }
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                for item in items {
                    let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isDir { queue.append((item, depth + 1)) }
                }
            }
        }
        if let b = best { return (b.root, b.found) }
        return nil
    }

    nonisolated static func topLevelPreview(_ url: URL, limit: Int = 8) -> String {
        let fm = FileManager.default
        let items = ((try? fm.contentsOfDirectory(atPath: url.path)) ?? [])
            .filter { !$0.hasPrefix(".") }
            .sorted()
        if items.isEmpty { return "(ไม่มีอะไรอยู่ข้างใน)" }
        let list = items.prefix(limit).joined(separator: ", ")
        return items.count > limit ? list + ", ..." : list
    }

    nonisolated static func collectFiles(root: URL) throws -> [(rel: String, url: URL)] {
        let fm = FileManager.default
        var out: [(rel: String, url: URL)] = []
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
            return out
        }
        for case let url as URL in en {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { continue }
            let rel = Self.relativePath(of: url, from: root)
            if !rel.isEmpty { out.append((rel, url)) }
        }
        out.sort { $0.rel < $1.rel }
        return out
    }

    nonisolated static func relativePath(of url: URL, from base: URL) -> String {
        let b = base.standardizedFileURL.path
        var p = url.standardizedFileURL.path
        if p.hasPrefix(b) {
            p = String(p.dropFirst(b.count))
            while p.hasPrefix("/") { p.removeFirst() }
        } else {
            p = url.lastPathComponent
        }
        return p
    }

    nonisolated static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }
}

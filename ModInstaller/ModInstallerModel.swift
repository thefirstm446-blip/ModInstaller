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
    let added: Int
    let verified: Int
    let folderCount: Int
    let subfolderCount: Int
}

struct RestoreSummary: Identifiable, Sendable {
    let id = UUID()
    let restored: Int
    let failed: Int
}

/// One folder inside the allowed location that holds game folders.
struct GameCandidate: Identifiable, Sendable {
    /// Path relative to the folder the user picked. Empty means the picked folder itself.
    let display: String
    let found: [String]
    let missing: [String]
    let unreadable: [String]
    let score: Int
    var id: String { display.isEmpty ? "." : display }
    var label: String { display.isEmpty ? "(โฟลเดอร์ที่เลือก)" : display }
}

/// Result of the auto game detection scan on a folder the user allowed.
struct GameDetection: Sendable {
    enum State: Sendable { case found, incomplete, notFound }
    let state: State
    let root: URL?
    let found: [String]
    let missing: [String]
    let unreadable: [String]
    let candidates: [GameCandidate]
}

/// Data collected while the picked folder is checked inside its security scope.
struct GameScanResult: Sendable {
    var accessError: String?
    var candidates: [GameCandidate] = []
    var bookmark: Data?
    var scopedAccess = false
    var readable = false
    var writable = false
    var writeTested = false
    var writeError: String?
    var totalFiles = 0
    var preview = ""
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
    @Published var modFolderCount = 0
    @Published var modSubfolderCount = 0
    @Published var plannedReplace = 0
    @Published var plannedAdd = 0
    @Published var planReady = false
    @Published var gameName = ""
    @Published var gameReady = false
    @Published var gamePath = ""
    @Published var gameRootDisplay = ""
    @Published var gameFolders: [String] = []
    @Published var gameMissingFolders: [String] = []
    /// Game-like folders found when the picked location holds more than one.
    @Published var gameCandidates: [GameCandidate] = []
    /// Number of files inside the detected game folder.
    @Published var gameTotalFiles = 0
    /// Folder Picker test values. They stay visible even when the picked folder
    /// does not hold the game structure (for example a TEST folder).
    @Published var folderPickerReceived = false
    @Published var folderPickerName = ""
    @Published var folderPickerPath = ""
    @Published var folderScopeStatus = "-"
    @Published var folderReadStatus = "-"
    @Published var folderWriteStatus = "-"
    /// GAME FOUND / GAME STRUCTURE INCOMPLETE / GAME NOT FOUND / SCANNING...
    @Published var gameDetectionStatus = "GAME NOT FOUND"
    /// Text shown for GAME ACCESS STATUS.
    @Published var gameAccessStatus = "NO ACCESS"
    @Published var gameReadable = false
    @Published var gameWritable = false
    /// True when the game folder is linked through a saved security-scoped bookmark
    /// whose read and write access was checked on this launch.
    @Published var gameLinked = false
    @Published var gameLinkRestoring = false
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

    /// True when a game folder is selected, linked and readable.
    var gameConnected: Bool {
        gameReady && gameReadable && (gameInAppFolder || gameLinked)
    }

    /// Short summary for GAME STRUCTURE DETECTED.
    var gameStructureText: String {
        if gameFolders.isEmpty && gameMissingFolders.isEmpty { return "-" }
        let found = requiredFolderNames.filter { gameFolders.contains($0) }
        var text = "\(found.count)/\(requiredFolderNames.count)"
        if !found.isEmpty { text += " (" + found.joined(separator: ", ") + ")" }
        if !gameMissingFolders.isEmpty { text += " • ขาด: " + gameMissingFolders.joined(separator: ", ") }
        return text
    }

    var canInstall: Bool {
        guard modReady && gameReady && gameWritable && !isWorking else { return false }
        return gameInAppFolder || (gameLinked && defaults.data(forKey: gameBookmarkKey) != nil)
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
        let hasBookmark = defaults.data(forKey: gameBookmarkKey) != nil
        if !inApp && hasBookmark && !gameRootDisplay.isEmpty {
            // Saved security-scoped bookmark found. Check that it still works
            // before the app reports the folder as linked.
            gameReady = false
            gameLinked = false
            gameLinkRestoring = true
            gameDetectionStatus = "SCANNING..."
            statusText = "กำลังตรวจสอบสิทธิ์โฟลเดอร์เกมที่บันทึกไว้..."
            restoreLinkedFolder()
        } else if inApp && appFolderExists && !gameRootDisplay.isEmpty {
            gameReady = true
            gameReadable = true
            gameWritable = true
            gameDetectionStatus = "GAME FOUND"
            gameAccessStatus = "READ + WRITE OK"
            gameFolders = defaults.stringArray(forKey: "gameFolderList") ?? []
            gameMissingFolders = requiredFolderNames.filter { n in !gameFolders.contains(n) }
            if gameName.isEmpty { gameName = (gameRootDisplay as NSString).lastPathComponent }
            gameTotalFiles = Self.countFiles(root: documentsURL.appendingPathComponent(gameRootDisplay, isDirectory: true))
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
                let dirs = (try? Self.collectDirs(root: currentModURL)) ?? []
                modFolderCount = dirs.count
                modSubfolderCount = dirs.filter { $0.contains("/") }.count
            }
        }
        refreshBackups()
        refreshAppFolderListing()
        if gameReady && modReady { refreshPlan() }
    }

    // MARK: - Select MOD folder

    /// Reads a MOD folder (from the folder picker or from the app folder).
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
            try loadMod(from: detected.root, displayName: url.lastPathComponent, displayPath: detected.root.standardizedFileURL.path)
            if let bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
                defaults.set(bookmark, forKey: modBookmarkKey)
            }
        } catch {
            resetMod()
            errorMessage = "เลือก MOD ไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    /// Imports a MOD from a ZIP file. The ZIP is unpacked into app storage and
    /// every folder and file inside is kept with its original structure.
    func importModZip(url: URL) {
        guard !isWorking else { return }
        isWorking = true
        modReady = false
        errorMessage = nil
        installSummary = nil
        restoreSummary = nil
        statusText = "กำลังแตกไฟล์ ZIP..."
        let displayName = url.lastPathComponent

        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let tmp = docs.appendingPathComponent("ImportTmp", isDirectory: true)
            defer { try? fm.removeItem(at: tmp) }
            do {
                if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
                let count = try ZipArchive.extract(zipURL: url, to: tmp)
                guard count > 0 else {
                    throw NSError(domain: "ModInstaller", code: 5, userInfo: [NSLocalizedDescriptionKey: "ในไฟล์ ZIP ไม่มีไฟล์"])
                }
                guard let detected = Self.detectResourceRoot(tmp) else {
                    throw NSError(domain: "ModInstaller", code: 6, userInfo: [NSLocalizedDescriptionKey: "ไม่พบ Ages, AssetRefs, Databin หรือ Prefab_Characters ใน ZIP (พบ: \(Self.topLevelPreview(tmp)))"])
                }
                let container = detected.root
                await MainActor.run {
                    do {
                        try self.loadMod(from: container, displayName: displayName, displayPath: displayName)
                    } catch {
                        self.resetMod()
                        self.errorMessage = "นำเข้า MOD ไม่สำเร็จ: \(error.localizedDescription)"
                        self.statusText = "นำเข้า MOD ไม่สำเร็จ"
                    }
                    self.isWorking = false
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.isWorking = false
                    self.resetMod()
                    self.errorMessage = "นำเข้า MOD ไม่สำเร็จ: \(message)"
                    self.statusText = "นำเข้า MOD ไม่สำเร็จ"
                }
            }
        }
    }

    private func loadMod(from container: URL, displayName: String, displayPath: String) throws {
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
            let dirs = try Self.collectDirs(root: src)
            let dstRoot = currentModURL.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: dstRoot, withIntermediateDirectories: true)
            for d in dirs {
                try fm.createDirectory(at: dstRoot.appendingPathComponent(d), withIntermediateDirectories: true)
            }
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

        let allDirs = try Self.collectDirs(root: currentModURL)
        modName = displayName
        modPath = displayPath
        modFolders = stats
        modMissingFolders = requiredFolderNames.filter { name in !stats.contains(where: { $0.name == name }) }
        modTotalFiles = total
        modFolderCount = allDirs.count
        modSubfolderCount = allDirs.filter { $0.contains("/") }.count
        modReady = true
        defaults.set(modName, forKey: modNameKey)
        defaults.set(modPath, forKey: modPathKey)
        installSummary = nil
        restoreSummary = nil
        errorMessage = nil
        progress = 0
        replacedCount = 0
        totalToReplace = 0
        refreshPlan()
        statusText = "MOD พร้อม: \(total) ไฟล์ • \(modFolderCount) โฟลเดอร์ (\(modSubfolderCount) โฟลเดอร์ย่อย)"
    }

    private func resetMod() {
        modName = ""
        modPath = ""
        modReady = false
        modFolders = []
        modMissingFolders = []
        modTotalFiles = 0
        modFolderCount = 0
        modSubfolderCount = 0
        plannedReplace = 0
        plannedAdd = 0
        planReady = false
    }

    /// Counts, for the loaded MOD, how many files will replace an existing game file
    /// and how many are new files. Shown before install.
    func refreshPlan() {
        let inApp = defaults.bool(forKey: gameInAppKey)
        let bookmark = defaults.data(forKey: gameBookmarkKey)
        let relRoot = defaults.string(forKey: gameRootRelKey) ?? ""
        guard modReady, gameReady, inApp || bookmark != nil else {
            plannedReplace = 0
            plannedAdd = 0
            planReady = false
            return
        }
        planReady = false
        Task.detached(priority: .utility) {
            var isStale = false
            var scopedURL: URL?
            defer { scopedURL?.stopAccessingSecurityScopedResource() }
            let fm = FileManager.default
            let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let modRoot = docs.appendingPathComponent("CurrentMod", isDirectory: true)
            let gameRoot: URL
            if inApp {
                gameRoot = docs.appendingPathComponent(relRoot, isDirectory: true)
            } else {
                guard let b = bookmark,
                      let picked = try? URL(resolvingBookmarkData: b, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale) else { return }
                if picked.startAccessingSecurityScopedResource() { scopedURL = picked }
                gameRoot = relRoot.isEmpty ? picked : picked.appendingPathComponent(relRoot, isDirectory: true)
            }
            guard let files = try? Self.collectFiles(root: modRoot), !files.isEmpty else { return }
            var replace = 0
            var add = 0
            for f in files {
                var isDir: ObjCBool = false
                let dst = gameRoot.appendingPathComponent(f.rel)
                if fm.fileExists(atPath: dst.path, isDirectory: &isDir), !isDir.boolValue {
                    replace += 1
                } else {
                    add += 1
                }
            }
            let r = replace
            let a = add
            await MainActor.run {
                guard self.modReady && self.gameReady else { return }
                self.plannedReplace = r
                self.plannedAdd = a
                self.planReady = true
            }
        }
    }

    // MARK: - Select Game folder

    /// Resolves the saved security-scoped bookmark, checks read and write access
    /// with the real folder, and links it again when it works. When the access is
    /// gone the app asks the user to select the folder again.
    /// Main SCAN GAME FOLDER action. When a saved bookmark still works, the app
    /// scans the saved location at once. Returns false when the app must open the
    /// folder picker to get permission from the user.
    @discardableResult
    func scanGameFolder() -> Bool {
        guard !isWorking else { return true }
        if defaults.data(forKey: gameBookmarkKey) != nil {
            gameLinkRestoring = true
            gameDetectionStatus = "SCANNING..."
            statusText = "กำลังสแกนโฟลเดอร์เกมจากตำแหน่งที่บันทึกไว้..."
            restoreLinkedFolder()
            return true
        }
        return false
    }

    /// Resolves the saved security-scoped bookmark, checks read and write access
    /// with the real folder, and runs game detection on it again.
    func restoreLinkedFolder() {
        guard let bookmark = defaults.data(forKey: gameBookmarkKey) else { return }
        let relRoot = defaults.string(forKey: gameRootRelKey) ?? ""
        gameLinkRestoring = true
        Task.detached(priority: .userInitiated) {
            var isStale = false
            var scopedURL: URL?
            defer { scopedURL?.stopAccessingSecurityScopedResource() }
            do {
                let fm = FileManager.default
                let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                let pickedScoped = picked.startAccessingSecurityScopedResource()
                if pickedScoped { scopedURL = picked }
                let pickedName = picked.lastPathComponent
                let pickedPath = picked.path
                guard (try? fm.contentsOfDirectory(at: picked, includingPropertiesForKeys: nil, options: [])) != nil else {
                    throw NSError(domain: "ModInstaller", code: 41, userInfo: [NSLocalizedDescriptionKey: "iOS ไม่อนุญาตให้เข้าถึงโฟลเดอร์เกมที่บันทึกไว้ (สิทธิ์หมดอายุหรือถูกยกเลิก) กรุณากด SCAN GAME FOLDER ใหม่"])
                }
                let gameRoot = relRoot.isEmpty ? picked : picked.appendingPathComponent(relRoot, isDirectory: true)
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: gameRoot.path, isDirectory: &isDir), isDir.boolValue else {
                    throw NSError(domain: "ModInstaller", code: 42, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์เกมในตำแหน่งที่บันทึกไว้ กรุณากด SCAN GAME FOLDER ใหม่"])
                }
                let detection = Self.detectGame(gameRoot)
                guard detection.state == .found, let root = detection.root else {
                    throw NSError(domain: "ModInstaller", code: 43, userInfo: [NSLocalizedDescriptionKey: "โฟลเดอร์ที่บันทึกไว้ไม่มีโครงสร้างเกมครบแล้ว กรุณากด SELECT GAME FOLDER ใหม่"])
                }
                let totalFiles = Self.countFiles(root: root)
                // Real write test before the app reports the link as ready.
                var writable = true
                var writeError: String?
                do { try Self.probeWrite(root) } catch {
                    writable = false
                    writeError = error.localizedDescription
                }
                var fresh: Data?
                if isStale {
                    fresh = try? picked.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
                }
                let found = detection.found
                await MainActor.run {
                    if let fresh { self.defaults.set(fresh, forKey: self.gameBookmarkKey) }
                    self.folderPickerReceived = true
                    self.folderPickerName = pickedName
                    self.folderPickerPath = pickedPath
                    self.folderScopeStatus = pickedScoped ? "GRANTED" : "NOT GRANTED"
                    self.folderReadStatus = "READ OK"
                    self.folderWriteStatus = writable ? "WRITE OK" : "WRITE ACCESS DENIED"
                    self.gameLinkRestoring = false
                    self.gameLinked = true
                    self.gameReady = true
                    self.gameReadable = true
                    self.gameWritable = writable
                    self.gameDetectionStatus = "GAME FOUND"
                    self.gameAccessStatus = writable ? "READ + WRITE OK" : "WRITE ACCESS DENIED"
                    self.gameFolders = found
                    self.gameMissingFolders = []
                    self.gameCandidates = []
                    self.gameTotalFiles = totalFiles
                    if writable {
                        self.statusText = "GAME FOLDER CONNECTED • GAME FOUND: \(self.gameRootDisplay)"
                        self.errorMessage = nil
                    } else {
                        self.statusText = "WRITE ACCESS DENIED: \(self.gameRootDisplay)"
                        self.errorMessage = "WRITE ACCESS DENIED: \(writeError ?? "ไม่มีสิทธิ์เขียนในโฟลเดอร์เกม")"
                    }
                    self.refreshPlan()
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.gameLinkRestoring = false
                    self.gameLinked = false
                    self.gameReady = false
                    self.gameReadable = false
                    self.gameWritable = false
                    self.gameDetectionStatus = "GAME NOT FOUND"
                    self.gameAccessStatus = "NO ACCESS"
                    self.gameCandidates = []
                    self.gameTotalFiles = 0
                    self.folderScopeStatus = "NOT GRANTED"
                    self.folderReadStatus = "READ ACCESS DENIED"
                    self.folderWriteStatus = "-"
                    self.defaults.removeObject(forKey: self.gameBookmarkKey)
                    self.statusText = "โฟลเดอร์เกมที่บันทึกไว้ใช้ไม่ได้แล้ว กรุณากด SCAN GAME FOLDER ใหม่"
                    self.errorMessage = "ลิงก์โฟลเดอร์เกมใช้ไม่ได้: \(message)"
                }
            }
        }
    }

    /// Scans a folder the user allowed through the native folder picker.
    /// The work runs in the background. It checks real read access, finds every
    /// folder that looks like the game structure, counts files and proves write
    /// access before the app reports the folder as connected.
    func scanGame(url: URL) {
        guard !isWorking else { return }
        errorMessage = nil
        installSummary = nil
        restoreSummary = nil
        gameCandidates = []
        gameTotalFiles = 0
        folderPickerReceived = true
        folderPickerName = url.lastPathComponent
        folderPickerPath = url.path
        folderScopeStatus = "CHECKING..."
        folderReadStatus = "CHECKING..."
        folderWriteStatus = "-"
        gameLinkRestoring = true
        gameDetectionStatus = "SCANNING..."
        gameAccessStatus = "CHECKING..."
        statusText = "กำลังตรวจสอบโฟลเดอร์ '\(url.lastPathComponent)'..."
        let pickedName = url.lastPathComponent
        let pickedPath = url.path
        Task.detached(priority: .userInitiated) {
            let result = Self.inspectPickedFolder(url: url)
            await MainActor.run {
                self.applyScanResult(result, pickedName: pickedName, pickedPath: pickedPath)
            }
        }
    }

    /// Runs inside the security scope of the picked URL and stops the scope
    /// only after every read, write test and bookmark operation is done.
    nonisolated static func inspectPickedFolder(url: URL) -> GameScanResult {
        var result = GameScanResult()
        let scoped = url.startAccessingSecurityScopedResource()
        result.scopedAccess = scoped
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let denied = accessError(for: url, scoped: scoped) {
            result.accessError = denied.localizedDescription
            return result
        }
        result.readable = true
        let candidates = detectGameCandidates(url)
        result.candidates = candidates
        result.preview = topLevelPreview(url)
        let testRoot: URL
        if let best = candidates.first, best.score == requiredFolderNames.count {
            // Save the bookmark of the folder the user allowed while the scope is active.
            result.bookmark = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            testRoot = best.display.isEmpty ? url : url.appendingPathComponent(best.display, isDirectory: true)
            result.totalFiles = countFiles(root: testRoot)
        } else {
            // TEST folder or incomplete game folder: still test write access on
            // the picked folder so read and write results are reported separately.
            testRoot = url
        }
        do {
            try probeWrite(testRoot)
            result.writable = true
        } catch {
            result.writable = false
            result.writeError = error.localizedDescription
        }
        result.writeTested = true
        return result
    }

    private func applyScanResult(_ r: GameScanResult, pickedName: String, pickedPath: String) {
        gameLinkRestoring = false
        gameCandidates = []
        gameTotalFiles = 0
        folderPickerReceived = true
        folderPickerName = pickedName
        folderPickerPath = pickedPath
        folderScopeStatus = r.scopedAccess ? "GRANTED" : "NOT GRANTED"
        folderReadStatus = r.readable ? "READ OK" : "READ ACCESS DENIED"
        folderWriteStatus = r.writeTested ? (r.writable ? "WRITE OK" : "WRITE ACCESS DENIED") : "-"
        let pickerReport = "\nSELECTED FOLDER: \(pickedName)\nSECURITY-SCOPED ACCESS: \(folderScopeStatus)\nREAD TEST: \(folderReadStatus)\nWRITE TEST: \(folderWriteStatus)"
        if let access = r.accessError {
            clearGameState(status: "READ ACCESS DENIED", access: "READ ACCESS DENIED")
            statusText = "READ ACCESS DENIED: \(pickedName)"
            errorMessage = "READ ACCESS DENIED: \(access)" + pickerReport
            return
        }
        let candidates = r.candidates
        guard let best = candidates.first else {
            clearGameState(status: "GAME NOT FOUND", access: "NO GAME FOLDER")
            statusText = "FOLDER RECEIVED: \(pickedName) • GAME NOT FOUND"
            errorMessage = "GAME NOT FOUND: ไม่พบ Ages, AssetRefs, Databin หรือ Prefab_Characters ใน '\(pickedName)' (พบ: \(r.preview))" + pickerReport
            return
        }
        if best.score < requiredFolderNames.count {
            clearGameState(status: "GAME STRUCTURE INCOMPLETE", access: "INCOMPLETE")
            gameName = pickedName
            gamePath = pickedPath
            gameRootDisplay = best.display.isEmpty ? pickedName : pickedName + "/" + best.display
            gameFolders = best.found + best.unreadable
            gameMissingFolders = best.missing + best.unreadable
            let missing = best.missing.isEmpty ? "-" : best.missing.joined(separator: ", ")
            let unreadable = best.unreadable.isEmpty ? "" : " • อ่านไฟล์ไม่ได้: \(best.unreadable.joined(separator: ", "))"
            statusText = "GAME STRUCTURE INCOMPLETE: \(pickedName)"
            errorMessage = "GAME STRUCTURE INCOMPLETE: ขาด \(missing)\(unreadable) ใน '\(pickedName)'" + pickerReport
            return
        }
        if candidates.count > 1 {
            // More than one folder looks like the game folder. Let the user confirm.
            clearGameState(status: "CONFIRM GAME FOLDER", access: "WAITING FOR CONFIRMATION")
            gameCandidates = candidates
            gameName = pickedName
            gamePath = pickedPath
            gameRootDisplay = pickedName
            if let bookmark = r.bookmark {
                defaults.set(bookmark, forKey: gameBookmarkKey)
                defaults.set(best.display, forKey: gameRootRelKey)
                defaults.set(false, forKey: gameInAppKey)
                defaults.set(pickedName, forKey: gameNameKey)
                defaults.set(pickedPath, forKey: gamePathKey)
            }
            statusText = "พบหลายตำแหน่งที่ใกล้เคียงกัน กรุณายืนยันตำแหน่งเกมที่ถูกต้อง\nWRITE TEST: \(folderWriteStatus)"
            return
        }
        // One clean game folder: connect it.
        let display = best.display.isEmpty ? pickedName : pickedName + "/" + best.display
        applyGame(name: pickedName, rootRel: best.display, path: pickedPath, display: display, found: best.found, bookmark: r.bookmark, inApp: false)
        gameDetectionStatus = "GAME FOUND"
        gameMissingFolders = []
        gameReadable = true
        gameTotalFiles = r.totalFiles
        installSummary = nil
        restoreSummary = nil
        if r.writable {
            gameWritable = true
            gameAccessStatus = "READ + WRITE OK"
            statusText = "GAME FOLDER CONNECTED • GAME FOUND: \(display) • READ OK • WRITE OK"
        } else {
            gameWritable = false
            gameAccessStatus = "WRITE ACCESS DENIED"
            statusText = "WRITE ACCESS DENIED: \(display)"
            errorMessage = "WRITE ACCESS DENIED: \(r.writeError ?? "ไม่มีสิทธิ์เขียนในโฟลเดอร์เกม")" + pickerReport
        }
        refreshPlan()
    }

    /// Clears the game state when a new scan is not accepted. The app must not
    /// keep an old GAME FOUND state for a folder that was not accepted.
    private func clearGameState(status: String, access: String) {
        gameReady = false
        gameLinked = false
        gameReadable = false
        gameWritable = false
        gameDetectionStatus = status
        gameAccessStatus = access
        gameFolders = []
        gameMissingFolders = []
        gameCandidates = []
        gameTotalFiles = 0
        gameName = ""
        gamePath = ""
        gameRootDisplay = ""
        statusText = status
        refreshPlan()
    }

    /// Uses the folder the user confirmed when the picked location holds more
    /// than one game-like folder.
    func confirmGameCandidate(_ candidate: GameCandidate) {
        guard !isWorking, !gameLinkRestoring else { return }
        guard let bookmark = defaults.data(forKey: gameBookmarkKey) else {
            errorMessage = "ไม่พบโฟลเดอร์เกมที่เลือกไว้ กรุณากด SELECT GAME FOLDER ใหม่"
            return
        }
        gameLinkRestoring = true
        gameCandidates = []
        errorMessage = nil
        statusText = "กำลังตรวจสอบโฟลเดอร์ที่เลือก..."
        Task.detached(priority: .userInitiated) {
            var isStale = false
            var scopedURL: URL?
            defer { scopedURL?.stopAccessingSecurityScopedResource() }
            do {
                let fm = FileManager.default
                let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                let pickedScoped = picked.startAccessingSecurityScopedResource()
                if pickedScoped { scopedURL = picked }
                let pickedName = picked.lastPathComponent
                let pickedPath = picked.path
                let root = candidate.display.isEmpty ? picked : picked.appendingPathComponent(candidate.display, isDirectory: true)
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue else {
                    throw NSError(domain: "ModInstaller", code: 44, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์ที่เลือก กรุณากด SELECT GAME FOLDER ใหม่"])
                }
                let totalFiles = Self.countFiles(root: root)
                var writable = true
                var writeError: String?
                do { try Self.probeWrite(root) } catch {
                    writable = false
                    writeError = error.localizedDescription
                }
                let display = candidate.display.isEmpty ? pickedName : pickedName + "/" + candidate.display
                let found = candidate.found
                let missing = candidate.missing + candidate.unreadable
                let rel = candidate.display
                await MainActor.run {
                    self.folderPickerReceived = true
                    self.folderPickerName = pickedName
                    self.folderPickerPath = pickedPath
                    self.folderScopeStatus = pickedScoped ? "GRANTED" : "NOT GRANTED"
                    self.folderReadStatus = "READ OK"
                    self.folderWriteStatus = writable ? "WRITE OK" : "WRITE ACCESS DENIED"
                    self.gameLinkRestoring = false
                    self.defaults.set(rel, forKey: self.gameRootRelKey)
                    self.defaults.set(false, forKey: self.gameInAppKey)
                    self.defaults.set(found, forKey: "gameFolderList")
                    self.gameName = pickedName
                    self.gamePath = pickedPath
                    self.gameRootDisplay = display
                    self.gameFolders = found
                    self.gameMissingFolders = missing
                    self.gameCandidates = []
                    self.gameReady = true
                    self.gameLinked = true
                    self.gameReadable = true
                    self.gameWritable = writable
                    self.gameDetectionStatus = "GAME FOUND"
                    self.gameAccessStatus = writable ? "READ + WRITE OK" : "WRITE ACCESS DENIED"
                    self.gameTotalFiles = totalFiles
                    self.installSummary = nil
                    self.restoreSummary = nil
                    if writable {
                        self.statusText = "GAME FOLDER CONNECTED • GAME FOUND: \(display)"
                        self.errorMessage = nil
                    } else {
                        self.statusText = "WRITE ACCESS DENIED: \(display)"
                        self.errorMessage = "WRITE ACCESS DENIED: \(writeError ?? "ไม่มีสิทธิ์เขียนในโฟลเดอร์เกม")"
                    }
                    self.refreshPlan()
                }
            } catch {
                let message = error.localizedDescription
                await MainActor.run {
                    self.gameLinkRestoring = false
                    self.gameLinked = false
                    self.gameReady = false
                    self.gameReadable = false
                    self.gameWritable = false
                    self.gameDetectionStatus = "GAME NOT FOUND"
                    self.gameAccessStatus = "NO ACCESS"
                    self.folderScopeStatus = "NOT GRANTED"
                    self.folderReadStatus = "READ ACCESS DENIED"
                    self.folderWriteStatus = "-"
                    self.defaults.removeObject(forKey: self.gameBookmarkKey)
                    self.statusText = "โฟลเดอร์เกมที่เลือกใช้ไม่ได้ กรุณากด SELECT GAME FOLDER ใหม่"
                    self.errorMessage = "เชื่อมต่อโฟลเดอร์เกมไม่สำเร็จ: \(message)"
                }
            }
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
        gameLinked = !inApp
        gameDetectionStatus = "GAME FOUND"
        gameReadable = true
        gameWritable = true
        gameAccessStatus = "READ + WRITE OK"
        gameCandidates = []
        let missing = requiredFolderNames.filter { n in !found.contains(n) }
        gameMissingFolders = missing
        let prefix = inApp ? "" : "GAME FOLDER CONNECTED • "
        if missing.isEmpty {
            statusText = prefix + "GAME FOUND: \(display)"
        } else {
            statusText = prefix + "GAME STRUCTURE INCOMPLETE (ขาด: \(missing.joined(separator: ", ")))"
        }
        refreshPlan()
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
                gameTotalFiles = Self.countFiles(root: detected.root)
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
        guard gameReady, inApp || gameLinked else {
            errorMessage = "โฟลเดอร์เกมยังไม่พร้อม กรุณากด SCAN GAME FOLDER ใหม่"
            return
        }
        guard gameWritable || inApp else {
            errorMessage = "WRITE ACCESS DENIED: ไม่มีสิทธิ์เขียนในโฟลเดอร์เกม"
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
        let folderCount = modFolderCount
        let subfolderCount = modSubfolderCount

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
                        throw NSError(domain: "ModInstaller", code: 15, userInfo: [NSLocalizedDescriptionKey: "iOS ไม่อนุญาตให้เข้าถึงโฟลเดอร์เกมที่บันทึกไว้ กรุณากด SCAN GAME FOLDER ใหม่"])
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
                // Check write permission before any file is touched.
                try Self.probeWrite(gameRoot)

                let files = try Self.collectFiles(root: modRoot)
                let total = files.count
                if total == 0 {
                    throw NSError(domain: "ModInstaller", code: 12, userInfo: [NSLocalizedDescriptionKey: "ไม่พบไฟล์ในโฟลเดอร์ MOD"])
                }
                let modDirs = (try? Self.collectDirs(root: modRoot)) ?? []

                // Match by relative path: same path replaces the game file, a new path adds a file.
                var toReplace: [(rel: String, src: URL, dst: URL)] = []
                var toAdd: [(rel: String, src: URL, dst: URL)] = []
                for f in files {
                    let dst = gameRoot.appendingPathComponent(f.rel)
                    var destIsDir: ObjCBool = false
                    if fm.fileExists(atPath: dst.path, isDirectory: &destIsDir) {
                        if destIsDir.boolValue {
                            throw NSError(domain: "ModInstaller", code: 17, userInfo: [NSLocalizedDescriptionKey: "ติดตั้งไม่ได้: \(f.rel) ปลายทางเป็นโฟลเดอร์ ไม่ใช่ไฟล์"])
                        }
                        toReplace.append((f.rel, f.url, dst))
                    } else {
                        toAdd.append((f.rel, f.url, dst))
                    }
                }

                // Backup original files before overwriting.
                let session = Self.timestamp()
                let backupDir = docs.appendingPathComponent("Backups", isDirectory: true).appendingPathComponent(session, isDirectory: true)
                let backupFilesDir = backupDir.appendingPathComponent("files", isDirectory: true)
                try fm.createDirectory(at: backupFilesDir, withIntermediateDirectories: true)
                var backedUp: [String] = []
                do {
                    for item in toReplace {
                        let b = backupFilesDir.appendingPathComponent(item.rel)
                        try fm.createDirectory(at: b.deletingLastPathComponent(), withIntermediateDirectories: true)
                        let original = try Self.coordinatedRead(item.dst)
                        try original.write(to: b, options: [])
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
                    "added": toAdd.map { $0.rel },
                    "createdAt": ISO8601DateFormatter().string(from: Date())
                ]
                if let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) {
                    try? data.write(to: backupDir.appendingPathComponent("manifest.json"))
                }

                // Keep the MOD folder structure: create every folder before writing files.
                for d in modDirs {
                    try Self.coordinatedCreateDirectory(gameRoot.appendingPathComponent(d))
                }

                let plan: [(rel: String, src: URL, dst: URL, isReplace: Bool)] =
                    toReplace.map { ($0.rel, $0.src, $0.dst, true) }
                    + toAdd.map { ($0.rel, $0.src, $0.dst, false) }
                await MainActor.run {
                    self.totalToReplace = toReplace.count
                    self.plannedReplace = toReplace.count
                    self.plannedAdd = toAdd.count
                    self.planReady = true
                    self.statusText = "กำลังติดตั้ง \(total) ไฟล์..."
                }

                var replaced = 0
                var added = 0
                var verified = 0
                var failures: [String] = []
                var writtenAdded: [(rel: String, dst: URL)] = []
                for (index, item) in plan.enumerated() {
                    do {
                        let data = try Data(contentsOf: item.src)
                        try Self.coordinatedWrite(data, to: item.dst)
                        if !item.isReplace { writtenAdded.append((item.rel, item.dst)) }
                        let written = try Self.coordinatedRead(item.dst)
                        if written == data {
                            verified += 1
                        } else {
                            failures.append("\(item.rel): ตรวจสอบไม่ตรงกับไฟล์ MOD")
                        }
                        if item.isReplace { replaced += 1 } else { added += 1 }
                    } catch {
                        failures.append("\(item.rel): \(error.localizedDescription)")
                    }
                    let done = index + 1
                    let p = Double(done) / Double(max(plan.count, 1))
                    await MainActor.run {
                        self.progress = p
                        self.replacedCount = done
                        self.statusText = "กำลังติดตั้ง \(done)/\(plan.count) ไฟล์"
                    }
                }

                if !failures.isEmpty || verified != plan.count {
                    // Roll back: restore backups, remove files that were newly added.
                    var rollbackFailed = 0
                    for item in toReplace {
                        let b = backupFilesDir.appendingPathComponent(item.rel)
                        if let data = try? Data(contentsOf: b), (try? Self.coordinatedWrite(data, to: item.dst)) != nil {
                            // restored
                        } else {
                            rollbackFailed += 1
                        }
                    }
                    for item in writtenAdded {
                        if (try? Self.coordinatedRemove(item.dst)) == nil {
                            rollbackFailed += 1
                        }
                    }
                    if rollbackFailed == 0 {
                        try? fm.removeItem(at: backupDir)
                    }
                    let first = failures.prefix(5).joined(separator: "\n")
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

                let summary = InstallSummary(
                    total: total,
                    replaced: replaced,
                    added: added,
                    verified: verified,
                    folderCount: folderCount,
                    subfolderCount: subfolderCount
                )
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
                        throw NSError(domain: "ModInstaller", code: 25, userInfo: [NSLocalizedDescriptionKey: "iOS ไม่อนุญาตให้เข้าถึงโฟลเดอร์เกมที่บันทึกไว้ กรุณากด SCAN GAME FOLDER ใหม่"])
                    }
                    gameRoot = relGameRoot.isEmpty ? picked : picked.appendingPathComponent(relGameRoot, isDirectory: true)
                }
                guard fm.fileExists(atPath: gameRoot.path) else {
                    throw NSError(domain: "ModInstaller", code: 20, userInfo: [NSLocalizedDescriptionKey: "ไม่พบโฟลเดอร์เกมสำหรับคืนค่า"])
                }
                // Real write test before restoring files.
                try Self.probeWrite(gameRoot)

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
                        let data = try Data(contentsOf: item.url)
                        try Self.coordinatedWrite(data, to: dest)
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

    /// Writes and removes a small probe file to prove the app can write in this folder.
    nonisolated static func probeWrite(_ root: URL) throws {
        let probe = root.appendingPathComponent(".lunyx_write_test_\(UUID().uuidString.prefix(8))")
        do {
            try coordinatedWrite(Data([0x4c, 0x75]), to: probe)
            try? coordinatedRemove(probe)
        } catch {
            throw NSError(domain: "ModInstaller", code: 34, userInfo: [NSLocalizedDescriptionKey: "WRITE ACCESS DENIED: ไม่มีสิทธิ์เขียนในโฟลเดอร์ '\(root.lastPathComponent)': \(error.localizedDescription)"])
        }
    }

    // MARK: - Coordinated access for files outside the app (NSFileCoordinator)

    nonisolated static func coordinatedRead(_ url: URL) throws -> Data {
        var coordError: NSError?
        var result: Result<Data, Error>?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { target in
            result = Result { try Data(contentsOf: target) }
        }
        if let e = coordError { throw e }
        guard let r = result else {
            throw NSError(domain: "ModInstaller", code: 50, userInfo: [NSLocalizedDescriptionKey: "อ่านไฟล์ '\(url.lastPathComponent)' ไม่สำเร็จ"])
        }
        return try r.get()
    }

    nonisolated static func coordinatedWrite(_ data: Data, to url: URL) throws {
        let fm = FileManager.default
        var coordError: NSError?
        var thrown: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: [], error: &coordError) { target in
            do {
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: target, options: [])
            } catch { thrown = error }
        }
        if let e = coordError { throw e }
        if let t = thrown { throw t }
    }

    nonisolated static func coordinatedCreateDirectory(_ url: URL) throws {
        let fm = FileManager.default
        var coordError: NSError?
        var thrown: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: [], error: &coordError) { target in
            do { try fm.createDirectory(at: target, withIntermediateDirectories: true) } catch { thrown = error }
        }
        if let e = coordError { throw e }
        if let t = thrown { throw t }
    }

    nonisolated static func coordinatedRemove(_ url: URL) throws {
        let fm = FileManager.default
        var coordError: NSError?
        var thrown: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { target in
            do {
                if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            } catch { thrown = error }
        }
        if let e = coordError { throw e }
        if let t = thrown { throw t }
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

    /// Finds every folder inside the allowed location that holds one or more of
    /// the game folders (Ages, AssetRefs, Databin, Prefab_Characters). Searches
    /// 8 levels deep. A folder counts as found only when a file inside it can
    /// really be opened for reading.
    nonisolated static func detectGameCandidates(_ url: URL) -> [GameCandidate] {
        let fm = FileManager.default
        var out: [GameCandidate] = []
        var queue: [(URL, Int)] = [(url.standardizedFileURL, 0)]
        while !queue.isEmpty {
            let (dir, depth) = queue.removeFirst()
            let requiredPresent = existingFolders(in: dir).filter { requiredFolderNames.contains($0) }
            if !requiredPresent.isEmpty {
                var found: [String] = []
                var unreadable: [String] = []
                for name in requiredFolderNames where requiredPresent.contains(name) {
                    if folderHasReadableFile(dir.appendingPathComponent(name, isDirectory: true)) {
                        found.append(name)
                    } else {
                        unreadable.append(name)
                    }
                }
                let missing = requiredFolderNames.filter { !requiredPresent.contains($0) }
                out.append(GameCandidate(
                    display: relativePath(of: dir, from: url),
                    found: found,
                    missing: missing,
                    unreadable: unreadable,
                    score: found.count
                ))
            }
            if depth >= 8 { continue }
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                for item in items {
                    let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isDir { queue.append((item, depth + 1)) }
                }
            }
        }
        return out.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            let ad = a.display.isEmpty ? 0 : a.display.split(separator: "/").count
            let bd = b.display.isEmpty ? 0 : b.display.split(separator: "/").count
            if ad != bd { return ad < bd }
            return a.display < b.display
        }
    }

    /// Auto game detection result for one folder. The best candidate is used
    /// as the game folder only when all 4 required folders hold readable files.
    nonisolated static func detectGame(_ url: URL) -> GameDetection {
        let candidates = detectGameCandidates(url)
        if let best = candidates.first, best.score == requiredFolderNames.count {
            let root = best.display.isEmpty ? url : url.appendingPathComponent(best.display, isDirectory: true)
            return GameDetection(state: .found, root: root, found: best.found, missing: [], unreadable: [], candidates: candidates)
        }
        if let best = candidates.first {
            return GameDetection(state: .incomplete, root: nil, found: best.found, missing: best.missing, unreadable: best.unreadable, candidates: candidates)
        }
        return GameDetection(state: .notFound, root: nil, found: [], missing: requiredFolderNames, unreadable: [], candidates: [])
    }

    /// Counts all files inside a folder, at every depth.
    nonisolated static func countFiles(root: URL) -> Int {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return 0 }
        var count = 0
        for case let url as URL in en {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if !isDir { count += 1 }
        }
        return count
    }

    /// True when the folder holds at least one file the app can open for reading.
    nonisolated static func folderHasReadableFile(_ dir: URL) -> Bool {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return false }
        var checked = 0
        for case let url as URL in en {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { continue }
            checked += 1
            if let handle = try? FileHandle(forReadingFrom: url) {
                try? handle.close()
                return true
            }
            if checked >= 3 { break }
        }
        return false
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

    /// All folders under `root` (relative paths), at every depth.
    nonisolated static func collectDirs(root: URL) throws -> [String] {
        let fm = FileManager.default
        var out: [String] = []
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
            return out
        }
        for case let url as URL in en {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if !isDir { continue }
            let rel = Self.relativePath(of: url, from: root)
            if !rel.isEmpty { out.append(rel) }
        }
        out.sort()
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

import Foundation
import SwiftUI

struct InstallSummary: Identifiable, Sendable {
    let id = UUID()
    let total: Int
    let replaced: Int
    let added: Int
    let failed: Int
    let unmatched: [String]
}

struct RestoreSummary: Identifiable, Sendable {
    let id = UUID()
    let restored: Int
    let failed: Int
}

@MainActor
final class ModInstallerModel: ObservableObject {
    @Published var modName = ""
    @Published var fileCount = 0
    @Published var folderCount = 0
    @Published var gameName = ""
    @Published var progress: Double = 0
    @Published var isWorking = false
    @Published var statusText = "เลือกโฟลเดอร์ MOD และโฟลเดอร์เกมก่อนครับ"
    @Published var errorMessage: String?
    @Published var installSummary: InstallSummary?
    @Published var restoreSummary: RestoreSummary?
    @Published var backupCount = 0

    private let fm = FileManager.default
    private let defaults = UserDefaults.standard
    private let gameBookmarkKey = "gameFolderBookmark"
    private let gameNameKey = "gameFolderName"
    private let modNameKey = "modName"
    private var modRootURL: URL?

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var currentModURL: URL {
        documentsURL.appendingPathComponent("CurrentMod", isDirectory: true)
    }

    var backupsURL: URL {
        documentsURL.appendingPathComponent("Backups", isDirectory: true)
    }

    var canInstall: Bool {
        modRootURL != nil && !isWorking && defaults.data(forKey: gameBookmarkKey) != nil
    }

    init() {
        gameName = defaults.string(forKey: gameNameKey) ?? ""
        if fm.fileExists(atPath: currentModURL.path) {
            modRootURL = currentModURL
            if let counts = try? Self.countItems(root: currentModURL), counts.files > 0 {
                fileCount = counts.files
                folderCount = counts.dirs
                modName = defaults.string(forKey: modNameKey) ?? "MOD"
            }
        }
        refreshBackups()
    }

    // MARK: - Select MOD folder

    func selectMod(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            if fm.fileExists(atPath: currentModURL.path) {
                try fm.removeItem(at: currentModURL)
            }
            try fm.createDirectory(at: currentModURL, withIntermediateDirectories: true)
            guard let en = fm.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
                throw NSError(domain: "ModInstaller", code: 1, userInfo: [NSLocalizedDescriptionKey: "อ่านโฟลเดอร์ MOD ไม่ได้"])
            }
            var files = 0
            var dirs = 0
            for case let item as URL in en {
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let rel = Self.relativePath(of: item, from: url)
                if rel.isEmpty { continue }
                let dst = currentModURL.appendingPathComponent(rel)
                if isDir {
                    dirs += 1
                    try fm.createDirectory(at: dst, withIntermediateDirectories: true)
                } else {
                    files += 1
                    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
                    try fm.copyItem(at: item, to: dst)
                }
            }
            modName = url.lastPathComponent
            fileCount = files
            folderCount = dirs
            modRootURL = currentModURL
            defaults.set(modName, forKey: modNameKey)
            installSummary = nil
            restoreSummary = nil
            errorMessage = nil
            progress = 0
            statusText = "ตรวจสอบ MOD แล้ว: \(files) ไฟล์, \(dirs) โฟลเดอร์"
        } catch {
            modName = ""
            fileCount = 0
            folderCount = 0
            modRootURL = nil
            errorMessage = "เลือก MOD ไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    // MARK: - Select Game folder

    func selectGame(url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            defaults.set(bookmark, forKey: gameBookmarkKey)
            defaults.set(url.lastPathComponent, forKey: gameNameKey)
            gameName = url.lastPathComponent
            errorMessage = nil
            statusText = "เลือกโฟลเดอร์เกมแล้ว: \(gameName)"
        } catch {
            errorMessage = "บันทึกโฟลเดอร์เกมไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    // MARK: - Install

    func install() {
        guard !isWorking, let modRoot = modRootURL else { return }
        guard let bookmark = defaults.data(forKey: gameBookmarkKey) else {
            errorMessage = "ยังไม่ได้เลือกโฟลเดอร์เกม"
            return
        }
        isWorking = true
        progress = 0
        installSummary = nil
        restoreSummary = nil
        errorMessage = nil
        statusText = "กำลังเตรียมติดตั้ง..."

        Task.detached(priority: .userInitiated) {
            var isStale = false
            do {
                let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                let scoped = picked.startAccessingSecurityScopedResource()
                defer { if scoped { picked.stopAccessingSecurityScopedResource() } }

                let fm = FileManager.default
                let gameRoot = Self.resolveGameRoot(picked)
                let relGameRoot = Self.relativePath(of: gameRoot, from: picked)
                let files = try Self.collectFiles(root: modRoot)
                let total = files.count
                if total == 0 {
                    throw NSError(domain: "ModInstaller", code: 2, userInfo: [NSLocalizedDescriptionKey: "ไม่พบไฟล์ใน MOD"])
                }

                let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let session = Self.timestamp()
                let backupDir = docs.appendingPathComponent("Backups", isDirectory: true).appendingPathComponent(session, isDirectory: true)
                try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

                var replaced = 0
                var added = 0
                var failed = 0
                var unmatched: [String] = []
                var backedUp: [String] = []

                for (index, item) in files.enumerated() {
                    let dest = gameRoot.appendingPathComponent(item.rel)
                    do {
                        if fm.fileExists(atPath: dest.path) {
                            let backupFile = backupDir.appendingPathComponent(item.rel)
                            try fm.createDirectory(at: backupFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                            if fm.fileExists(atPath: backupFile.path) { try fm.removeItem(at: backupFile) }
                            try fm.copyItem(at: dest, to: backupFile)
                            backedUp.append(item.rel)
                            try fm.removeItem(at: dest)
                            try fm.copyItem(at: item.url, to: dest)
                            replaced += 1
                        } else {
                            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                            try fm.copyItem(at: item.url, to: dest)
                            added += 1
                            unmatched.append(item.rel)
                        }
                    } catch {
                        failed += 1
                    }
                    let done = index + 1
                    let p = Double(done) / Double(total)
                    await MainActor.run {
                        self.progress = p
                        self.statusText = "กำลังติดตั้ง \(done)/\(total) ไฟล์"
                    }
                }

                let manifest: [String: Any] = [
                    "session": session,
                    "gameRoot": relGameRoot,
                    "files": backedUp
                ]
                if let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted]) {
                    try? data.write(to: backupDir.appendingPathComponent("manifest.json"))
                }
                if backedUp.isEmpty {
                    try? fm.removeItem(at: backupDir)
                }

                let summary = InstallSummary(total: total, replaced: replaced, added: added, failed: failed, unmatched: unmatched)
                await MainActor.run {
                    self.isWorking = false
                    self.progress = 1
                    self.installSummary = summary
                    self.statusText = failed == 0 ? "ติดตั้ง MOD สำเร็จ" : "ติดตั้งเสร็จ แต่มีบางไฟล์ล้มเหลว"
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
        guard let bookmark = defaults.data(forKey: gameBookmarkKey) else {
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
            do {
                let picked = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
                let scoped = picked.startAccessingSecurityScopedResource()
                defer { if scoped { picked.stopAccessingSecurityScopedResource() } }
                let fm = FileManager.default

                var relGameRoot = ""
                if let data = try? Data(contentsOf: latest.appendingPathComponent("manifest.json")),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    relGameRoot = json["gameRoot"] as? String ?? ""
                }
                var gameRoot = Self.resolveGameRoot(picked)
                if !relGameRoot.isEmpty {
                    let candidate = picked.appendingPathComponent(relGameRoot)
                    if fm.fileExists(atPath: candidate.path) { gameRoot = candidate }
                }

                let all = try Self.collectFiles(root: latest).filter { $0.rel != "manifest.json" }
                let total = all.count
                var restored = 0
                var failed = 0
                for (index, item) in all.enumerated() {
                    let dest = gameRoot.appendingPathComponent(item.rel)
                    do {
                        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                        try fm.copyItem(at: item.url, to: dest)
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

    nonisolated static func countItems(root: URL) throws -> (files: Int, dirs: Int) {
        let fm = FileManager.default
        var files = 0
        var dirs = 0
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
            return (0, 0)
        }
        for case let url as URL in en {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { dirs += 1 } else { files += 1 }
        }
        return (files, dirs)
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

    nonisolated static func resolveGameRoot(_ url: URL) -> URL {
        let fm = FileManager.default
        func has(_ name: String, in u: URL) -> Bool {
            fm.fileExists(atPath: u.appendingPathComponent(name).path)
        }
        if has("Databin", in: url) || has("Ages", in: url) || has("Prefab_Characters", in: url) || has("Thanos", in: url) {
            return url
        }
        let res = url.appendingPathComponent("Resources", isDirectory: true)
        if let items = try? fm.contentsOfDirectory(at: res, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            var dirs = items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            let withData = dirs.filter {
                has("Databin", in: $0) || has("Ages", in: $0) || has("Prefab_Characters", in: $0) || has("Thanos", in: $0)
            }
            if !withData.isEmpty { dirs = withData }
            dirs.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
            if let best = dirs.first { return best }
        }
        return url
    }

    nonisolated static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }
}

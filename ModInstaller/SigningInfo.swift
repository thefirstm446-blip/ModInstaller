import Foundation

/// Reads the embedded provisioning profile to show why the folder picker may not work.
/// iOS only hands a picked folder to the app when the app's bundle id matches the
/// profile's App ID (or the App ID is a wildcard) and the profile has file access.
enum SigningInfo {
    struct Info {
        let hasProfile: Bool
        let appID: String?
        let appIDBundlePart: String?
        let hasFileAccess: Bool
        let bundleID: String

        var isWildcard: Bool { appIDBundlePart == "*" }

        var bundleMismatch: Bool {
            guard hasProfile, let part = appIDBundlePart, !part.isEmpty else { return false }
            if part == "*" { return false }
            return part != bundleID
        }

        var pickerBlocked: Bool {
            guard hasProfile else { return false }
            return bundleMismatch || !hasFileAccess
        }
    }

    static let current: Info = load()

    private static func load() -> Info {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let empty = Info(hasProfile: false, appID: nil, appIDBundlePart: nil, hasFileAccess: false, bundleID: bundleID)
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>"),
              let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .utf8),
              let plist = (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any] else {
            return empty
        }
        let appID = ent["application-identifier"] as? String
        var part: String?
        if let a = appID, let dot = a.firstIndex(of: ".") {
            part = String(a[a.index(after: dot)...])
        }
        let rw = (ent["com.apple.security.files.user-selected.read-write"] as? Bool) ?? false
        let ro = (ent["com.apple.security.files.user-selected.read-only"] as? Bool) ?? false
        return Info(hasProfile: true, appID: appID, appIDBundlePart: part, hasFileAccess: rw || ro, bundleID: bundleID)
    }
}

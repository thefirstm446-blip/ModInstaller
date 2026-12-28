import Foundation
import Security

/// Reads the entitlements inside the code signature (what iOS uses) and the
/// embedded provisioning profile. The folder picker only works when the signed
/// App ID matches the bundle id (or is a wildcard) and the app has the
/// user-selected file access entitlement.
enum SigningInfo {
    struct Info {
        let hasProfile: Bool
        let appID: String?
        let appIDBundlePart: String?
        let signedAppID: String?
        let hasFileAccess: Bool
        let bundleID: String

        var isWildcard: Bool { appIDBundlePart == "*" }

        var bundleMismatch: Bool {
            guard let part = appIDBundlePart, !part.isEmpty else { return false }
            if part == "*" { return false }
            return part != bundleID
        }

        var pickerWarning: Bool {
            bundleMismatch || !hasFileAccess
        }
    }

    static let current: Info = load()

    private static func load() -> Info {
        let bundleID = Bundle.main.bundleIdentifier ?? ""

        // 1) Entitlements inside the code signature: these are what iOS enforces.
        var signedAppID: String?
        var signedRW = false
        var signedRO = false
        var hasSigned = false
        if let task = SecTaskCreateFromSelf(nil) {
            if let v = SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil) {
                hasSigned = true
                if signedAppID == nil { signedAppID = v as? String }
            }
            if let v = SecTaskCopyValueForEntitlement(task, "com.apple.security.files.user-selected.read-write" as CFString, nil) {
                hasSigned = true
                signedRW = (v as? Bool) ?? false
            }
            if let v = SecTaskCopyValueForEntitlement(task, "com.apple.security.files.user-selected.read-only" as CFString, nil) {
                hasSigned = true
                signedRO = (v as? Bool) ?? false
            }
        }

        // 2) Embedded provisioning profile.
        var hasProfile = false
        var profileAppID: String?
        var profileRW = false
        var profileRO = false
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .isoLatin1),
           let start = text.range(of: "<?xml"),
           let end = text.range(of: "</plist>"),
           let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .utf8),
           let plist = (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any],
           let ent = plist["Entitlements"] as? [String: Any] {
            hasProfile = true
            profileAppID = ent["application-identifier"] as? String
            profileRW = (ent["com.apple.security.files.user-selected.read-write"] as? Bool) ?? false
            profileRO = (ent["com.apple.security.files.user-selected.read-only"] as? Bool) ?? false
        }

        let appID = signedAppID ?? profileAppID
        var part: String?
        if let a = appID, let dot = a.firstIndex(of: ".") {
            part = String(a[a.index(after: dot)...])
        }
        let fileAccess = hasSigned ? (signedRW || signedRO) : (profileRW || profileRO)
        return Info(
            hasProfile: hasProfile,
            appID: appID,
            appIDBundlePart: part,
            signedAppID: signedAppID,
            hasFileAccess: fileAccess,
            bundleID: bundleID
        )
    }
}

import Foundation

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

    /// Reads the XML entitlements blob from the app's own code signature.
    private static func signedEntitlements() -> [String: Any]? {
        guard let url = Bundle.main.executableURL,
              let data = try? Data(contentsOf: url) else { return nil }
        let bytes = [UInt8](data)
        guard bytes.count > 8 else { return nil }
        // CSMAGIC_EMBEDDED_ENTITLEMENTS = 0xfade7171, little endian
        let magic: [UInt8] = [0x71, 0x71, 0xDE, 0xFA]
        var i = bytes.count - 8
        while i >= 0 {
            if bytes[i] == magic[0], bytes[i + 1] == magic[1], bytes[i + 2] == magic[2], bytes[i + 3] == magic[3] {
                let len = Int(bytes[i + 4]) | (Int(bytes[i + 5]) << 8) | (Int(bytes[i + 6]) << 16) | (Int(bytes[i + 7]) << 24)
                if len > 8, i + len <= bytes.count {
                    let plistData = Data(bytes[(i + 8)..<(i + len)])
                    if let plist = (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any] {
                        return plist
                    }
                }
            }
            i -= 1
        }
        // CSMAGIC_EMBEDDED_DER_ENTITLEMENTS = 0xfade7172 (DER only) is not parsed here;
        // the embedded profile is used as a fallback.
        return nil
    }

    private static func load() -> Info {
        let bundleID = Bundle.main.bundleIdentifier ?? ""

        // 1) Entitlements inside the code signature (CS_ENTITLEMENTS blob):
        // these are what iOS enforces when the app is signed.
        let signed = signedEntitlements()
        let signedAppID = signed?["application-identifier"] as? String
        let signedRW = (signed?["com.apple.security.files.user-selected.read-write"] as? Bool) ?? false
        let signedRO = (signed?["com.apple.security.files.user-selected.read-only"] as? Bool) ?? false
        let hasSigned = signed != nil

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

import Foundation

/// Reads the App ID that iOS uses for this signed app (from the code signature
/// and from the embedded provisioning profile) and compares it with the app
/// Bundle ID.
///
/// The Files folder picker returns the picked folder only when the signed App ID
/// matches the Bundle ID, or when it is a wildcard profile (TEAMID.*). When the
/// IPA is re-signed with a profile for a different App ID, the picker opens but
/// tapping OPEN does nothing: documentPicker(_:didPickDocumentsAt:) is never called.
///
/// The macOS App Sandbox entitlement com.apple.security.files.user-selected.read-write
/// does not control folder access on iOS. On iOS the security-scoped URL that the
/// picker returns carries the permission, so it is not checked here.
enum SigningInfo {
    struct Info {
        let hasProfile: Bool
        let appID: String?
        let appIDBundlePart: String?
        let signedAppID: String?
        let profileAppID: String?
        let bundleID: String

        var isWildcard: Bool { appIDBundlePart == "*" }

        var bundleMismatch: Bool {
            guard let part = appIDBundlePart, !part.isEmpty else { return false }
            if part == "*" { return false }
            return part != bundleID
        }

        /// Short Thai text for the UI and error messages. Empty when signing looks correct.
        var warningText: String {
            if bundleMismatch {
                return "App ID ที่เซ็นแอป: \(appIDBundlePart ?? "-")\nBundle ID ของแอป: \(bundleID)\nค่าทั้งสองไม่ตรงกัน ระบบ Files จึงไม่ส่งโฟลเดอร์กลับมาเมื่อกด OPEN\nแก้ไข: ใน ESign เลือก Signed with Apple ID ของคุณเอง (Sign with Apple ID) เพื่อสร้าง Provisioning Profile ให้ตรงกับ Bundle ID นี้"
            }
            if appIDBundlePart == nil {
                return "ไม่พบ application-identifier ในข้อมูลการเซ็นแอป บน iPhone ให้เซ็นแอปด้วย Apple ID ของคุณเองใน ESign"
            }
            return ""
        }

        var diagnosisLine: String {
            "Signed App ID: \(appID ?? "-") • Bundle ID: \(bundleID) • Profile: \(hasProfile ? "embedded" : "none")"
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
        // DER-only entitlements are not parsed here; the embedded profile is the fallback.
        return nil
    }

    private static func load() -> Info {
        let bundleID = Bundle.main.bundleIdentifier ?? ""

        // 1) Entitlements inside the code signature: what iOS enforces.
        let signed = signedEntitlements()
        let signedAppID = signed?["application-identifier"] as? String

        // 2) Embedded provisioning profile.
        var hasProfile = false
        var profileAppID: String?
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
        }

        let appID = signedAppID ?? profileAppID
        var part: String?
        if let a = appID, let dot = a.firstIndex(of: ".") {
            part = String(a[a.index(after: dot)...])
        }
        return Info(
            hasProfile: hasProfile,
            appID: appID,
            appIDBundlePart: part,
            signedAppID: signedAppID,
            profileAppID: profileAppID,
            bundleID: bundleID
        )
    }
}

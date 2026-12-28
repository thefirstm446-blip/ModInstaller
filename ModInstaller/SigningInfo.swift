import Foundation

/// Reads the App ID that iOS uses for this signed app (from the code signature
/// and from the embedded provisioning profile) and compares it with the app
/// Bundle ID.
///
/// How the signing affects the Files folder picker:
/// - AltStore Classic (AltServer) re-signs the IPA with the user's own Apple ID.
///   It registers the app as "<original bundle id>.<team id>" and embeds a
///   matching provisioning profile, so the signed App ID matches the installed
///   Bundle ID and the folder picker works.
/// - A certificate for another App ID (for example the NongHyup certificate
///   com.nonghyup.nheconomy.mdm) makes the signed App ID differ from the Bundle
///   ID. The Files picker opens, but tapping OPEN returns no URL.
/// - ESign "App Clone" or AltStore "Randomize Bundle IDs" changes the Bundle ID
///   away from the original value. This app does not use either one.
///
/// The macOS App Sandbox entitlement com.apple.security.files.user-selected.read-write
/// does not control folder access on iOS. On iOS the security-scoped URL that the
/// picker returns carries the permission, so it is not checked here.
enum SigningInfo {
    /// Bundle ID of the original project and of the IPA.
    static let originalBundleID = "com.lunyx.modinstaller23086"

    static let expiryFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    struct Info {
        let hasProfile: Bool
        let appID: String?
        let appIDBundlePart: String?
        let signedAppID: String?
        let profileAppID: String?
        let teamID: String?
        let profileTeamID: String?
        let profileName: String?
        let profileExpiration: Date?
        let bundleID: String
        let version: String
        let build: String

        var isWildcard: Bool { appIDBundlePart == "*" }

        var bundleMismatch: Bool {
            guard let part = appIDBundlePart, !part.isEmpty else { return false }
            if part == "*" { return false }
            return part != bundleID
        }

        var isOriginalBundleID: Bool { bundleID == SigningInfo.originalBundleID }

        /// AltStore Classic re-signs a sideloaded app with
        /// "<original bundle id>.<team id>". Example:
        /// com.lunyx.modinstaller23086.ABCDE12345
        var hasAltStoreTeamSuffix: Bool {
            guard bundleID.hasPrefix(SigningInfo.originalBundleID + "."),
                  let team = teamID, !team.isEmpty else { return false }
            return bundleID == SigningInfo.originalBundleID + "." + team
        }

        /// Bundle ID changed by something other than AltStore's team-ID suffix,
        /// for example an ESign App Clone or AltStore "Randomize Bundle IDs".
        var isClonedBundleID: Bool {
            !isOriginalBundleID && !hasAltStoreTeamSuffix && !bundleID.isEmpty
        }

        var profileExpired: Bool {
            guard let d = profileExpiration else { return false }
            return d < Date()
        }

        var signingOK: Bool {
            !bundleMismatch && appIDBundlePart != nil && !isClonedBundleID && !profileExpired
        }

        var expiryText: String {
            guard let d = profileExpiration else { return "-" }
            return SigningInfo.expiryFormatter.string(from: d)
        }

        /// Short Thai text for the UI and error messages. Empty when signing looks correct.
        var warningText: String {
            if bundleMismatch {
                return "App ID ที่เซ็นแอป: \(appIDBundlePart ?? "-")\nBundle ID ของแอป: \(bundleID)\nค่าทั้งสองไม่ตรงกัน ระบบ Files จึงไม่ส่งโฟลเดอร์กลับมาเมื่อกด OPEN\nแก้ไข: ห้ามใช้ใบรับรอง NongHyup หรือใบรับรองของ App ID อื่น ให้ติดตั้งใหม่ผ่าน AltStore (AltServer จะเซ็นแอปด้วย Apple ID ของคุณเอง) หรือใน ESign เลือก Sign with Apple ID ของคุณเอง และห้ามเปิด App Clone"
            }
            if appIDBundlePart == nil {
                return "ไม่พบ application-identifier ในข้อมูลการเซ็นแอป ให้ติดตั้งใหม่ผ่าน AltStore ด้วย Apple ID ของคุณเอง (AltServer จะเซ็นแอปให้) หรือใน ESign ใช้ Sign with Apple ID"
            }
            if isClonedBundleID {
                return "Bundle ID ถูกเปลี่ยนเป็น \(bundleID)\nBundle ID ต้นฉบับ: \(SigningInfo.originalBundleID)\nห้ามเปิด App Clone และห้ามเปิด Randomize Bundle IDs ใน AltStore (Settings > Experimental) ถ้าเปิดไว้ให้ปิด แล้วติดตั้งใหม่"
            }
            if profileExpired {
                return "Provisioning Profile หมดอายุแล้ว (\(expiryText))\nให้เปิด AltStore > My Apps > Refresh All ขณะ AltServer ทำงานอยู่ หรือติดตั้งใหม่ผ่าน AltServer"
            }
            return ""
        }

        /// Signing details shown when no warning applies.
        var infoText: String {
            if hasAltStoreTeamSuffix {
                return "AltStore เติม Team ID ต่อท้าย Bundle ID ของแอปที่ติดตั้ง (ค่ามาตรฐานของ AltStore)\nBundle ID ที่ติดตั้ง: \(bundleID)\nBundle ID ต้นฉบับใน IPA: \(SigningInfo.originalBundleID)\nApp ID ใน Provisioning Profile ตรงกับ Bundle ID ที่ติดตั้ง จึงใช้ Folder Picker ได้"
            }
            if isOriginalBundleID {
                return "Bundle ID ตรงกับต้นฉบับ และ App ID ใน Provisioning Profile ตรงกับ Bundle ID"
            }
            return ""
        }

        var diagnosisLines: [String] {
            [
                "Bundle ID: \(bundleID.isEmpty ? "-" : bundleID)",
                "Original Bundle ID: \(SigningInfo.originalBundleID)",
                "Signed App ID: \(appID ?? "-")",
                "Profile App ID: \(profileAppID ?? "-")",
                "Team ID: \(teamID ?? "-")",
                "Profile: \(hasProfile ? (profileExpired ? "EXPIRED" : "VALID") : "NONE") • Expires: \(expiryText)",
                "App version: \(version) (\(build))"
            ]
        }

        var diagnosisLine: String {
            diagnosisLines.joined(separator: " • ")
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

    private static func profilePlist() -> [String: Any]? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>"),
              let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .utf8) else {
            return nil
        }
        return (try? PropertyListSerialization.propertyList(from: plistData, format: nil)) as? [String: Any]
    }

    private static func load() -> Info {
        let bundleID = Bundle.main.bundleIdentifier ?? ""

        // 1) Entitlements inside the code signature: what iOS enforces.
        let signed = signedEntitlements()
        let signedAppID = signed?["application-identifier"] as? String

        // 2) Embedded provisioning profile.
        let profile = profilePlist()
        let profileEntitlements = profile?["Entitlements"] as? [String: Any]
        let profileAppID = profileEntitlements?["application-identifier"] as? String
        let profileTeamID = (profile?["TeamIdentifier"] as? [String])?.first
        let profileName = profile?["Name"] as? String
        let profileExpiration = profile?["ExpirationDate"] as? Date
        let hasProfile = profile != nil && profileAppID != nil

        let appID = signedAppID ?? profileAppID
        var part: String?
        var teamID: String?
        if let a = appID, let dot = a.firstIndex(of: ".") {
            part = String(a[a.index(after: dot)...])
            let prefix = String(a[..<dot])
            if !prefix.isEmpty { teamID = prefix }
        }
        if teamID == nil { teamID = profileTeamID }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"

        return Info(
            hasProfile: hasProfile,
            appID: appID,
            appIDBundlePart: part,
            signedAppID: signedAppID,
            profileAppID: profileAppID,
            teamID: teamID,
            profileTeamID: profileTeamID,
            profileName: profileName,
            profileExpiration: profileExpiration,
            bundleID: bundleID,
            version: version,
            build: build
        )
    }
}

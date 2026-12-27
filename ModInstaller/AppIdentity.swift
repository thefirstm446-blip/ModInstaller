import Foundation
import Security

/// Checks whether the signed App ID covers this app's bundle ID.
/// When a sideloaded build is signed for another App ID, the folder picker's
/// "Open" button silently returns nothing on iOS.
enum AppIdentity {
    static var applicationIdentifier: String? {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        let value = SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil)
        return value as? String
    }

    static var pickerAccessLikelyWorks: Bool {
        guard let appID = applicationIdentifier,
              let bundleID = Bundle.main.bundleIdentifier else { return true }
        guard let dot = appID.firstIndex(of: ".") else { return true }
        let allowed = String(appID[appID.index(after: dot)...])
        if allowed == "*" { return true }
        if allowed == bundleID { return true }
        if allowed.hasSuffix(".*") {
            return bundleID.hasPrefix(String(allowed.dropLast()))
        }
        return false
    }

    static var signingWarningText: String? {
        guard !pickerAccessLikelyWorks else { return nil }
        let appID = applicationIdentifier ?? "-"
        let bundleID = Bundle.main.bundleIdentifier ?? "-"
        return "แอปนี้ถูกเซ็นด้วย App ID (\(appID)) ซึ่งไม่ตรงกับ bundle id (\(bundleID)) ปุ่ม เปิด ในหน้าต่างเลือกโฟลเดอร์จะไม่ทำงาน ให้เซ็นแอปใหม่ด้วยใบรับรองแบบ wildcard หรือตั้ง bundle id ให้ตรงกับ App ID"
    }
}

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Shows the system document picker.
/// Folder picker: UTType.folder, original folder (not a copy). The folder URL comes back
/// through documentPicker(_:didPickDocumentsAt:).
/// MOD import: ZIP file only, copied into the app before reading.
@MainActor
enum FolderPicker {
    /// Strong reference to the coordinator and the picker until the result is delivered.
    private static var active: FolderPickerCoordinator?

    static func presentFolder(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        // Always open the picker. The picked folder is checked for real access,
        // read and write before the app reports anything.
        present(contentTypes: [UTType.folder], asCopy: false, onPick: onPick, onCancel: onCancel, onFail: onFail)
    }

    static func presentImport(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        present(contentTypes: [UTType.zip], asCopy: true, onPick: onPick, onCancel: onCancel, onFail: onFail)
    }

    private static func present(
        contentTypes: [UTType],
        asCopy: Bool,
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        guard let host = topViewController() else {
            onFail("ไม่สามารถเปิดหน้าต่างเลือกโฟลเดอร์ได้ ลองใหม่อีกครั้ง")
            return
        }
        if active?.picker?.presentingViewController != nil { return }
        active = nil

        let coordinator = FolderPickerCoordinator(onPick: onPick, onCancel: onCancel, onFail: onFail)
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: asCopy)
        picker.delegate = coordinator
        picker.allowsMultipleSelection = false
        coordinator.picker = picker
        active = coordinator
        host.present(picker, animated: true)
        coordinator.watchDismissal()
    }

    fileprivate static func release(_ coordinator: FolderPickerCoordinator) {
        if active === coordinator { active = nil }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController, !(presented is UIDocumentPickerViewController) {
            top = presented
        }
        return top
    }
}

@MainActor
final class FolderPickerCoordinator: NSObject, UIDocumentPickerDelegate {
    private let onPick: @MainActor (URL) -> Void
    private let onCancel: @MainActor () -> Void
    private let onFail: @MainActor (String) -> Void
    private var handled = false
    /// Strong reference: the picker must stay alive until the result is delivered.
    var picker: UIDocumentPickerViewController?

    init(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        self.onPick = onPick
        self.onCancel = onCancel
        self.onFail = onFail
    }

    /// If the picker closes without any delegate callback (Open tapped but iOS
    /// did not hand back a URL), report it instead of waiting forever.
    func watchDismissal() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            while let self, !self.handled, let picker = self.picker {
                if picker.presentingViewController == nil {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    guard !self.handled else { return }
                    self.handled = true
                    let fail = self.onFail
                    FolderPicker.release(self)
                    self.picker = nil
                    let info = SigningInfo.current
                    var message = "หน้าต่างเลือกโฟลเดอร์ปิดโดยไม่ส่งโฟลเดอร์กลับมา"
                    if info.bundleMismatch, let part = info.appIDBundlePart {
                        message += "\nApp ID ในใบรับรอง: \(part)\nBundle ID ของแอป: \(info.bundleID)\nเซ็นแอปใหม่ด้วยใบรับรองที่ตรงกับ Bundle ID นี้ (หรือแบบ wildcard)"
                    } else {
                        message += "\nลองใหม่อีกครั้ง หรือใช้ปุ่ม USE APP FOLDER ด้านล่าง"
                    }
                    fail(message)
                    return
                }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard !handled else { return }
        handled = true
        let url = urls.first
        let pick = onPick
        let fail = onFail
        Task { @MainActor in
            // Let the picker finish closing before the app reads the folder or shows a message.
            try? await Task.sleep(nanoseconds: 350_000_000)
            FolderPicker.release(self)
            self.picker = nil
            if let url {
                pick(url)
            } else {
                fail("หน้าต่างเลือกโฟลเดอร์ไม่ได้ส่งโฟลเดอร์กลับมา ลองใหม่อีกครั้ง")
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !handled else { return }
        handled = true
        let cancel = onCancel
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            FolderPicker.release(self)
            self.picker = nil
            cancel()
        }
    }
}

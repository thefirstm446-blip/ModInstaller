import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Native iOS document picker.
/// Folder picker: UTType.folder, asCopy: false (the original folder, not a copy).
/// The picked folder URL comes back through documentPicker(_:didPickDocumentsAt:).
/// MOD import: ZIP file only, copied into the app before reading.
@MainActor
enum FolderPicker {
    /// Strong reference to the coordinator and the picker until iOS delivers a result.
    private static var active: FolderPickerCoordinator?

    static func presentFolder(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        present(
            contentTypes: [UTType.folder],
            asCopy: false,
            titleForFailure: "โฟลเดอร์เกม",
            onPick: onPick,
            onCancel: onCancel,
            onFail: onFail
        )
    }

    static func presentImport(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        present(
            contentTypes: [UTType.zip],
            asCopy: true,
            titleForFailure: "ไฟล์ MOD ZIP",
            onPick: onPick,
            onCancel: onCancel,
            onFail: onFail
        )
    }

    private static func present(
        contentTypes: [UTType],
        asCopy: Bool,
        titleForFailure: String,
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        guard active == nil else {
            onFail("หน้าต่างเลือกไฟล์ยังทำงานอยู่ กรุณาปิดหน้าต่างเดิมก่อน")
            return
        }
        guard let host = topViewController() else {
            onFail("ไม่พบหน้าจอที่ใช้เปิด Files กรุณาปิดหน้าต่างอื่นแล้วลองใหม่")
            return
        }

        let coordinator = FolderPickerCoordinator(
            titleForFailure: titleForFailure,
            onPick: onPick,
            onCancel: onCancel,
            onFail: onFail
        )
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: contentTypes,
            asCopy: asCopy
        )
        picker.delegate = coordinator
        picker.allowsMultipleSelection = false
        // Do not set picker.directoryURL. On a re-signed app it can leave the
        // Open button disabled. The system default start location is used.
        coordinator.picker = picker
        active = coordinator

        host.present(picker, animated: true) {
            coordinator.didPresentPicker()
        }
    }

    fileprivate static func release(_ coordinator: FolderPickerCoordinator) {
        if active === coordinator { active = nil }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
            ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

@MainActor
final class FolderPickerCoordinator: NSObject, UIDocumentPickerDelegate {
    private let titleForFailure: String
    private let onPick: @MainActor (URL) -> Void
    private let onCancel: @MainActor () -> Void
    private let onFail: @MainActor (String) -> Void
    private var handled = false
    private var hasBeenPresented = false
    private var pickerDismissedAt: Date?

    /// Strong reference to the picker while the document picker is on screen.
    var picker: UIDocumentPickerViewController?

    init(
        titleForFailure: String,
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        self.titleForFailure = titleForFailure
        self.onPick = onPick
        self.onCancel = onCancel
        self.onFail = onFail
    }

    func didPresentPicker() {
        hasBeenPresented = true
        watchForUnexpectedDismissal()
    }

    /// The picker closed without any delegate callback (for example the user
    /// tapped OPEN and iOS did not hand back a URL). Wait a few seconds first so
    /// a slow system callback can still arrive, then report what happened.
    private func watchForUnexpectedDismissal() {
        Task { @MainActor [weak self] in
            while let self, !self.handled, let picker = self.picker {
                if self.hasBeenPresented && picker.presentingViewController == nil {
                    if self.pickerDismissedAt == nil {
                        self.pickerDismissedAt = Date()
                    }
                    if let dismissedAt = self.pickerDismissedAt,
                       Date().timeIntervalSince(dismissedAt) >= 4.0,
                       !self.handled {
                        self.handled = true
                        let fail = self.onFail
                        let title = self.titleForFailure
                        let info = SigningInfo.current
                        FolderPicker.release(self)
                        self.picker = nil
                        var message = "iOS ปิดหน้าต่างเลือก\(title)แล้ว แต่ไม่ได้ส่งผลการเลือกกลับมา (didPickDocumentsAt ไม่ถูกเรียก)"
                        if !info.warningText.isEmpty {
                            message += "\n\(info.warningText)"
                        }
                        message += "\nกรุณาเลือกจาก Browse > On My iPhone (ไม่ใช้ช่องค้นหา) หากยังเกิดซ้ำ ให้ติดตั้งใหม่ผ่าน AltStore ด้วย Apple ID ของคุณเอง (AltServer จะเซ็นแอปให้) หรือใน ESign เลือก Sign with Apple ID และห้ามเปิด App Clone หรือ Randomize Bundle IDs"
                        fail(message)
                        return
                    }
                } else {
                    self.pickerDismissedAt = nil
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard !handled else { return }
        handled = true
        let selectedURL = urls.first
        let pick = onPick
        let fail = onFail

        // Do not delay this callback. The receiving code starts the
        // security-scoped access as soon as the URL arrives.
        FolderPicker.release(self)
        picker = nil

        guard let selectedURL else {
            fail("iOS ส่งรายการที่เลือกกลับมาเป็นค่าว่าง กรุณาลองใหม่")
            return
        }
        guard selectedURL.isFileURL else {
            fail("ตำแหน่งที่เลือกไม่ใช่ file URL ที่ iOS รองรับ")
            return
        }
        pick(selectedURL)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !handled else { return }
        handled = true
        let cancel = onCancel
        FolderPicker.release(self)
        picker = nil
        cancel()
    }
}

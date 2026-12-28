import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Shows the system document picker for folders only (UTType.folder).
/// The user opens the wanted folder and taps "Open". The folder URL comes back
/// through documentPicker(_:didPickDocumentsAt:).
@MainActor
enum FolderPicker {
    private static var active: FolderPickerCoordinator?

    static func present(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        guard let host = topViewController() else {
            onFail("ไม่สามารถเปิดหน้าต่างเลือกโฟลเดอร์ได้ ลองใหม่อีกครั้ง")
            return
        }
        if host is UIDocumentPickerViewController { return }
        if active != nil { return }
        let coordinator = FolderPickerCoordinator(onPick: onPick, onCancel: onCancel, onFail: onFail)
        active = coordinator
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)
        picker.delegate = coordinator
        picker.allowsMultipleSelection = false
        coordinator.picker = picker
        host.present(picker, animated: true)
        picker.presentationController?.delegate = coordinator
    }

    fileprivate static func finish() {
        active = nil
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
final class FolderPickerCoordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private let onPick: @MainActor (URL) -> Void
    private let onCancel: @MainActor () -> Void
    private let onFail: @MainActor (String) -> Void
    private var handled = false
    weak var picker: UIDocumentPickerViewController?

    init(
        onPick: @escaping @MainActor (URL) -> Void,
        onCancel: @escaping @MainActor () -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        self.onPick = onPick
        self.onCancel = onCancel
        self.onFail = onFail
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard !handled else { return }
        handled = true
        let url = urls.first
        FolderPicker.finish()
        // Wait for the picker to finish closing before the app reads the folder or shows a message.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if let url {
                self.onPick(url)
            } else {
                self.onFail("หน้าต่างเลือกโฟลเดอร์ไม่ได้ส่งโฟลเดอร์กลับมา ลองใหม่อีกครั้ง")
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !handled else { return }
        handled = true
        FolderPicker.finish()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            self.onCancel()
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard !handled else { return }
        handled = true
        FolderPicker.finish()
        onCancel()
    }
}

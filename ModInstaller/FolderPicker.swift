import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Shows the system folder picker directly from UIKit (not inside a SwiftUI sheet).
/// On iOS 16+ the picker has no "Select" button: the user goes into the target folder
/// and taps "Open" at the bottom right.
@MainActor
enum FolderPicker {
    private static var active: FolderPickerCoordinator?

    static func present(
        onPick: @escaping @MainActor (URL) -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        guard let host = topViewController() else {
            onFail("ไม่สามารถเปิดหน้าต่างเลือกโฟลเดอร์ได้ในตอนนี้ ลองใหม่อีกครั้ง")
            return
        }
        // A picker is already on screen: ignore the extra tap.
        if host is UIDocumentPickerViewController { return }
        let coordinator = FolderPickerCoordinator(onPick: onPick, onFail: onFail)
        active = coordinator
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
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
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

@MainActor
final class FolderPickerCoordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
    private let onPick: @MainActor (URL) -> Void
    private let onFail: @MainActor (String) -> Void
    private var handled = false
    weak var picker: UIDocumentPickerViewController?

    init(
        onPick: @escaping @MainActor (URL) -> Void,
        onFail: @escaping @MainActor (String) -> Void
    ) {
        self.onPick = onPick
        self.onFail = onFail
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard !handled else { return }
        handled = true
        if let url = urls.first {
            controller.dismiss(animated: true) {
                Task { @MainActor in
                    FolderPicker.finish()
                    self.onPick(url)
                }
            }
        } else {
            controller.dismiss(animated: true) {
                Task { @MainActor in
                    FolderPicker.finish()
                    self.onFail("iOS ไม่ได้ส่งโฟลเดอร์ที่เลือกกลับมา (รายการว่าง) แอปอาจถูกเซ็นด้วย App ID ที่ไม่ตรงกับ bundle id ให้เซ็นใหม่แล้วลองอีกครั้ง")
                }
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard !handled else { return }
        handled = true
        FolderPicker.finish()
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard !handled else { return }
        handled = true
        FolderPicker.finish()
        onFail("หน้าต่างเลือกโฟลเดอร์ปิดก่อนได้รับโฟลเดอร์ ถ้าแตะปุ่ม เปิด แล้วไม่มีอะไรเกิดขึ้น ให้ตรวจสอบแถบเตือนเรื่องการเซ็นแอปด้านบน หรือลองเลือกโฟลเดอร์อื่น")
    }
}

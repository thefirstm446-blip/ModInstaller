import SwiftUI

struct ContentView: View {
    @StateObject private var model = ModInstallerModel()
    @State private var pendingPicker: PickerTarget?
    @AppStorage("didShowPickerHint") private var didShowPickerHint = false
    @Environment(\.scenePhase) private var scenePhase

    private enum PickerTarget: String, Identifiable {
        case game, mod
        var id: String { rawValue }
    }

    private let cyan = Color(red: 0.0, green: 0.9, blue: 1.0)
    private let purple = Color(red: 0.62, green: 0.38, blue: 1.0)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.02, blue: 0.06),
                    Color(red: 0.05, green: 0.06, blue: 0.18),
                    Color(red: 0.12, green: 0.05, blue: 0.22)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    header
                    howToCard
                    signingCard
                    appFolderCard
                    gameCard
                    modCard
                    statsCard
                    progressCard
                    installButton
                    if let s = model.installSummary { resultCard(s) }
                    if let r = model.restoreSummary { restoreCard(r) }
                    if let e = model.errorMessage { errorCard(e) }
                    restoreButton
                }
                .padding(18)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { phase in
            if phase == .active { model.refreshAppFolderListing() }
        }
        .alert(item: $pendingPicker) { target in
            Alert(
                title: Text("วิธีเลือกโฟลเดอร์"),
                message: Text("1. แตะชื่อโฟลเดอร์เพื่อเข้าไปข้างใน\n2. ถึงโฟลเดอร์ที่ต้องการแล้ว แตะปุ่ม \"เปิด\" (Open) มุมขวาล่าง\n\nการแตะที่โฟลเดอร์คือการเข้าไปข้างใน ไม่ได้เลือกโฟลเดอร์"),
                primaryButton: .default(Text("เข้าใจแล้ว เปิดหน้าต่างเลือก")) {
                    didShowPickerHint = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        presentPicker(target)
                    }
                },
                secondaryButton: .cancel(Text("ยกเลิก"))
            )
        }
    }

    private func requestPicker(_ target: PickerTarget) {
        if didShowPickerHint {
            presentPicker(target)
        } else {
            pendingPicker = target
        }
    }

    private func presentPicker(_ target: PickerTarget) {
        FolderPicker.present { url in
            switch target {
            case .game: model.selectGame(url: url)
            case .mod: model.selectMod(url: url)
            }
        } onFail: { message in
            model.errorMessage = message
        }
    }

    private var howToCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("วิธีใช้งาน", systemImage: "info.circle.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(cyan)
            Text("วิธีที่ 1 (แนะนำ ถ้าปุ่ม เปิด ไม่ทำงาน)\nใช้แอป Files เปิดโฟลเดอร์ MOD Installer แล้ววางโฟลเดอร์ชื่อ Game (โฟลเดอร์เกม) และ Mod (โฟลเดอร์ MOD) ไว้ข้างใน กลับมาแล้วกด USE APP FOLDER\n\nวิธีที่ 2\n1. กด SELECT GAME FOLDER แล้วเลือกโฟลเดอร์เกม\n2. กด SELECT MOD FOLDER แล้วเลือกโฟลเดอร์ MOD\n3. กด INSTALL MOD\nในหน้าต่างเลือกโฟลเดอร์: แตะโฟลเดอร์เพื่อเข้าไปข้างใน พอถึงโฟลเดอร์ที่ต้องการแล้ว แตะปุ่ม เปิด (Open) มุมขวาล่าง")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    @ViewBuilder
    private var signingCard: some View {
        let info = SigningInfo.current
        if info.pickerBlocked {
            VStack(alignment: .leading, spacing: 8) {
                Label("หน้าต่างเลือกโฟลเดอร์จะไม่ทำงาน", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.orange)
                if info.bundleMismatch, let part = info.appIDBundlePart {
                    Text("bundle id ของแอป (\(info.bundleID)) ไม่ตรงกับ App ID ของใบรับรอง (\(part))")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("วิธีแก้: ใน ESign หน้าเซ็น IPA แตะ App info → แก้ Bundle ID เป็น \(part) → เซ็นและติดตั้งใหม่")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("(หรือใช้ใบรับรองที่มี App ID เป็น * ซึ่งใช้ bundle id อะไรก็ได้)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                }
                if !info.hasFileAccess {
                    Text("ใบรับรองไม่มีสิทธิ์เข้าถึงไฟล์ที่เลือก (com.apple.security.files.user-selected.read-write) หน้าต่างเลือกโฟลเดอร์จะส่งโฟลเดอร์กลับมาไม่ได้")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("ต้องใช้ใบรับรองที่มีสิทธิ์นี้ หรือใช้วิธี USE APP FOLDER ด้านล่าง")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.orange.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orange.opacity(0.45), lineWidth: 1))
            )
        }
    }

    private var appFolderCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("USE APP FOLDER", systemImage: "folder.badge.gearshape")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(cyan)
            Text("วิธีนี้ไม่ใช้หน้าต่างเลือกโฟลเดอร์ จึงไม่ติดปัญหาปุ่ม เปิด ไม่ทำงาน")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
            Text("1. เปิดแอป Files (ไฟล์) → แชร์อยู่ (Browse) → On My iPhone → MOD Installer\n2. คัดลอกโฟลเดอร์เกมมาวาง แล้วตั้งชื่อว่า Game\n3. คัดลอกโฟลเดอร์ MOD มาวาง แล้วตั้งชื่อว่า Mod\n4. กลับมาแอปนี้ แล้วกด USE APP FOLDER")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Text("ในโฟลเดอร์แอปตอนนี้: \(model.appFolderListing)")
                .font(.caption2.monospaced())
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(3)
            Button {
                model.scanAppFolders()
                model.refreshAppFolderListing()
            } label: {
                Label("USE APP FOLDER", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green.opacity(0.75))
            .foregroundStyle(.black)
            .disabled(model.isWorking)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(Color.white.opacity(0.06))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        LinearGradient(colors: [cyan.opacity(0.35), purple.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
            )
    }

    private var header: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [cyan.opacity(0.25), purple.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 76, height: 76)
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [cyan, purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            Text("ROV MOD INSTALLER")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [cyan, purple], startPoint: .leading, endPoint: .trailing))
            Text("ติดตั้ง MOD Skin ลงเกมแบบอัตโนมัติ")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.top, 10)
    }

    private var gameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("GAME FOLDER STATUS", systemImage: "folder.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(cyan)
                Spacer()
                statusBadge(ok: model.gameReady, okText: "พร้อม", badText: "ยังไม่เลือก")
            }
            Text(model.gameName.isEmpty ? "ยังไม่ได้เลือกโฟลเดอร์เกม" : model.gameName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(model.gameName.isEmpty ? .white.opacity(0.45) : .white)
                .lineLimit(1)
                .truncationMode(.middle)
            if !model.gameRootDisplay.isEmpty {
                Text("ตำแหน่งข้อมูลเกม: \(model.gameRootDisplay)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
            }
            if !model.gameFolders.isEmpty {
                Text("DETECTED FOLDERS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
                folderChips(names: model.gameFolders)
            }
            Button {
                requestPicker(.game)
            } label: {
                Label("SELECT GAME FOLDER", systemImage: "folder")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(purple.opacity(0.9))
            .disabled(model.isWorking)
            Text("ในหน้าต่างเลือก: เข้าไปในโฟลเดอร์เกม แล้วแตะ เปิด (Open) มุมขวาล่าง")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var modCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("MOD FOLDER STATUS", systemImage: "shippingbox.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(cyan)
                Spacer()
                statusBadge(ok: model.modReady, okText: "พร้อม", badText: "ยังไม่เลือก")
            }
            Text(model.modName.isEmpty ? "ยังไม่ได้เลือกโฟลเดอร์ MOD" : model.modName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(model.modName.isEmpty ? .white.opacity(0.45) : .white)
                .lineLimit(1)
                .truncationMode(.middle)
            if !model.modFolders.isEmpty {
                Text("DETECTED FOLDERS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
                VStack(spacing: 6) {
                    ForEach(model.modFolders) { stat in
                        HStack {
                            Image(systemName: requiredFolderNames.contains(stat.name) ? "checkmark.circle.fill" : "circle.fill")
                                .font(.caption)
                                .foregroundStyle(requiredFolderNames.contains(stat.name) ? .green : cyan.opacity(0.7))
                            Text(stat.name)
                                .font(.footnote.monospaced().weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
                            Spacer()
                            Text("\(stat.files) ไฟล์")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }
            }
            if !model.modMissingFolders.isEmpty && model.modReady {
                Text("ไม่พบโฟลเดอร์: \(model.modMissingFolders.joined(separator: ", ")) (ไฟล์ JPG นอกโฟลเดอร์ MOD จะไม่ถูกนำมาใช้)")
                    .font(.caption2)
                    .foregroundStyle(.orange.opacity(0.9))
            }
            Button {
                requestPicker(.mod)
            } label: {
                Label("SELECT MOD FOLDER", systemImage: "folder.badge.plus")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(cyan.opacity(0.75))
            .foregroundStyle(.black)
            .disabled(model.isWorking)
            Text("ในหน้าต่างเลือก: เข้าไปในโฟลเดอร์ MOD แล้วแตะ เปิด (Open) มุมขวาล่าง")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var statsCard: some View {
        HStack(spacing: 12) {
            statTile(title: "TOTAL FILES", value: "\(model.modTotalFiles)", color: cyan)
            statTile(title: "FILES REPLACED", value: "\(model.replacedCount)/\(model.totalToReplace == 0 ? model.modTotalFiles : model.totalToReplace)", color: purple)
        }
    }

    private func statTile(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.55))
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(cardBackground)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("INSTALL PROGRESS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text("\(Int((model.progress * 100).rounded()))%")
                    .font(.headline.monospacedDigit().weight(.bold))
                    .foregroundStyle(cyan)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.08))
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [cyan, purple], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(0, min(geo.size.width, geo.size.width * model.progress)))
                }
            }
            .frame(height: 14)
            Text(model.statusText)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var installButton: some View {
        Button {
            model.install()
        } label: {
            HStack(spacing: 8) {
                if model.isWorking {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "arrow.down.to.line.alt")
                }
                Text(model.isWorking ? "INSTALLING..." : "INSTALL MOD")
                    .font(.headline.weight(.heavy))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .buttonStyle(.borderedProminent)
        .tint(purple)
        .disabled(!model.canInstall)
        .opacity(model.canInstall ? 1 : 0.45)
    }

    private func resultCard(_ s: InstallSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("ติดตั้งสำเร็จ", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.green)
            row("ไฟล์ใน MOD ทั้งหมด", "\(s.total)")
            row("แทนที่ไฟล์เดิม", "\(s.replaced)")
            row("ตรวจสอบความถูกต้อง", "\(s.verified)/\(s.replaced)")
            if !s.unmatched.isEmpty {
                Text("ไม่พบไฟล์ปลายทาง \(s.unmatched.count) ไฟล์ (ไม่ได้เขียนทับ):")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.top, 4)
                ForEach(Array(s.unmatched.prefix(20)), id: \.self) { name in
                    Text(name)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.orange.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if s.unmatched.count > 20 {
                    Text("... และอีก \(s.unmatched.count - 20) ไฟล์")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Text("ปิดเกมให้สนิทแล้วเปิดใหม่เพื่อดูผล")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func restoreCard(_ r: RestoreSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(
                r.failed == 0 ? "คืนค่าไฟล์เดิมสำเร็จ" : "คืนค่าเสร็จ (มีข้อผิดพลาด)",
                systemImage: r.failed == 0 ? "arrow.uturn.backward.circle.fill" : "exclamationmark.triangle.fill"
            )
            .font(.headline)
            .foregroundStyle(r.failed == 0 ? .green : .orange)
            row("คืนค่าแล้ว", "\(r.restored)")
            row("ล้มเหลว", "\(r.failed)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.red.opacity(0.15))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.red.opacity(0.4), lineWidth: 1))
        )
    }

    private func statusBadge(ok: Bool, okText: String, badText: String) -> some View {
        Text(ok ? okText : badText)
            .font(.caption2.weight(.bold))
            .foregroundStyle(ok ? .green : .white.opacity(0.6))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(ok ? Color.green.opacity(0.15) : Color.white.opacity(0.08))
            )
    }

    private func folderChips(names: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
            ForEach(names, id: \.self) { name in
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.caption2)
                        .foregroundStyle(cyan)
                    Text(name)
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
        }
    }

    private var restoreButton: some View {
        VStack(spacing: 6) {
            Button {
                model.restoreLatest()
            } label: {
                Label("RESTORE BACKUP", systemImage: "arrow.uturn.backward.circle")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.bordered)
            .tint(.orange)
            .disabled(model.isWorking || model.backupCount == 0)
            Text(model.backupCount > 0 ? "มีไฟล์สำรอง \(model.backupCount) ชุด" : "ยังไม่มีไฟล์สำรอง (จะสร้างเมื่อติดตั้ง MOD)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

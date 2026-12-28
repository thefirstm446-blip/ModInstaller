import SwiftUI

struct ContentView: View {
    @StateObject private var model = ModInstallerModel()
    @Environment(\.scenePhase) private var scenePhase

    private enum PickerTarget {
        case game, mod
    }

    private let cyan = Color(red: 0.0, green: 0.9, blue: 1.0)
    private let purple = Color(red: 0.62, green: 0.38, blue: 1.0)

    private var alertShown: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { shown in if !shown { model.errorMessage = nil } }
        )
    }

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
                    signingCard
                    gameCard
                    folderPickerCard
                    modCard
                    statsCard
                    planCard
                    progressCard
                    installButton
                    if let s = model.installSummary { resultCard(s) }
                    if let r = model.restoreSummary { restoreCard(r) }
                    restoreButton
                    appFolderCard
                }
                .padding(18)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { phase in
            if phase == .active { model.refreshAppFolderListing() }
        }
        .alert("แจ้งเตือน", isPresented: alertShown) {
            Button("ตกลง", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private func presentPicker(_ target: PickerTarget) {
        switch target {
        case .game:
            FolderPicker.presentFolder { url in
                model.scanGame(url: url)
            } onCancel: {
                model.statusText = "ยกเลิกการเลือกโฟลเดอร์เกม"
            } onFail: { message in
                model.errorMessage = message
            }
        case .mod:
            FolderPicker.presentImport { url in
                model.importModZip(url: url)
            } onCancel: {
                model.errorMessage = "ยกเลิกการนำเข้า MOD"
            } onFail: { message in
                model.errorMessage = message
            }
        }
    }

    private var signingCard: some View {
        let info = SigningInfo.current
        let warn = !info.warningText.isEmpty
        let color = warn ? Color.orange : Color.green
        return VStack(alignment: .leading, spacing: 6) {
            Label(warn ? "การเซ็นแอป" : "APP SIGNING OK", systemImage: warn ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(color)
            Text(warn ? info.warningText : info.infoText)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(info.diagnosisLines, id: \.self) { line in
                Text(line)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(color.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(color.opacity(0.45), lineWidth: 1))
        )
    }

    private var folderPickerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("FOLDER PICKER TEST", systemImage: "folder.badge.questionmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(cyan)
            row("FOLDER PICKER CALLBACK", model.folderPickerReceived ? "URL RECEIVED" : "-")
            row("SELECTED FOLDER", model.folderPickerName.isEmpty ? "-" : model.folderPickerName)
            row("SELECTED FOLDER PATH", model.folderPickerPath.isEmpty ? "-" : model.folderPickerPath)
            row("SECURITY-SCOPED ACCESS", model.folderScopeStatus)
            row("READ TEST", model.folderReadStatus)
            row("WRITE TEST", model.folderWriteStatus)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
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
                Label("GAME DETECTION", systemImage: "folder.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(cyan)
                Spacer()
                statusBadge(
                    ok: model.gameConnected,
                    okText: "GAME FOUND",
                    badText: model.gameLinkRestoring ? "SCANNING..." : model.gameDetectionStatus
                )
            }
            row("GAME DETECTION STATUS", model.gameLinkRestoring ? "SCANNING..." : model.gameDetectionStatus)
            row("GAME FOLDER CONNECTED", model.gameConnected ? (model.gameName.isEmpty ? model.gameRootDisplay : model.gameName) : "-")
            row("GAME FOLDER LOCATION", model.gameRootDisplay.isEmpty ? "-" : model.gameRootDisplay)
            row("GAME STRUCTURE DETECTED", model.gameStructureText)
            row("TOTAL GAME FILES", model.gameTotalFiles > 0 ? "\(model.gameTotalFiles)" : "-")
            row("GAME ACCESS STATUS", model.gameAccessStatus)
            if !model.gameFolders.isEmpty {
                Text("DETECTED FOLDERS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
                folderChips(names: model.gameFolders)
            }
            if !model.gameMissingFolders.isEmpty {
                Text("ขาด: \(model.gameMissingFolders.joined(separator: ", "))")
                    .font(.caption2)
                    .foregroundStyle(.orange.opacity(0.9))
            }
            if !model.gameCandidates.isEmpty {
                Text("FOUND MULTIPLE LOCATIONS – TAP THE CORRECT GAME FOLDER")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.orange.opacity(0.95))
                VStack(spacing: 6) {
                    ForEach(model.gameCandidates) { candidate in
                        Button {
                            model.confirmGameCandidate(candidate)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "folder.fill")
                                    .font(.caption)
                                    .foregroundStyle(cyan)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.label)
                                        .font(.footnote.monospaced().weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                        .truncationMode(.middle)
                                    Text("\(candidate.score)/\(requiredFolderNames.count) • \(candidate.found.joined(separator: ", "))")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.65))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                Text("USE")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(cyan))
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isWorking || model.gameLinkRestoring)
                    }
                }
            }
            Button {
                presentPicker(.game)
            } label: {
                Label("SELECT GAME FOLDER", systemImage: "folder.badge.plus")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(purple)
            .disabled(model.isWorking || model.gameLinkRestoring)
            Button {
                if !model.scanGameFolder() {
                    presentPicker(.game)
                }
            } label: {
                Label("SCAN GAME FOLDER", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            .tint(purple.opacity(0.9))
            .disabled(model.isWorking || model.gameLinkRestoring)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var modCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("MOD DETECTION", systemImage: "shippingbox.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(cyan)
                Spacer()
                statusBadge(ok: model.modReady, okText: model.modMissingFolders.isEmpty ? "MOD STRUCTURE VALID" : "MOD IMPORTED", badText: "MOD NOT IMPORTED")
            }
            row("MOD DETECTION STATUS", model.modReady ? "MOD IMPORTED" : "NO MOD")
            if !model.modName.isEmpty {
                Text(model.modName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !model.modPath.isEmpty {
                Text(model.modPath)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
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
                Text("ขาด: \(model.modMissingFolders.joined(separator: ", "))")
                    .font(.caption2)
                    .foregroundStyle(.orange.opacity(0.9))
            }
            Button {
                presentPicker(.mod)
            } label: {
                Label("IMPORT MOD ZIP", systemImage: "doc.zipper")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(cyan.opacity(0.75))
            .foregroundStyle(.black)
            .disabled(model.isWorking)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var statsCard: some View {
        HStack(spacing: 12) {
            statTile(title: "TOTAL FILES", value: "\(model.modTotalFiles)", color: cyan)
            statTile(title: "FILES TO REPLACE", value: model.planReady ? "\(model.plannedReplace)" : "-", color: purple)
            statTile(title: "FILES TO ADD", value: model.planReady ? "\(model.plannedAdd)" : "-", color: cyan)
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

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PRE-INSTALL CHECK")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.55))
            checkRow("GAME FOLDER SELECTED", model.gameConnected, badText: nil)
            checkRow("GAME FOLDER READABLE", model.gameReadable, badText: model.gameReady ? "READ ACCESS DENIED" : nil)
            checkRow("GAME FOLDER WRITABLE", model.gameWritable, badText: model.gameReady ? "WRITE ACCESS DENIED" : nil)
            checkRow("MOD ZIP IMPORTED", model.modReady, badText: nil)
            checkRow("MOD STRUCTURE VALID", model.modReady && !model.modFolders.isEmpty, badText: nil)
            checkRow("ALL FILES SCANNED", model.planReady && (model.plannedReplace + model.plannedAdd) == model.modTotalFiles && model.modTotalFiles > 0, badText: nil)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func checkRow(_ title: String, _ ok: Bool, badText: String?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.caption)
                .foregroundStyle(ok ? .green : .red.opacity(0.85))
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(ok ? 0.9 : 0.6))
            Spacer()
            Text(ok ? "OK" : (badText ?? "-"))
                .font(.caption2.weight(.bold))
                .foregroundStyle(ok ? .green : .orange)
        }
    }

    private func resultCard(_ s: InstallSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("ติดตั้งสำเร็จ", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(.green)
            row("โฟลเดอร์ / โฟลเดอร์ย่อย", "\(s.folderCount) / \(s.subfolderCount)")
            row("ไฟล์ใน MOD ทั้งหมด", "\(s.total)")
            row("แทนที่ไฟล์เดิม", "\(s.replaced)")
            row("เพิ่มไฟล์ใหม่", "\(s.added)")
            row("ตรวจสอบความถูกต้อง", "\(s.verified)/\(s.replaced + s.added)")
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
            Text(model.backupCount > 0 ? "มีไฟล์สำรอง \(model.backupCount) ชุด" : "ยังไม่มีไฟล์สำรอง")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private var appFolderCard: some View {
        VStack(spacing: 6) {
            Button {
                model.scanAppFolders()
            } label: {
                Label("USE APP FOLDER (สำรอง)", systemImage: "folder.badge.gearshape")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .tint(cyan)
            .disabled(model.isWorking)
            Text("ในโฟลเดอร์แอป: \(model.appFolderListing)")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(2)
        }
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
}

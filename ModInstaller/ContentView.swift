import SwiftUI

struct ContentView: View {
    @StateObject private var model = ModInstallerModel()
    @State private var showModPicker = false
    @State private var showGamePicker = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.06, blue: 0.13), Color(red: 0.10, green: 0.09, blue: 0.24)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    header
                    modCard
                    gameCard
                    installButton
                    progressCard
                    if let s = model.installSummary { resultCard(s) }
                    if let r = model.restoreSummary { restoreCard(r) }
                    if let e = model.errorMessage { errorCard(e) }
                    restoreButton
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showModPicker) {
            FolderPicker { url in model.selectMod(url: url) }
        }
        .sheet(isPresented: $showGamePicker) {
            FolderPicker { url in model.selectGame(url: url) }
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(Color.white.opacity(0.07))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "wrench.and.screwdriver.fill")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [.cyan, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
            Text("MOD Installer")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [.cyan, .purple], startPoint: .leading, endPoint: .trailing))
            Text("ติดตั้ง MOD Skin ให้เกม RoV บน iPhone")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var modCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("โฟลเดอร์ MOD", systemImage: "shippingbox.fill")
                .font(.headline)
                .foregroundStyle(.white)
            Text(model.modName.isEmpty ? "ยังไม่ได้เลือก" : model.modName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(model.modName.isEmpty ? .white.opacity(0.5) : .white)
                .lineLimit(1)
                .truncationMode(.middle)
            if model.fileCount > 0 || model.folderCount > 0 {
                Text("พบ \(model.fileCount) ไฟล์ และ \(model.folderCount) โฟลเดอร์")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }
            Button {
                showModPicker = true
            } label: {
                Label("Select MOD Folder", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan.opacity(0.85))
            .disabled(model.isWorking)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var gameCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("โฟลเดอร์เกม", systemImage: "gamecontroller.fill")
                .font(.headline)
                .foregroundStyle(.white)
            Text(model.gameName.isEmpty ? "ยังไม่ได้เลือก" : model.gameName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(model.gameName.isEmpty ? .white.opacity(0.5) : .white)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("เลือกโฟลเดอร์เกม RoV ที่เห็นใน Files (On My iPhone)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
            Button {
                showGamePicker = true
            } label: {
                Label("Select Game Folder", systemImage: "folder")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
            .disabled(model.isWorking)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private var installButton: some View {
        Button {
            model.install()
        } label: {
            HStack {
                Image(systemName: "arrow.down.to.line.alt")
                Text("Install MOD")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .buttonStyle(.borderedProminent)
        .tint(.purple)
        .disabled(!model.canInstall)
        .opacity(model.canInstall ? 1 : 0.5)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: model.progress)
                .tint(.cyan)
            HStack {
                Text(model.statusText)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text("\(Int((model.progress * 100).rounded()))%")
                    .font(.footnote.monospacedDigit().weight(.bold))
                    .foregroundStyle(.cyan)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func resultCard(_ s: InstallSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                s.failed == 0 ? "ติดตั้งสำเร็จ" : "ติดตั้งเสร็จ (มีข้อผิดพลาด)",
                systemImage: s.failed == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
            )
            .font(.headline)
            .foregroundStyle(s.failed == 0 ? .green : .orange)
            row("ไฟล์ทั้งหมด", "\(s.total)")
            row("แทนที่ไฟล์เดิม", "\(s.replaced)")
            row("เพิ่มไฟล์ใหม่", "\(s.added)")
            row("ล้มเหลว", "\(s.failed)")
            if !s.unmatched.isEmpty {
                Text("ไฟล์ที่ไม่มีในเกม:")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.top, 4)
                ForEach(Array(s.unmatched.prefix(15)), id: \.self) { name in
                    Text(name)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.orange.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if s.unmatched.count > 15 {
                    Text("... และอีก \(s.unmatched.count - 15) ไฟล์")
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
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.red.opacity(0.15))
        )
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
    }

    private var restoreButton: some View {
        VStack(spacing: 6) {
            Button(role: .destructive) {
                model.restoreLatest()
            } label: {
                Label("Restore Original Files", systemImage: "arrow.uturn.backward.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            .disabled(model.isWorking || model.backupCount == 0)
            if model.backupCount > 0 {
                Text("มีไฟล์สำรอง \(model.backupCount) ชุด")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

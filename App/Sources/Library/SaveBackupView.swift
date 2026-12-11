import SwiftUI
import UniformTypeIdentifiers

struct SaveBackupView: View {
    @ObservedObject private var manager = SaveBackupManager.shared
    @ObservedObject private var core = EmulatorCore.shared
    @ObservedObject private var library = GameLibrary.shared
    @State private var exporting = false
    @State private var exportDocument: BackupDocument?
    @State private var importing = false
    @State private var confirmingRestore = false
    @State private var restoreURL: URL?
    @State private var notice: Notice?

    private struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    private var canChangeFiles: Bool { core.currentGame == nil && !library.isScanning }

    var body: some View {
        ThemedForm {
            Section {
                Button {
                    Task { await exportBackup() }
                } label: {
                    Label("ZIP 내보내기", systemImage: "square.and.arrow.up")
                }
                Button {
                    importing = true
                } label: {
                    Label("ZIP에서 복원", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("파일 백업")
            } footer: {
                if canChangeFiles {
                    Text("게임 내 저장 데이터, 빠른 저장, 치트, 커스텀 표지를 하나의 ZIP 파일에 보관합니다.")
                } else {
                    Text("게임을 종료하고 보관함 갱신이 끝나면 백업하거나 복원할 수 있습니다.")
                }
            }
            .disabled(!canChangeFiles)

            Section {
                if manager.iCloudAvailable {
                    Button {
                        Task { await perform { try await manager.saveToICloud() } }
                    } label: {
                        Label("iCloud Drive에 백업", systemImage: "icloud.and.arrow.up")
                    }
                    .disabled(!canChangeFiles)

                    if manager.cloudBackups.isEmpty {
                        Text("iCloud Drive에 저장된 백업이 없습니다.")
                            .foregroundStyle(Theme.secondaryText)
                    }
                    ForEach(manager.cloudBackups, id: \.self) { url in
                        Button {
                            selectBackup(url)
                        } label: {
                            Label(url.lastPathComponent, systemImage: "icloud.and.arrow.down")
                        }
                        .accessibilityHint("이 백업에서 복원")
                        .disabled(!canChangeFiles)
                    }
                } else if !manager.isBusy {
                    Text("iCloud Drive를 사용할 수 없습니다. 기기 설정에서 로그인과 iCloud Drive를 확인해 주세요. ZIP 내보내기와 복원은 파일 앱에서 사용할 수 있습니다.")
                        .foregroundStyle(Theme.secondaryText)
                }
            } header: {
                Text("iCloud Drive")
            }

            if manager.isBusy {
                ProgressView("세이브 백업 작업 중…")
            }
        }
        .navigationTitle("세이브 백업")
        .navigationBarBackButtonHidden(manager.isBusy)
        .interactiveDismissDisabled(manager.isBusy)
        .allowsHitTesting(!manager.isBusy)
        .task { await perform { try await manager.refreshCloudBackups() } }
        .refreshable { await perform { try await manager.refreshCloudBackups() } }
        .onDisappear { if !exporting { removeExport() } }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .zip,
                      defaultFilename: exportDocument?.url.deletingPathExtension().lastPathComponent) { result in
            if case .failure(let error) = result { showError(error) }
            removeExport()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip]) { result in
            switch result {
            case .success(let url): selectBackup(url)
            case .failure(let error): showError(error)
            }
        }
        .alert("선택한 백업에서 복원할까요?", isPresented: $confirmingRestore, presenting: restoreURL) { url in
            Button("복원", role: .destructive) { Task { await restore(url) } }
            Button("취소", role: .cancel) { restoreURL = nil }
        } message: { url in
            Text("\(url.lastPathComponent)\n백업에 포함된 저장 폴더를 교체합니다. 해당 폴더에서 백업에 없는 파일은 삭제됩니다.")
        }
        .alert(item: $notice) { notice in
            Alert(title: Text(notice.title), message: Text(notice.message), dismissButton: .default(Text("확인")))
        }
    }

    private func selectBackup(_ url: URL) {
        restoreURL = url
        confirmingRestore = true
    }

    private func exportBackup() async {
        guard canChangeFiles else { return }
        removeExport()
        await perform {
            exportDocument = BackupDocument(url: try await manager.exportBackupArchive())
            exporting = true
        }
    }

    private func removeExport() {
        if let url = exportDocument?.url {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        exportDocument = nil
    }

    private func restore(_ url: URL) async {
        restoreURL = nil
        guard canChangeFiles else {
            notice = Notice(title: "복원할 수 없습니다", message: "게임을 종료하고 보관함 갱신이 끝난 뒤 다시 시도해 주세요.")
            return
        }
        await perform {
            let count = try await manager.importBackupArchive(from: url)
            library.refresh()
            notice = Notice(title: "복원 완료", message: "파일 \(count)개를 복원했습니다.")
        }
    }

    private func perform(_ operation: () async throws -> Void) async {
        do { try await operation() } catch { showError(error) }
    }

    private func showError(_ error: Error) {
        notice = Notice(title: "백업 작업을 완료할 수 없습니다", message: error.localizedDescription)
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    let url: URL

    init(url: URL) { self.url = url }

    init(configuration: ReadConfiguration) throws {
        throw CocoaError(.fileReadUnsupportedScheme)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url: url, options: [])
    }
}

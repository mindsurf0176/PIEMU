import AzaharCore
import SwiftUI
import UniformTypeIdentifiers

struct CheatSheetView: View {
    let titleIDString: String
    let gameTitle: String

    @Environment(\.dismiss) private var dismiss
    @State private var manager: CheatManager?
    @State private var entries: [CheatEntry] = []
    @State private var editing = false
    @State private var importing = false
    @State private var name = ""
    @State private var code = ""
    @State private var formError: String?
    @State private var errorMessage: String?
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    if let loadError {
                        Text(loadError).foregroundStyle(Theme.secondaryText)
                        Button("다시 불러오기", action: load)
                    } else if entries.isEmpty {
                        Text("등록된 치트가 없습니다. 코드를 입력하거나 텍스트 파일을 가져오세요.")
                            .foregroundStyle(Theme.secondaryText)
                    }
                    ForEach(entries) { entry in
                        Toggle(isOn: Binding(get: { entries.first { $0.id == entry.id }?.isEnabled ?? false },
                                             set: { setEnabled($0, id: entry.id) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.name)
                                if !entry.notes.isEmpty {
                                    Text(entry.notes).font(.footnote).foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                    .onDelete { indices in
                        var updated = entries
                        updated.remove(atOffsets: indices)
                        save(updated)
                    }
                } header: {
                    Text(gameTitle)
                } footer: {
                    if manager != nil {
                        Text("변경 사항은 실행 중인 게임과 다음 실행에 즉시 반영됩니다.")
                    }
                }

                if manager != nil {
                    Section {
                        Button {
                            name = ""
                            code = ""
                            formError = nil
                            editing = true
                        } label: {
                            Label("치트 추가", systemImage: "plus")
                        }
                        Button {
                            importing = true
                        } label: {
                            Label("치트 파일(.txt) 가져오기", systemImage: "square.and.arrow.down")
                        }
                    }
                }
            }
            .navigationTitle("치트")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
                if !entries.isEmpty { ToolbarItem(placement: .primaryAction) { EditButton() } }
            }
            .task(id: titleIDString) { load() }
            .sheet(isPresented: $editing) { editor }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText], onCompletion: importFile)
            .alert("치트 작업을 완료할 수 없습니다", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) {
                Button("확인", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var editor: some View {
        NavigationStack {
            ThemedForm {
                TextField("치트 이름", text: $name)
                Section {
                    TextEditor(text: $code)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 120)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Gateway 코드")
                } header: {
                    Text("Gateway 코드")
                } footer: {
                    Text("한 줄에 8자리 16진수 두 개를 입력하세요. 예: 1234ABCD 00000001")
                }
                if let formError {
                    Text(formError).foregroundStyle(Theme.danger)
                }
            }
            .navigationTitle("치트 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { editing = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", action: addEntry)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || code.isEmpty)
                }
            }
        }
    }

    private func load() {
        do {
            let manager = try CheatManager(titleIDString: titleIDString)
            entries = try manager.load()
            self.manager = manager
            loadError = nil
        } catch {
            manager = nil
            entries = []
            loadError = error.localizedDescription
        }
    }

    private func addEntry() {
        guard let manager else { return }
        do {
            let entry = try CheatManager.makeEntry(name: name, code: code)
            let updated = entries + [entry]
            try manager.save(updated)
            entries = updated
            reloadLiveCheats()
            editing = false
        } catch {
            formError = error.localizedDescription
        }
    }

    private func setEnabled(_ isEnabled: Bool, id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        var updated = entries
        updated[index].isEnabled = isEnabled
        save(updated)
    }

    private func save(_ updated: [CheatEntry]) {
        guard let manager else { return }
        do {
            try manager.save(updated)
            entries = updated
            reloadLiveCheats()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reloadLiveCheats() {
        if let id = UInt64(titleIDString, radix: 16), id != 0, az_running_title_id() == id {
            az_reload_cheats(id)
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            guard url.pathExtension.lowercased() == "txt" else { throw CocoaError(.fileReadCorruptFile) }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let imported = try CheatManager.parse(Data(contentsOf: url))
            guard !imported.isEmpty else {
                errorMessage = "파일에 Gateway 치트 코드가 없습니다."
                return
            }
            var updated = entries
            for entry in imported where !updated.contains(where: { $0.name == entry.name && $0.codeLines == entry.codeLines }) {
                updated.append(entry)
            }
            if updated != entries { save(updated) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

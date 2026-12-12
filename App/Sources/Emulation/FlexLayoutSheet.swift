import AzaharCore
import SwiftUI
import UniformTypeIdentifiers

/// In-game quick sheet for switching Manic EMU skins and adjusting screen / FLEX layout.
struct FlexLayoutSheet: View {
    @ObservedObject private var s = AppSettings.shared
    @ObservedObject private var catalog = ManicSkinCatalog.shared
    @ObservedObject private var core = EmulatorCore.shared
    @ObservedObject private var store = StoreManager.shared
    @Environment(\.dismiss) private var dismiss

    private enum ActiveModal: Identifiable {
        case importer
        case paywall
        var id: Int { self == .importer ? 1 : 2 }
    }

    @State private var activeModal: ActiveModal?
    @State private var isImporting = false
    @State private var importError: String?

    private var activeSkin: ManicSkin? { catalog.skin(for: s.skinID) }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section("스킨 선택") {
                    ForEach(catalog.skins) { skin in
                        skinRow(title: skin.name,
                                subtitle: skin.isFlex ? "투명 버튼 + 화면 배치 자유 조절" : (skin.isBundled ? "PIEMU 기본 탑재 스킨" : "가져온 커스텀 스킨"),
                                selected: s.skinID == skin.id) {
                            s.skinID = skin.id
                        }
                    }
                    skinRow(title: "PIEMU 기본",
                            subtitle: "기본 가상 컨트롤러와 화면 배치 사용",
                            selected: s.skinID == ManicSkin.noneID) {
                        s.skinID = ManicSkin.noneID
                    }
                    Button {
                        if store.isUnlocked(.premiumSkins) {
                            activeModal = .importer
                        } else {
                            activeModal = .paywall
                        }
                    } label: {
                        HStack {
                            if isImporting {
                                ProgressView().controlSize(.small)
                                Text("스킨 가져오는 중…")
                            } else {
                                Label("커스텀 스킨(.manicskin / .deltaskin) 가져오기…", systemImage: "square.and.arrow.down")
                            }
                            Spacer()
                            if !store.isUnlocked(.premiumSkins) {
                                ProLockBadge()
                            }
                        }
                    }
                    .disabled(isImporting)
                }

                if activeSkin?.isFlex == true {
                    Section {
                        Picker("화면 배치", selection: Binding(get: { s.flexPreset }, set: { s.flexPreset = $0 })) {
                            ForEach(FlexScreenPreset.allCases) { Text($0.title).tag($0) }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("화면 크기 배율")
                                Spacer()
                                Text(String(format: "%.0f%%", s.flexScale * 100)).monospacedDigit().foregroundStyle(Theme.secondaryText)
                            }
                            Slider(value: $s.flexScale, in: 0.65...1.25, step: 0.01)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("화면 간격")
                                Spacer()
                                Text("\(Int(s.flexGap)) pt").monospacedDigit().foregroundStyle(Theme.secondaryText)
                            }
                            Slider(value: $s.flexGap, in: 0...60, step: 1)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("세로 위치 오프셋")
                                Spacer()
                                Text("\(Int(s.flexOffsetY)) pt").monospacedDigit().foregroundStyle(Theme.secondaryText)
                            }
                            Slider(value: $s.flexOffsetY, in: -80...80, step: 2)
                        }
                        Button("FLEX 배치 기본값으로 초기화") {
                            s.resetFlexLayout()
                        }
                    } header: {
                        Text("FLEX 화면 세부 조절")
                    }
                } else if activeSkin == nil {
                    Section("PIEMU 화면 배치") {
                        Picker("가로 화면 배치", selection: Binding(get: { s.landscapeLayout }, set: { s.landscapeLayout = $0 })) {
                            ForEach(AppSettings.ScreenLayout.allCases) { Text($0.title).tag($0) }
                        }
                        Picker("세로 화면 배치", selection: Binding(get: { s.portraitLayout }, set: { s.portraitLayout = $0 })) {
                            ForEach(AppSettings.PortraitLayout.allCases) { Text($0.title).tag($0) }
                        }
                        if s.landscapeLayout == .largeSmall {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("큰 화면 / 작은 화면 비율")
                                    Spacer()
                                    Text(String(format: "%.1f×", s.largeScreenProportion)).monospacedDigit().foregroundStyle(Theme.secondaryText)
                                }
                                Slider(value: $s.largeScreenProportion, in: 1.0...8.0, step: 0.25)
                            }
                            Picker("작은 화면 위치", selection: Binding(get: { s.smallScreenPosition }, set: { s.smallScreenPosition = $0 })) {
                                ForEach(AppSettings.SmallScreenPosition.allCases) { Text($0.title).tag($0) }
                            }
                        }
                        Stepper("화면 간격 \(s.screenGap) px", value: $s.screenGap, in: 0...60, step: 2)
                    }
                    .onChange(of: s.landscapeLayout) { _ in core.reloadSettings() }
                    .onChange(of: s.portraitLayout) { _ in core.reloadSettings() }
                    .onChange(of: s.largeScreenProportion) { _ in core.reloadSettings() }
                    .onChange(of: s.smallScreenPosition) { _ in core.reloadSettings() }
                    .onChange(of: s.screenGap) { _ in core.reloadSettings() }
                }

                Section("공통 표시 설정") {
                    Toggle("상하 화면 전환", isOn: $s.swapScreens)
                        .onChange(of: s.swapScreens) { val in
                            az_swap_screens(val)
                        }
                    Toggle("가상 버튼 숨기기", isOn: $s.hideVirtualControls)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("가상 버튼 투명도")
                            Spacer()
                            Text("\(Int(s.controllerOpacity * 100))%").monospacedDigit().foregroundStyle(Theme.secondaryText)
                        }
                        Slider(value: $s.controllerOpacity, in: 0.15...1.0, step: 0.05)
                    }
                    if let skin = activeSkin, !skin.isFlex {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("스킨 베젤 투명도")
                                Spacer()
                                Text("\(Int(s.skinOpacity * 100))%").monospacedDigit().foregroundStyle(Theme.secondaryText)
                            }
                            Slider(value: $s.skinOpacity, in: 0.2...1.0, step: 0.05)
                        }
                    }
                }
            }
            .tint(Theme.accent)
            .themedList()
            .navigationTitle("스킨 및 레이아웃")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") {
                        core.reloadSettings()
                        dismiss()
                    }
                }
            }
            .sheet(item: $activeModal) { modal in
                switch modal {
                case .importer:
                    SkinDocumentPicker(
                        onPick: { url in
                            activeModal = nil
                            isImporting = true
                            Task {
                                do {
                                    let imported = try await catalog.importSkinAsync(from: url, removeSourceAfter: true)
                                    s.skinID = imported.id
                                } catch {
                                    importError = error.localizedDescription
                                }
                                isImporting = false
                            }
                        },
                        onCancel: { activeModal = nil }
                    )
                    .ignoresSafeArea()
                case .paywall:
                    ProPaywallView(highlightedFeature: .premiumSkins)
                }
            }
            .alert("스킨 가져오기 실패", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
        }
    }

    private func skinRow(title: String, subtitle: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                        .font(.title3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

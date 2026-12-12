import AzaharCore
import SwiftUI
import UniformTypeIdentifiers

/// Modern minimal settings with instant performance preset switcher and monochrome grouped cards.
struct SettingsView: View {
    var isTab = false
    @ObservedObject private var s = AppSettings.shared
    @ObservedObject private var catalog = ManicSkinCatalog.shared
    @ObservedObject private var core = EmulatorCore.shared
    @ObservedObject private var performance = PerformanceManager.shared
    @ObservedObject private var store = StoreManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var paywallFeature: ProFeature?
    @State private var showProPaywall = false
    @State private var demoLicenses = ["licenses", "licensedetail"].contains(UserDefaults.standard.string(forKey: "uiDemo") ?? "")

    private let quickPresets: [(PerformancePreset, String)] = [
        (.batterySaver, "절전"),
        (.performance, "속도"),
        (.balanced, "균형"),
        (.quality, "화질"),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                // Instant 1-tap Performance Preset Strip
                VStack(alignment: .leading, spacing: 10) {
                    PIEMUSectionHeader(title: "성능 프리셋", trailing: "클럭 \(s.effectiveCPUClock)%")
                    VStack(spacing: 0) {
                        HStack(spacing: 4) {
                            ForEach(quickPresets, id: \.0.id) { preset, shortLabel in
                                let active = s.performancePreset == preset
                                Button {
                                    Haptics.select()
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        performance.apply(preset: preset)
                                    }
                                } label: {
                                    Text(shortLabel)
                                        .font(.caption.weight(active ? .semibold : .medium))
                                        .foregroundStyle(active ? Theme.onInk : Theme.secondaryText)
                                        .frame(maxWidth: .infinity, minHeight: 36)
                                        .background(active ? Theme.ink : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(5)
                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .padding(12)

                        Divider().overlay(Theme.separator)

                        navRow("상세 성능 및 발열 상태", icon: "gauge.with.dots.needle.67percent",
                               value: performance.thermalState == .nominal ? "정상" : "주의") {
                            PerformancePresetView()
                        }
                    }
                    .cleanSurface(radius: 18)
                }

                // Core play controls
                group("화면 및 조작") {
                    navRow("스킨 및 화면 배치", icon: "ipad.landscape", value: catalog.displayName(for: s.skinID)) {
                        SkinLayoutSettings()
                    }
                    groupDivider
                    navRow("그래픽", icon: "sparkles.tv", value: s.resolutionFactor == 0 ? "자동" : "\(s.resolutionFactor)×") {
                        GraphicsSettings()
                    }
                    groupDivider
                    navRow("컨트롤러 및 조작", icon: "gamecontroller") {
                        ControlSettings()
                    }
                    groupDivider
                    navRow("오디오", icon: "speaker.wave.2", value: "\(Int(s.volume * 100))%") {
                        AudioSettings()
                    }
                }

                // Handheld (DS / GBA / GBC / GB) quick preferences
                group("DS · GBA · GBC · GB") {
                    Toggle("자동 이어하기 저장", isOn: $s.handheldAutoResume)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    groupDivider
                    HStack(spacing: 12) {
                        Text("화면 필터")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Picker("화면 필터", selection: Binding(get: { s.handheldFilter }, set: { s.handheldFilter = $0 })) {
                            ForEach(AppSettings.HandheldFilter.allCases) { f in
                                Text(f.title).tag(f)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 210)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                // Data & System
                group("데이터 및 시스템") {
                    navRow("세이브 백업 및 복원", icon: "icloud.and.arrow.up", value: "ZIP · iCloud") {
                        SaveBackupView()
                    }
                    groupDivider
                    navRow("멀티플레이", icon: "wifi", value: s.nickname) {
                        MultiplayerSettings()
                    }
                    groupDivider
                    navRow("성능 및 빠른 저장", icon: "bolt", value: "배속 \(s.fastForwardSpeed)%") {
                        PerformanceSettings()
                    }
                    groupDivider
                    navRow("시스템", icon: "cpu", value: s.isNew3DS ? "확장 모델" : "기본 모델") {
                        SystemSettings()
                    }
                    groupDivider
                    navRow("가져오기 및 설치", icon: "tray.and.arrow.down",
                           value: s.deleteCIAAfterInstall ? "설치 후 삭제" : "설치 후 보관") {
                        ImportSettings()
                    }
                }

                // Understated PIEMU Pro card
                Button {
                    Haptics.tap(.light)
                    showProPaywall = true
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: store.isPro ? "checkmark.seal.fill" : "crown",
                                 color: store.isPro ? Theme.positive : Theme.led, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(store.isPro ? "PIEMU Pro 사용 중" : "PIEMU Pro")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                if !store.isPro {
                                    PIEMUBadge(title: "1회 구매", tint: Theme.led)
                                }
                            }
                            Text(store.isPro ? "모든 프리미엄 기능이 활성화되었습니다" : "커스텀 스킨 · 고급 그래픽 · 치트 · 커스텀 표지")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .padding(14)
                    .cleanSurface(radius: 18)
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.98))

                // Info
                group("정보") {
                    navRow("개발자 옵션", icon: "hammer", value: s.perfOverlay.shortTitle) {
                        DeveloperSettings()
                    }
                    groupDivider
                    navRow("정보 및 오픈소스 라이선스", icon: "info.circle", value: "v1.0.0") {
                        AboutView()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .pageBackground()
        .tint(Theme.ink)
        .navigationTitle(L10n.Settings.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $demoLicenses) {
            if UserDefaults.standard.string(forKey: "uiDemo") == "licensedetail",
               let azahar = LicenseCatalog.all.first(where: { $0.name == "Azahar" }) {
                LicenseDetail(entry: azahar)
            } else {
                LicensesView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if !isTab { Button(L10n.Common.done) { dismiss() } }
            }
        }
        .onDisappear { core.reloadSettings() }
        .sheet(item: $paywallFeature) { feature in
            ProPaywallView(highlightedFeature: feature)
        }
        .sheet(isPresented: $showProPaywall) {
            ProPaywallView()
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PIEMUSectionHeader(title: title)
            VStack(spacing: 0) {
                content()
            }
            .cleanSurface(radius: 18)
        }
    }

    private var groupDivider: some View {
        Divider().overlay(Theme.separator).padding(.leading, 52)
    }

    private func navRow<D: View>(_ title: String, icon: String, value: String? = nil,
                                 @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink {
            destination().onDisappear { core.reloadSettings() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 24)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 4)
                if let value {
                    Text(value)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pages

private enum SkinSettingsModal: Identifiable {
    case importer
    case paywall
    var id: Int { self == .importer ? 1 : 2 }
}

private struct SkinLayoutSettings: View {
    @ObservedObject private var s = AppSettings.shared
    @ObservedObject private var catalog = ManicSkinCatalog.shared
    @ObservedObject private var store = StoreManager.shared
    @State private var activeModal: SkinSettingsModal?
    @State private var isImporting = false
    @State private var importError: String?

    private var activeSkin: ManicSkin? { catalog.skin(for: s.skinID) }

    private var bgColorBinding: Binding<Color> {
        Binding(
            get: { Color(red: s.bgRed, green: s.bgGreen, blue: s.bgBlue) },
            set: { newColor in
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
                if UIColor(newColor).getRed(&r, green: &g, blue: &b, alpha: &a) {
                    s.bgRed = Double(r)
                    s.bgGreen = Double(g)
                    s.bgBlue = Double(b)
                }
            }
        )
    }

    var body: some View {
        ThemedForm {
            Section {
                ForEach(catalog.skins) { skin in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(skin.name).font(.body.weight(.semibold))
                            Text(skin.isFlex ? "투명 버튼 + 화면 크기·위치 자유 조절" : (skin.isBundled ? "PIEMU 기본 탑재 스킨" : "가져온 커스텀 스킨"))
                                .font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        Spacer()
                        if s.skinID == skin.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { s.skinID = skin.id }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !skin.isBundled {
                            Button("삭제", role: .destructive) {
                                if s.skinID == skin.id { s.skinID = ManicSkin.noneID }
                                catalog.deleteSkin(skin)
                            }
                        }
                    }
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PIEMU 기본").font(.body.weight(.semibold))
                        Text("스킨 이미지 없이 기본 가상 컨트롤러와 화면 배치 사용")
                            .font(.caption).foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    if s.skinID == ManicSkin.noneID {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { s.skinID = ManicSkin.noneID }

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
            } header: {
                Text("레이아웃 스킨")
            } footer: {
                Text("PIEMU 기본 컨트롤러를 사용하거나 호환되는 커스텀 스킨(.manicskin / .deltaskin)을 가져와 적용할 수 있습니다.")
            }

            Section("스킨 및 버튼 표시") {
                Toggle("상하 화면 전환", isOn: $s.swapScreens)
                Toggle("가상 버튼 항상 숨기기", isOn: $s.hideVirtualControls)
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

            if activeSkin?.isFlex == true {
                Section("FLEX 화면 세부 조절") {
                    Picker("화면 배치", selection: Binding(get: { s.flexPreset }, set: { s.flexPreset = $0 })) {
                        ForEach(FlexScreenPreset.allCases) { Text($0.title).tag($0) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("화면 크기 배율")
                            Spacer()
                            Text("\(Int(s.flexScale * 100))%").monospacedDigit().foregroundStyle(Theme.secondaryText)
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
                    Button("FLEX 배치 초기화") { s.resetFlexLayout() }
                }
            }

            Section {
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
                Picker("단일 화면 종횡비", selection: Binding(get: { s.aspectRatio }, set: { s.aspectRatio = $0 })) {
                    ForEach(AppSettings.AspectRatioOption.allCases) { Text($0.title).tag($0) }
                }
                Toggle("정수 배율 스케일링", isOn: $s.useIntegerScaling)
                Toggle("90° 세로 회전 (업라이트)", isOn: $s.uprightScreen)
            } header: {
                Text("코어 화면 배치 (PIEMU 기본 모드)")
            }

            Section("배경색") {
                ColorPicker("여백 배경색", selection: bgColorBinding, supportsOpacity: false)
                if s.bgRed > 0 || s.bgGreen > 0 || s.bgBlue > 0 {
                    Button("기본 검정으로 복원") {
                        s.bgRed = 0; s.bgGreen = 0; s.bgBlue = 0
                    }
                }
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.skinsAndLayout)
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

private struct GraphicsSettings: View {
    @ObservedObject private var s = AppSettings.shared
    @ObservedObject private var store = StoreManager.shared
    @State private var showPaywall = false

    private var resolutionBinding: Binding<Int> {
        Binding(
            get: { s.resolutionFactor },
            set: { newValue in
                if newValue >= 4 && !store.isUnlocked(.advancedGraphics) {
                    showPaywall = true
                    return
                }
                if s.resolutionFactor != newValue {
                    s.resolutionFactor = newValue
                    s.sessionResolutionOverride = nil
                    s.markCustomPresetIfNeeded()
                }
            }
        )
    }

    private var textureFilterBinding: Binding<Int> {
        Binding(
            get: { s.textureFilter },
            set: { newValue in
                if newValue != 0 && !store.isUnlocked(.advancedGraphics) {
                    showPaywall = true
                    return
                }
                s.textureFilter = newValue
            }
        )
    }

    private func proToggle(_ keyPath: ReferenceWritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { s[keyPath: keyPath] },
            set: { newValue in
                if newValue && !store.isUnlocked(.advancedGraphics) {
                    showPaywall = true
                    return
                }
                s[keyPath: keyPath] = newValue
            }
        )
    }

    var body: some View {
        ThemedForm {
            Section {
                Picker("그래픽 백엔드", selection: $s.graphicsAPI) {
                    Text("Vulkan (MoltenVK)").tag(2)
                    Text("소프트웨어 (호환)").tag(0)
                }
                Picker("내부 해상도", selection: resolutionBinding) {
                    Text("자동 (창 크기 맞춤)").tag(0)
                    ForEach(1...10, id: \.self) { factor in
                        let suffix = (factor >= 4 && !store.isUnlocked(.advancedGraphics)) ? " · Pro" : ""
                        Text("\(factor)× (\(400 * factor)×\(240 * factor))\(suffix)").tag(factor)
                    }
                }
                Toggle("선형 필터링", isOn: $s.linearFiltering)
                Picker("텍스처 필터", selection: textureFilterBinding) {
                    let proTag = store.isUnlocked(.advancedGraphics) ? "" : " (Pro)"
                    Text("없음").tag(0)
                    Text("Anime4K\(proTag)").tag(1)
                    Text("Bicubic\(proTag)").tag(2)
                    Text("ScaleForce\(proTag)").tag(3)
                    Text("xBRZ\(proTag)").tag(4)
                    Text("MMPX\(proTag)").tag(5)
                }
                Picker("텍스처 샘플링", selection: $s.textureSampling) {
                    Text("게임 제어").tag(0); Text("최근접 (도트)").tag(1); Text("선형").tag(2)
                }
                Toggle("수직 동기화 (VSync)", isOn: $s.vsync)
                Toggle("중복 프레임 건너뛰기", isOn: Binding(
                    get: { s.skipDuplicateFrames },
                    set: { s.skipDuplicateFrames = $0; s.markCustomPresetIfNeeded() }
                ))
            } header: { Text("기본 렌더링") } footer: {
                Text("대부분의 기기에서는 Vulkan + 2×~3× 해상도가 적합합니다. 4× 이상 고해상도와 텍스처 업스케일 필터는 PIEMU Pro에서 지원합니다.")
            }

            Section {
                Toggle("하드웨어 셰이더", isOn: $s.useHWShader)
                Picker("셰이더 생성기", selection: $s.spirvShaderGen) {
                    Text("SPIR-V (권장)").tag(true)
                    Text("GLSL").tag(false)
                }
                Toggle("SPIR-V 최적화 끄기", isOn: $s.disableSpirvOptimizer)
                Toggle("정확한 셰이더 곱셈", isOn: $s.accurateMul)
                Toggle("비동기 셰이더 컴파일", isOn: Binding(
                    get: { s.asyncShaders },
                    set: { s.asyncShaders = $0; s.markCustomPresetIfNeeded() }
                ))
                Toggle("비동기 프레젠테이션", isOn: Binding(
                    get: { s.asyncPresentation },
                    set: { s.asyncPresentation = $0; s.markCustomPresetIfNeeded() }
                ))
                Toggle("디스크 셰이더 캐시", isOn: $s.diskShaderCache)
                Toggle("오른쪽 눈 렌더링 끄기", isOn: Binding(
                    get: { s.disableRightEyeRender },
                    set: { s.disableRightEyeRender = $0; s.markCustomPresetIfNeeded() }
                ))
                Toggle("GPU 타이밍 시뮬레이션", isOn: $s.simulateGPUTimings)
                Stepper("렌더 스레드 지연 \(s.delayGameRenderThreadUs) µs", value: $s.delayGameRenderThreadUs, in: 0...5000, step: 250)
            } header: { Text("셰이더 및 고급 렌더링") } footer: {
                Text("정확한 셰이더 곱셈과 하드웨어 셰이더는 그래픽 깨짐을 줄여 주며, 오른쪽 눈 렌더링을 끄면 일부 게임 속도가 향상되지만 깜빡임이 생길 수 있습니다.")
            }

            Section {
                Picker("입체 3D 모드", selection: $s.render3D) {
                    Text("끔").tag(0)
                    Text("좌우 나란히").tag(1)
                    Text("좌우 나란히 (전체)").tag(2)
                    Text("애나글리프 (적청)").tag(3)
                    Text("인터레이스").tag(4)
                    Text("역 인터레이스").tag(5)
                    Text("Cardboard VR").tag(6)
                }
                Stepper("3D 깊이 \(s.factor3D)%", value: $s.factor3D, in: 0...100, step: 5)
                Picker("단안 렌더링 기준 (3D 끔)", selection: $s.monoRenderOption) {
                    Text("왼쪽 눈").tag(0)
                    Text("오른쪽 눈").tag(1)
                }
                Toggle("좌우 눈 반전", isOn: $s.swapEyes3D)
            } header: { Text("입체 3D") }

            Section {
                Toggle("커스텀 텍스처 사용", isOn: proToggle(\.customTextures))
                Toggle("커스텀 텍스처 미리 불러오기", isOn: proToggle(\.preloadTextures))
                Toggle("비동기 커스텀 텍스처 로드", isOn: $s.asyncCustomLoading)
                Toggle("텍스처 덤프", isOn: proToggle(\.dumpTextures))
            } header: {
                HStack {
                    Text("커스텀 텍스처")
                    if !store.isUnlocked(.advancedGraphics) {
                        Spacer()
                        ProLockBadge()
                    }
                }
            } footer: {
                Text("커스텀 텍스처는 파일 › PIEMU › Core › load/textures/<TitleID> 폴더를 사용합니다.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.graphics)
        .sheet(isPresented: $showPaywall) {
            ProPaywallView(highlightedFeature: .advancedGraphics)
        }
    }
}

private struct PerformanceSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section {
                Stepper("배속 속도 \(s.fastForwardSpeed)%", value: $s.fastForwardSpeed, in: 150...1000, step: 50)
                Stepper(s.frameLimit == 0 ? "프레임 제한 없음 (무제한)" : "프레임 제한 \(s.frameLimit)%",
                        value: Binding(get: { s.frameLimit }, set: { s.frameLimit = $0; s.markCustomPresetIfNeeded() }),
                        in: 0...400, step: 25)
                Toggle("자동 CPU 클럭", isOn: Binding(get: { s.cpuClockAuto }, set: { s.cpuClockAuto = $0; s.markCustomPresetIfNeeded() }))
                Stepper(s.cpuClockAuto ? "CPU 클럭 자동 (\(s.effectiveCPUClock)%)" : "CPU 클럭 \(s.cpuClock)%",
                        value: Binding(get: { s.cpuClock }, set: { s.cpuClock = $0; s.markCustomPresetIfNeeded() }),
                        in: 5...400, step: 5)
                    .disabled(s.cpuClockAuto)
            } header: { Text("속도 및 클럭") } footer: {
                Text("자동 모드는 대부분의 게임에서 안정적인 50% 클럭으로 동작합니다. 수동으로 낮추면 빠를 수 있지만 로딩 시 멈출 수 있고, 높이면 프레임이 개선될 수 있으나 발열이 늘어날 수 있습니다.")
            }

            Section {
                Toggle("결정적 비동기 연산", isOn: $s.deterministicAsyncOps)
                Toggle("비동기 파일시스템 I/O", isOn: $s.asyncFSOps)
                Toggle("CIA 설치 시 압축 (ZCIA)", isOn: $s.compressCIAInstalls)
            } header: { Text("동기화 및 저장 공간") }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.performanceAndSaves)
    }
}

private struct DeveloperSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section {
                Picker("성능 정보", selection: Binding(get: { s.perfOverlay }, set: { s.perfOverlay = $0 })) {
                    ForEach(AppSettings.PerfOverlay.allCases) { Text($0.title).tag($0) }
                }
            } header: { Text("게임 화면 우측 상단") } footer: {
                Text("""
                FPS: 게임이 초당 그리는 프레임 수입니다. 많은 3D 게임은 원래 기기에서도 30 fps로 동작합니다.
                속도: 원래 속도 대비 실행 비율입니다. 100%가 정상 속도이며 100% 미만이면 화면과 소리가 느려집니다.
                프레임 시간: 한 프레임을 처리하는 데 걸린 시간(ms)입니다.
                """)
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.developerOptions)
    }
}

private struct AudioSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section {
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(Theme.secondaryText)
                    Slider(value: $s.volume, in: 0...1)
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(Theme.secondaryText)
                }
            } header: { Text("음량 (\(Int(s.volume * 100))%)") }

            Section {
                Picker("오디오 에뮬레이션", selection: Binding(
                    get: { s.audioEmulation },
                    set: { s.audioEmulation = $0; s.lleAudio = ($0 != 0) }
                )) {
                    Text("HLE (권장)").tag(0)
                    Text("LLE (정밀)").tag(1)
                    Text("LLE 멀티스레드").tag(2)
                }
                Toggle("오디오 스트레칭", isOn: $s.audioStretching)
                Toggle("실시간 오디오 (저지연)", isOn: $s.realtimeAudio)
                Toggle("헤드폰 연결 시뮬레이션", isOn: $s.simulateHeadphones)
            } header: { Text("오디오 처리") } footer: {
                Text("오디오 스트레칭은 프레임 드랍 시 소리 깨짐을 줄여 줍니다. LLE 오디오는 더 정확하지만 CPU 부하가 큽니다.")
            }

            Section {
                Picker("오디오 출력 엔진", selection: $s.audioOutputType) {
                    Text("자동").tag(0)
                    Text("출력 없음 (음소거)").tag(1)
                    Text("OpenAL").tag(3)
                }
                Picker("마이크 입력", selection: $s.audioInputType) {
                    Text("사용 안 함").tag(1)
                    Text("정적 노이즈 (불기 대체)").tag(2)
                    Text("실제 마이크 (OpenAL)").tag(4)
                    Text("자동").tag(0)
                }
                .onChange(of: s.audioInputType) { _ in
                    EmulatorCore.shared.updateMicPermissionStatus()
                }
            } header: { Text("입출력 장치") } footer: {
                Text("일부 게임에서 마이크 불기가 필요하면 '정적 노이즈' 또는 '실제 마이크(OpenAL)'를 선택하세요. 출력/입력 엔진 변경은 게임 재시작 후 적용됩니다.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.soundAndMicrophone)
    }
}

private struct ControlSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section("가상 컨트롤러 및 스킨") {
                Toggle("가상 버튼 항상 숨기기", isOn: $s.hideVirtualControls)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("가상 버튼 투명도")
                        Spacer()
                        Text("\(Int(s.controllerOpacity * 100))%").monospacedDigit().foregroundStyle(Theme.secondaryText)
                    }
                    Slider(value: $s.controllerOpacity, in: 0.15...1.0, step: 0.05)
                }
                Picker("햅틱 진동 강도", selection: Binding(
                    get: { s.effectiveHapticStrength },
                    set: { s.hapticStrength = $0; s.haptics = ($0 > 0) }
                )) {
                    Text("끔").tag(0)
                    Text("약함").tag(1)
                    Text("보통").tag(2)
                    Text("강함").tag(3)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("아날로그 스틱 데드존")
                        Spacer()
                        Text("\(Int(s.stickDeadzone * 100))%").monospacedDigit().foregroundStyle(Theme.secondaryText)
                    }
                    Slider(value: $s.stickDeadzone, in: 0.0...0.30, step: 0.02)
                }
            }
            Section {
                Toggle("모션 조작 (자이로스코프)", isOn: $s.motionControls)
                Toggle("컨트롤러 연결 시 가상 버튼 숨기기", isOn: $s.hideControllerWithGamepad)
            } footer: { Text("MFi, Xbox, PlayStation 등 블루투스 게임패드를 지원합니다.") }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.controlsAndControllers)
    }
}

private struct SystemSettings: View {
    @ObservedObject private var s = AppSettings.shared
    @ObservedObject private var core = EmulatorCore.shared
    @State private var username = ""
    @State private var showImporter = false
    @State private var confirmReset = false
    @State private var message: String?

    private var fixedDateBinding: Binding<Date> {
        Binding(
            get: { Date(timeIntervalSince1970: TimeInterval(max(946681277, s.initTime))) },
            set: { s.initTime = max(946681277, Int($0.timeIntervalSince1970)) }
        )
    }

    var body: some View {
        ThemedForm {
            Section {
                Toggle("확장 하드웨어 모드 (New 모델)", isOn: $s.isNew3DS)
                Picker("지역", selection: $s.region) {
                    Text("자동").tag(-1); Text("일본").tag(0); Text("북미").tag(1); Text("유럽").tag(2)
                    Text("호주").tag(3); Text("중국").tag(4); Text("한국").tag(5); Text("대만").tag(6)
                }
                Toggle("지역 제한 해제 패치", isOn: $s.applyRegionFreePatch)
                LabeledContent("본체 닉네임", value: username)
            } header: { Text("본체 설정") } footer: {
                Text("닉네임은 '설정 › 멀티플레이'의 닉네임을 따르며(최대 10자까지 표시), 매 게임 실행 전에 동기화됩니다.")
            }

            Section {
                Picker("초기 시계", selection: $s.initClock) {
                    Text("시스템 시각").tag(0)
                    Text("고정 시각").tag(1)
                }
                if s.initClock == 1 {
                    DatePicker("고정 시각", selection: fixedDateBinding, in: Date(timeIntervalSince1970: 946681277)..., displayedComponents: [.date, .hourAndMinute])
                }
                Picker("초기 CPU 틱", selection: $s.initTicksType) {
                    Text("랜덤").tag(0)
                    Text("고정").tag(1)
                }
                if s.initTicksType == 1 {
                    Stepper("고정 틱 오프셋 \(s.initTicksOverride)", value: $s.initTicksOverride, in: 0...1_000_000, step: 1000)
                }
                Stepper("시간당 걸음 수 시뮬레이션 \(s.stepsPerHour)", value: $s.stepsPerHour, in: 0...10000, step: 100)
            } header: { Text("시계 및 활동 로그") }

            Section {
                NavigationLink { KeysHelpView() } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("암호화 키")
                        Text(KeysHelp.text.short).font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(2)
                    }
                }
                Button("시스템 파일 또는 키 가져오기…") { showImporter = true }
                Toggle("가상 SD 카드 사용", isOn: $s.useVirtualSD)
                Toggle("LLE 애플릿 (시스템 파일 필요)", isOn: $s.lleApplets)
                Toggle("온라인 필수 LLE 모듈 활성화", isOn: $s.enableRequiredOnlineLLE)
                Toggle("3GX 플러그인 로더 사용", isOn: $s.pluginLoader)
                Toggle("홈브류 플러그인 허용", isOn: $s.allowPluginLoader)
            } header: { Text("시스템 파일 및 스토리지") } footer: {
                Text("자신이 보유한 기기에서 추출한 파일(aes_keys.txt, seeddb.bin, 공유 폰트 등)만 가져와 주세요. 파일은 PIEMU › Core › sysdata에 저장됩니다.")
            }

            Section {
                Button("세부 설정 기본값으로 초기화", role: .destructive) {
                    confirmReset = true
                }
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.systemFiles)
        .onAppear {
            core.syncConsoleUsername()
            if let p = az_get_console_username() { username = String(cString: p); az_free(p) }
        }
        .confirmationDialog("세부 설정을 기본값으로 되돌릴까요?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("초기화", role: .destructive) {
                s.resetAdvancedDefaults()
                core.reloadSettings()
            }
        } message: {
            Text("스킨·조작·멀티플레이 닉네임과 게임/세이브 데이터는 유지됩니다.")
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data, .text], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let dest = core.userDirectory.appendingPathComponent("sysdata", isDirectory: true)
            try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
            var copied = 0
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let target = dest.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: target)
                if (try? FileManager.default.copyItem(at: url, to: target)) != nil { copied += 1 }
            }
            message = "sysdata 폴더에 \(copied)개 파일을 가져왔습니다. 게임을 다시 실행하면 적용됩니다."
        }
        .alert("시스템 파일", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("확인", role: .cancel) {}
        } message: { Text(message ?? "") }
    }
}

private struct MultiplayerSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section {
                LabeledContent("닉네임") {
                    TextField("4–20자", text: $s.nickname).multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Toggle("LAN 자동 검색", isOn: $s.lanDiscovery)
            } footer: {
                Text("이 닉네임은 게임 내 본체 이름(앞 10자)으로도 사용됩니다. 게임 실행 중에 바꾸면 다음 게임 시작 시 반영됩니다.")
            }
            Section {
                TextField("http://lobby.example.com:5000", text: $s.lobbyURL)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                LabeledContent("토큰") {
                    TextField("토큰", text: $s.lobbyToken).multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().font(.caption.monospaced())
                }
            } header: { Text("로비 서버") } footer: {
                Text("공개 방 목록을 불러오는 데 사용되며 Server/README.md를 참고해 직접 구축할 수 있습니다. Azahar 로비 프로토콜은 http://만 지원합니다. 공개 로비는 임의의 토큰을 허용하고, 비공개 로비는 관리자가 발급한 토큰이 필요합니다.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.multiplayer)
        .onDisappear { EmulatorCore.shared.syncConsoleUsername() }
    }
}

private struct ImportSettings: View {
    @ObservedObject private var s = AppSettings.shared
    var body: some View {
        ThemedForm {
            Section {
                Toggle("CIA 설치 후 원본 파일 삭제", isOn: $s.deleteCIAAfterInstall)
            } footer: {
                Text("PIEMU 폴더에 넣은 .cia(게임 본편, 업데이트, DLC)는 자동으로 설치됩니다. 기본값은 Games › 설치된 CIA 폴더에 원본을 보관하며, 이 옵션을 켜면 설치 후 바로 삭제해 용량을 절약합니다. 암호화된 CIA는 설치할 수 없습니다.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.importAndInstall)
    }
}

private struct AboutView: View {
    @ObservedObject private var core = EmulatorCore.shared
    @State private var showOnboarding = false
    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
    var body: some View {
        ThemedForm {
            Section {
                LabeledContent("버전", value: appVersion)
                LabeledContent("에뮬레이터 코어", value: core.coreVersion)
                LabeledContent("실행 엔진", value: JITHelper.statusText)
            }
            Section {
                Button("시작 가이드 다시 보기") { showOnboarding = true }
            }
            Section {
                Link("PIEMU 소스 코드 (GPL-3.0)", destination: URL(string: "https://github.com/mindsurf0176/PIEMU")!)
                Link("개인정보 처리방침", destination: URL(string: "https://mindsurf0176.github.io/PIEMU/privacy.html")!)
                Link("지원 및 문의", destination: URL(string: "https://mindsurf0176.github.io/PIEMU/support.html")!)
                Link("Bifold 소스 코드", destination: URL(string: "https://github.com/Bifold-Emu/Bifold")!)
                Link("Azahar 프로젝트", destination: URL(string: "https://github.com/azahar-emu/azahar")!)
                NavigationLink(L10n.Settings.licenses) { LicensesView() }
            } footer: {
                Text("PIEMU는 Azahar 에뮬레이터 코어를 사용하는 Bifold 기반 파생 프로젝트이며 GNU GPL v3 이상 라이선스로 배포됩니다. 오픈소스 무료 홈브류 게임을 제외하고 PIEMU에는 상용 게임, 시스템 펌웨어 또는 암호화 키가 포함되어 있지 않습니다. 합법적으로 보유한 파일만 사용해 주세요.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.about)
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView { showOnboarding = false }
        }
    }
}

// MARK: - Open-source licenses

/// One component in App/Licenses/third_party.json (Bifold itself, Azahar and the libraries built
/// into the app). Their licenses ask for the notices to travel with the binary.
private struct LicenseEntry: Codable, Identifiable, Hashable {
    let name: String
    let license: String
    let source: String
    let file: String
    let about: String
    var id: String { name }
}

private enum LicenseCatalog {
    static var directory: URL? { Bundle.main.url(forResource: "Licenses", withExtension: nil) }

    static let all: [LicenseEntry] = {
        guard let url = directory?.appendingPathComponent("third_party.json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([LicenseEntry].self, from: data)) ?? []
    }()

    static func text(of entry: LicenseEntry) -> String {
        guard let url = directory?.appendingPathComponent("texts").appendingPathComponent(entry.file),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }
}

/// License files are hard-wrapped at ~70 columns, which wraps again (raggedly) on a phone. Joins
/// the lines of each paragraph; blank lines and list items ("*", "-", "1.", "(a)") still start a
/// new line.
private func reflowLicense(_ text: String) -> String {
    var out: [String] = []
    var current = ""
    func flush() { if !current.isEmpty { out.append(current); current = "" } }
    for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty {
            flush()
            if let last = out.last, !last.isEmpty { out.append("") }
            continue
        }
        // Underlines and separators ("=====", "/* ---") stay on their own line.
        if line.range(of: #"^[=\-_*/\s]+$"#, options: .regularExpression) != nil {
            flush(); out.append(line); continue
        }
        if line.range(of: #"^([-*•]|\(?[0-9a-zA-Z]{1,3}[.)])\s"#, options: .regularExpression) != nil { flush() }
        current = current.isEmpty ? line : current + " " + line
    }
    flush()
    return out.joined(separator: "\n")
}

private struct LicensesView: View {
    var body: some View {
        ThemedForm {
            Section {
                ForEach(LicenseCatalog.all) { e in
                    NavigationLink { LicenseDetail(entry: e) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.name).font(.body.weight(.semibold))
                            Text("\(e.license) · \(e.about)").font(.footnote).foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
            } footer: {
                Text("기본 탑재 홈브류 게임 라이선스는 설정 › 기본 탑재 홈브류 게임에서 확인할 수 있습니다.")
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(L10n.Settings.licenses)
    }
}

private struct LicenseDetail: View {
    let entry: LicenseEntry
    var body: some View {
        ThemedForm {
            Section {
                LabeledContent("라이선스", value: entry.license)
                if let url = URL(string: entry.source) { Link("소스 코드", destination: url) }
            } footer: {
                Text(entry.about)
            }
            Section("라이선스 전문") {
                Text(reflowLicense(LicenseCatalog.text(of: entry)))
                    .font(.footnote)
                    .textSelection(.enabled)
            }
        }
        .tint(Theme.accent).themedList().navigationTitle(entry.name)
    }
}

// MARK: - Keys help

/// Why Bifold ships no keys and how players can add their own: a short version and a detailed
/// one, in the player's language (Simplified/Traditional Chinese, Japanese, English).
enum KeysHelp {
    struct Content { let title, short, detailTitle: String; let details: [(String, String)]; let link: String }

    static var text: Content {
        let lang = Locale.preferredLanguages.first ?? "ko"
        if lang.hasPrefix("ko") { return ko }
        if lang.hasPrefix("zh-Hant") || lang.hasPrefix("zh-TW") || lang.hasPrefix("zh-HK") { return zhHant }
        if lang.hasPrefix("zh") { return zhHans }
        if lang.hasPrefix("ja") { return ja }
        return en
    }

    static let ko = Content(
        title: "암호화 키",
        short: "PIEMU에는 암호화 키가 내장되어 있지 않습니다. 대부분의 복호화된 게임은 키 없이 실행됩니다. 필요한 경우 보유한 기기에서 aes_keys.txt를 추출해 가져올 수 있습니다.",
        detailTitle: "자세한 안내",
        details: [
            ("필요한 경우", "키가 있는 기기(예: PC용 Azahar)와의 로컬 무선 통신, 다운로드 플레이, Mii QR 코드 및 일부 게임의 네트워크 기능에 필요합니다. 키가 없는 PIEMU 기기끼리는 키 없이도 통신할 수 있습니다."),
            ("도움이 되지 않는 경우", "암호화된 게임과 CIA 파일은 키가 있어도 지원하지 않습니다. 복호화된 파일을 사용해 주세요."),
            ("가져오기 방법", "설정 › 본체 및 시스템 파일 › 시스템 파일 또는 키 가져오기에서 aes_keys.txt를 선택하거나, 「파일」 앱이나 컴퓨터로 PIEMU › Core › sysdata에 넣은 뒤 게임을 다시 실행하세요."),
            ("내장하지 않는 이유", "PIEMU는 에뮬레이터만 제공하며, 본인이 소유한 기기의 파일만 직접 가져와 사용할 수 있습니다."),
        ],
        link: "관련 안내 (Azahar)")

    static let zhHans = Content(
        title: "密钥",
        short: "PIEMU 不内置任何密钥。大多数已解密的游戏不需要密钥。需要时，可以从你自己的设备导出 aes_keys.txt 再导入。",
        detailTitle: "详细说明",
        details: [
            ("什么时候需要", "本地无线联机时和带密钥的设备（如电脑上的 Azahar）互通以及部分游戏的网络功能。两台都没有密钥的 PIEMU 之间仍然可以联机。"),
            ("什么时候没用", "加密的游戏和 CIA 无论有没有密钥都不支持，请使用解密后的文件。"),
            ("怎么导入", "设置 › 主机与系统文件 › 导入系统文件或密钥，选择 aes_keys.txt；或者用「文件」App / 电脑把它放进 PIEMU › Core › sysdata。重新打开游戏后生效。"),
            ("为什么不内置", "PIEMU 只提供模拟器本身，仅支持使用你自己合法持有的系统文件。"),
        ],
        link: "相关说明 (Azahar)")

    static let zhHant = Content(
        title: "金鑰",
        short: "PIEMU 不內建任何金鑰。大多數已解密的遊戲不需要金鑰。需要時，可以從你自己的裝置匯出 aes_keys.txt 再匯入。",
        detailTitle: "詳細說明",
        details: [
            ("什麼時候需要", "本地無線連線時和帶金鑰的裝置（如電腦上的 Azahar）互通以及部分遊戲的網路功能。兩台都沒有金鑰的 PIEMU 之間仍然可以連線。"),
            ("什麼時候沒用", "加密的遊戲和 CIA 無論有沒有金鑰都不支援，請使用解密後的檔案。"),
            ("怎麼匯入", "設定 › 主機與系統檔案 › 匯入系統檔案或金鑰，選擇 aes_keys.txt；或者用「檔案」App／電腦把它放進 PIEMU › Core › sysdata。重新開啟遊戲後生效。"),
            ("為什麼不內建", "PIEMU 只提供模擬器本身，僅支援使用你自己合法持有的系統檔案。"),
        ],
        link: "相關說明 (Azahar)")

    static let ja = Content(
        title: "暗号鍵",
        short: "PIEMU には暗号鍵が含まれていません。復号済みのゲームのほとんどは鍵なしで動きます。必要なときは、自分の本体から aes_keys.txt を取り出して読み込めます。",
        detailTitle: "詳しい説明",
        details: [
            ("必要な場面", "鍵を持つ端末（PC 版 Azahar など）とのローカル通信や一部ゲームのネットワーク機能。鍵のない PIEMU 同士なら通信できます。"),
            ("役に立たない場面", "暗号化されたゲームと CIA は鍵があっても非対応です。復号済みのファイルを使ってください。"),
            ("読み込み方", "設定 › 本体とシステムファイル › システムファイルの読み込み で aes_keys.txt を選ぶか、「ファイル」App や PC で PIEMU › Core › sysdata に置きます。ゲームを開き直すと有効になります。"),
            ("内蔵しない理由", "PIEMU はエミュレーターのみを提供し、ご自身が所有する本体のファイルのみ利用できます。"),
        ],
        link: "関連ガイド (Azahar)")

    static let en = Content(
        title: "Keys",
        short: "PIEMU includes no encryption keys. Most decrypted games run without them. If needed, import aes_keys.txt dumped from your own console.",
        detailTitle: "Details",
        details: [
            ("When you need them", "Local wireless play with devices that have keys (such as Azahar on desktop) and certain network features. Two PIEMU devices without keys can still play together."),
            ("When they don't help", "Encrypted games and CIAs are not supported with or without keys. Use decrypted files."),
            ("How to import them", "Settings › Console and system files › Import system files or keys and pick aes_keys.txt, or copy it into PIEMU › Core › sysdata using the Files app. Reopen the game to apply."),
            ("Why they aren't built in", "PIEMU provides only the emulator software; you may only import system files from hardware you legally own."),
        ],
        link: "Documentation (Azahar)")
}

struct KeysHelpView: View {
    @State private var expanded = false
    private let t = KeysHelp.text

    var body: some View {
        List {
            Section {
                Text(t.short).font(.body).padding(.vertical, 4)
                DisclosureGroup(t.detailTitle, isExpanded: $expanded) {
                    ForEach(t.details, id: \.0) { title, body in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.subheadline.weight(.bold))
                            Text(body).font(.subheadline).foregroundStyle(Theme.secondaryText)
                        }
                        .padding(.vertical, 4)
                    }
                    Link(t.link, destination: URL(string: "https://azahar-emu.org/")!)
                        .font(.subheadline.weight(.semibold))
                }
            }
            .listRowBackground(Theme.surface)
        }
        .tint(Theme.accent).themedList().navigationTitle(t.title)
    }
}

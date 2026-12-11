import AzaharCore
import SwiftUI

/// Full-screen game view: surface, virtual controls, status bar and the pause panel.
struct EmulationScreen: View {
    let game: Game
    /// Save state to restore once the game is running (the library's "读取最新存档").
    var loadSlot: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var core = EmulatorCore.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var catalog = ManicSkinCatalog.shared
    @ObservedObject private var input = InputManager.shared
    @ObservedObject private var mp = MultiplayerManager.shared
    @ObservedObject private var performance = PerformanceManager.shared
    @ObservedObject private var store = StoreManager.shared
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var showMenu = false
    @State private var showMultiplayer = false
    @State private var showFlexSheet = false
    @State private var showSettingsSheet = false
    @State private var showCheatSheet = false
    @State private var showPerformanceSheet = false
    @State private var paywallFeature: ProFeature?
    @State private var resumeAfterSheet = false
    @State private var startedSession = false
    @State private var didLoadSlot = false
    /// Set when leaving the foreground paused a running game, so the pause panel can be shown on
    /// return — otherwise the game would just sit frozen with nothing telling the player why.
    @State private var pausedByInterruption = false
    /// Top screen as it was when the panel opened; becomes the picture of a slot saved from it.
    @State private var pausePicture: UIImage?
    @State private var preparingQuickSave = false
    @State private var skinQuickActions: Set<ManicSkinOverlayView.ActionKind> = []
    @State private var toast: String?
    private let quickSlot = 1
    /// One-time hint (per game session) when the game runs well below full speed without JIT.
    @State private var showSlowHint = false
    @State private var slowSince: Date?
    @State private var slowHintDone = false

    private var showButtons: Bool {
        !(settings.hideVirtualControls || (settings.hideControllerWithGamepad && input.hasGamepad))
    }

    private var activeSkin: ManicSkin? { catalog.skin(for: settings.skinID) }

    private var skinHasVisibleMenu: Bool {
        guard showButtons, let skin = activeSkin else { return false }
        let idiom = UIDevice.current.userInterfaceIdiom
        let bounds = UIScreen.main.bounds
        let landscape = bounds.width > bounds.height
        let edgeToEdge = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .windows.first?.safeAreaInsets.bottom ?? 0 > 0
        guard let rep = skin.representation(for: idiom, isLandscape: landscape, isEdgeToEdge: edgeToEdge) else {
            return false
        }
        return rep.items.contains {
            if case .buttons(let list) = $0.inputs {
                return list.contains { $0.lowercased() == "menu" }
            }
            return false
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            EmulatorSurface(showButtons: showButtons, onAction: handleSkinAction,
                            onQuickActionsChanged: { skinQuickActions = $0 }) {
                guard !startedSession else { return }
                startedSession = true
                core.start(game)
                #if DEBUG
                AutoTest.sessionStarted(core: core)
                #endif
            }
            .ignoresSafeArea(.container, edges: activeSkin != nil ? .all : [.bottom, .horizontal])

            statusBar

            if case .loading(let stage, let progress) = core.state {
                LoadingOverlay(stage: stage, progress: progress, game: game)
            }
            if let toast {
                Text(toast).font(.callout.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(.top, 54).transition(.opacity)
            }
            if showMenu {
                PausePanel(game: game, picture: pausePicture, actions: panelActions)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .background(Color.black)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            InputManager.shared.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            InputManager.shared.stop()
            core.stop()
        }
        .onChange(of: scenePhase) { phase in
            #if DEBUG
            if RemotePlay.enabled { RemotePlay.log("scenePhase \(phase) state=\(core.state) menu=\(showMenu)") }
            #endif
            if phase != .active {
                // iOS forbids GPU work in the background: always pause before leaving the foreground.
                if core.state == .running { pausedByInterruption = true }
                core.setPaused(true)
            } else if pausedByInterruption {
                pausedByInterruption = false
                if !showMenu { pausePicture = nil; showPanel(true) } // stays paused until "继续游戏"
            }
        }
        .onChange(of: core.state) { state in
            if case .idle = state, startedSession { dismiss() }
            // The pause panel means "paused": if something else resumed the game, close it.
            if case .running = state, showMenu { showPanel(false) }
            #if DEBUG
            // -uiDemo pause: open the pause panel once the game has run a while (UI screenshots).
            if case .running = state, !didLoadSlot, UserDefaults.standard.string(forKey: "uiDemo") == "pause" {
                didLoadSlot = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 25) { openMenu() }
            }
            #endif
            if case .running = state, let slot = loadSlot, !didLoadSlot, game.supportsSaveStates {
                didLoadSlot = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    core.loadState(slot: slot)
                    show("슬롯 \(slot) 불러옴")
                }
            }
        }
        .onReceive(core.$perf) { stats in checkSlow(stats) }
        .onReceive(core.$stateError.compactMap { $0 }) { error in
            if error.hasPrefix("version:") {
                show("다른 버전의 빠른 저장이라 불러오지 못했습니다")
            } else if error.contains("pending async") {
                show("게임이 데이터를 읽고 쓰는 중이어서 빠른 저장을 완료하지 못했습니다. 잠시 후 다시 시도하세요")
            } else {
                show("빠른 저장 작업에 실패했습니다")
            }
        }
        .onChange(of: showMenu) { shown in
            #if DEBUG
            if RemotePlay.enabled { RemotePlay.log("pause menu \(shown ? "shown" : "dismissed")") }
            #endif
        }
        .sheet(isPresented: $showFlexSheet, onDismiss: {
            core.reloadSettings()
            if resumeAfterSheet {
                resumeAfterSheet = false
                resume()
            }
        }) {
            FlexLayoutSheet()
                .presentationDetents([.medium, .large])
                .environment(\.colorScheme, .dark)
        }
        .sheet(isPresented: $showSettingsSheet, onDismiss: {
            core.reloadSettings()
            resumeAfterSheet = false
            resume()
        }) {
            NavigationStack { SettingsView(isTab: false) }
                .environment(\.colorScheme, .dark)
        }
        .sheet(isPresented: $showMultiplayer, onDismiss: { resume() }) {
            NavigationStack { MultiplayerView(inGame: game) }
                .environment(\.colorScheme, .dark)
        }
        .sheet(isPresented: $showCheatSheet, onDismiss: { resume() }) {
            CheatSheetView(titleIDString: game.titleIDString, gameTitle: game.title)
                .environment(\.colorScheme, .dark)
        }
        .sheet(isPresented: $showPerformanceSheet, onDismiss: {
            core.reloadSettings()
            resume()
        }) {
            NavigationStack {
                PerformancePresetView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("완료") { showPerformanceSheet = false }
                        }
                    }
            }
            .environment(\.colorScheme, .dark)
        }
        .sheet(item: $paywallFeature, onDismiss: { resume() }) { feature in
            ProPaywallView(highlightedFeature: feature)
                .environment(\.colorScheme, .dark)
        }
        .alert(L10n.Error.couldNotLaunch, isPresented: Binding(get: { if case .failed = core.state { return true }; return false },
                                              set: { if !$0 { dismiss() } })) {
            Button(L10n.Common.ok) { dismiss() }
        } message: {
            if case .failed(let message) = core.state { Text(message) }
        }
    }

    // MARK: Status bar

    /// Portrait: pause button on the left, readouts on the right. Landscape: the shoulder
    /// buttons sit in both top corners, so everything is grouped in the middle between them.
    private var statusBar: some View {
        HStack(spacing: 8) {
            if isLandscape { Spacer(minLength: 0) }
            if !skinHasVisibleMenu {
                pauseButton
            }
            if core.state == .running, game.supportsSaveStates {
                if !skinQuickActions.contains(.quickSave) {
                    quickAction(.quickSave, icon: "arrow.down.to.line", label: "퀵세이브", hint: "슬롯 1을 저장하거나 덮어씁니다")
                }
                if !skinQuickActions.contains(.quickLoad) {
                    quickAction(.quickLoad, icon: "arrow.up.to.line", label: "퀵로드", hint: "슬롯 1을 불러옵니다")
                }
            }
            statusPills
            if !isLandscape { Spacer() }
            perfReadout
            if isLandscape { Spacer(minLength: 0) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var isLandscape: Bool { verticalSizeClass == .compact }

    private var pauseButton: some View {
        Button {
            Haptics.tap(.light)
            openMenu()
        } label: {
            Image(systemName: "pause.fill")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
        .accessibilityLabel("일시정지")
    }

    private func quickAction(_ action: ManicSkinOverlayView.ActionKind, icon: String, label: String, hint: String) -> some View {
        Button {
            Haptics.tap(.light)
            handleSkinAction(action)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 34, height: 34)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
        .disabled(preparingQuickSave)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }

    @ViewBuilder private var statusPills: some View {
        if core.isFastForward {
            pill { Image(systemName: "forward.fill"); Text("\(settings.fastForwardSpeed)%") }
        }
        if mp.state != AZ_MP_STATE_IDLE {
            pill { Image(systemName: "person.2.wave.2.fill"); Text(mp.roomName.isEmpty ? "멀티플레이 중" : mp.roomName).lineLimit(1) }
        }
        if performance.thermalState == .serious || performance.thermalState == .critical {
            pill {
                StatusLight(color: performance.thermalState == .critical ? Theme.danger : .orange)
                Text(performance.thermalState == .critical ? "고온 보호" : "발열 주의")
            }
        }
    }

    @ViewBuilder private var perfReadout: some View {
        if core.state == .running {
            switch settings.perfOverlay {
            case .off:
                if showSlowHint {
                    pill {
                        StatusLight(color: .orange)
                        Text(slowHintText)
                    }
                    .transition(.opacity)
                }
            case .fps:
                pill { Text(String(format: "%.0f fps", core.perf.game_fps)).monospacedDigit() }
            case .detailed:
                pill {
                    StatusLight(color: Theme.led)
                    Text(String(format: "%.0f fps", core.perf.game_fps)).monospacedDigit()
                    Text(String(format: "속도 %.0f%%", core.perf.emulation_speed * 100)).monospacedDigit()
                    Text(String(format: "%.1f ms", core.perf.frametime_ms)).monospacedDigit()
                }
            }
        }
    }

    private func pill<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 5, content: content)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 9).padding(.vertical, 4.5)
            .background(Color.black.opacity(0.65), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
    }

    // MARK: Pause panel

    private func handleSkinAction(_ action: ManicSkinOverlayView.ActionKind) {
        switch action {
        case .menu:
            openMenu()
        case .flex:
            resumeAfterSheet = false
            showFlexSheet = true
        case .swapScreens:
            settings.swapScreens.toggle()
            az_swap_screens(settings.swapScreens)
        case .fastForward:
            core.isFastForward.toggle()
            show(core.isFastForward ? "배속 \(settings.fastForwardSpeed)%" : "일반 속도")
        case .quickSave:
            guard game.supportsSaveStates, core.state == .running, !preparingQuickSave else { return }
            preparingQuickSave = true
            Task {
                defer { preparingQuickSave = false }
                let pic = await PlayHistory.shared.captureLastScene(for: game)
                guard core.state == .running else { return }
                core.saveState(slot: quickSlot)
                if let pic { PlayHistory.shared.storeSlotPicture(pic, game: game, slot: quickSlot) }
                show("슬롯 \(quickSlot) 저장 요청")
            }
        case .quickLoad:
            guard game.supportsSaveStates, core.state == .running, !preparingQuickSave else { return }
            guard core.saveStates().contains(where: { $0.slot == quickSlot }) else {
                show("슬롯 \(quickSlot)에 빠른 저장이 없습니다")
                return
            }
            core.loadState(slot: quickSlot)
            show("슬롯 \(quickSlot) 불러오기 요청")
        }
    }

    private var panelActions: PausePanel.Actions {
        PausePanel.Actions(
            resume: { resume() },
            toggleFastForward: { core.isFastForward.toggle(); resume() },
            screenshot: {
                resume()
                Task {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    let url = await core.screenshot()
                    show(url != nil ? "스크린샷 저장됨: 파일 › PIEMU › Core › screenshots" : "스크린샷 저장 실패")
                }
            },
            swapScreens: {
                settings.swapScreens.toggle()
                az_swap_screens(settings.swapScreens)
                resume()
            },
            openLayout: {
                showPanel(false)
                resumeAfterSheet = true
                showFlexSheet = true
            },
            openSettings: {
                showPanel(false)
                resumeAfterSheet = true
                showSettingsSheet = true
            },
            openPerformance: {
                showPanel(false)
                resumeAfterSheet = true
                showPerformanceSheet = true
            },
            openCheats: {
                showPanel(false)
                resumeAfterSheet = true
                if store.isUnlocked(.cheats) {
                    showCheatSheet = true
                } else {
                    paywallFeature = .cheats
                }
            },
            save: { slot in
                let picture = pausePicture
                resume()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    core.saveState(slot: slot)
                    if let picture { PlayHistory.shared.storeSlotPicture(picture, game: game, slot: slot) }
                    else { try? FileManager.default.removeItem(at: PlayHistory.slotURL(game.historyKey, slot)) }
                    show("슬롯 \(slot)에 저장함")
                }
            },
            load: { slot in
                resume()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    core.loadState(slot: slot)
                    show("슬롯 \(slot) 불러옴")
                }
            },
            multiplayer: { showPanel(false); showMultiplayer = true },
            quit: { core.stop() }
        )
    }

    private func openMenu() {
        guard !showMenu else { return }
        if core.state == .running {
            // Picture first (the renderer only takes it while frames are being presented).
            Task {
                pausePicture = await PlayHistory.shared.captureLastScene(for: game)
                core.setPaused(true)
                showPanel(true)
            }
        } else {
            core.setPaused(true)
            showPanel(true)
        }
    }

    private func showPanel(_ shown: Bool) {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) { showMenu = shown }
    }

    private func resume() {
        showPanel(false)
        core.setPaused(false)
    }

    private var slowHintText: String {
        "속도가 느립니다 · 설정에서 해상도나 CPU 클럭을 조절해 보세요"
    }

    private func checkSlow(_ stats: AZPerfStats) {
        guard !slowHintDone, settings.perfOverlay == .off, !JITHelper.isEnabled else { return }
        guard core.state == .running, !core.isFastForward, stats.emulation_speed > 0, stats.emulation_speed < 0.8 else {
            slowSince = nil
            return
        }
        guard let since = slowSince else { slowSince = Date(); return }
        guard Date().timeIntervalSince(since) > 5 else { return }
        slowHintDone = true
        withAnimation { showSlowHint = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { withAnimation { showSlowHint = false } }
    }

    private func show(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { withAnimation { toast = nil } }
    }
}

/// Minimal in-game pause sheet: instant resume, 4 quick toggles, save-state strip, and compact tools.
private struct PausePanel: View {
    struct Actions {
        let resume: () -> Void
        let toggleFastForward: () -> Void
        let screenshot: () -> Void
        let swapScreens: () -> Void
        let openLayout: () -> Void
        let openSettings: () -> Void
        let openPerformance: () -> Void
        let openCheats: () -> Void
        let save: (Int) -> Void
        let load: (Int) -> Void
        let multiplayer: () -> Void
        let quit: () -> Void
    }

    let game: Game
    let picture: UIImage?
    let actions: Actions

    @ObservedObject private var core = EmulatorCore.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var mp = MultiplayerManager.shared
    @ObservedObject private var history = PlayHistory.shared
    @State private var slots: [Int: Date] = [:]
    @State private var confirmQuit = false

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack(alignment: landscape ? .center : .bottom) {
                Color.black.opacity(0.58).ignoresSafeArea()
                    .onTapGesture { actions.resume() }
                panel(landscape: landscape)
                    .frame(maxWidth: landscape ? 500 : .infinity)
                    .padding(landscape ? 16 : 0)
            }
        }
        .onAppear {
            slots = Dictionary(uniqueKeysWithValues: core.saveStates().map { ($0.slot, $0.date) })
        }
    }

    private func panel(landscape: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if !landscape {
                    Capsule().fill(.white.opacity(0.22)).frame(width: 36, height: 4)
                        .frame(maxWidth: .infinity).padding(.top, 8)
                }

                // Header
                HStack(spacing: 12) {
                    GameIcon(game: game, size: 42, radius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.title)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(String(format: "%.0f FPS · %@", core.perf.game_fps, settings.performancePreset.title))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                            .monospacedDigit()
                    }
                    Spacer()
                }

                // Resume button
                Button {
                    Haptics.tap(.medium)
                    actions.resume()
                } label: {
                    Label(L10n.Pause.resume, systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(PrimaryButtonStyle(height: 48))

                // 4 compact quick actions
                HStack(spacing: 8) {
                    quickButton(core.isFastForward ? "배속 켜짐" : "배속", icon: "forward.fill",
                                active: core.isFastForward, action: actions.toggleFastForward)
                    quickButton("화면 전환", icon: "arrow.up.arrow.down", action: actions.swapScreens)
                    quickButton("스크린샷", icon: "camera", action: actions.screenshot)
                    quickButton("레이아웃", icon: "rectangle.3.group", action: actions.openLayout)
                }

                // Save states
                if game.supportsSaveStates {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L10n.Pause.quickSave)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("탭해 불러오기 · 길게 눌러 덮어쓰기")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.5))
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                newSlotTile
                                ForEach(slots.sorted { $0.value > $1.value }, id: \.key) { slot, date in
                                    slotTile(slot, date: date)
                                }
                            }
                            .padding(.trailing, 18)
                        }
                        .padding(.trailing, -18)
                    }
                }

                // Bottom tool bar
                HStack(spacing: 8) {
                    toolButton("성능", icon: "gauge.with.dots.needle.67percent", action: actions.openPerformance)
                    if game.supportsSaveStates {
                        toolButton("치트", icon: "slider.horizontal.3", action: actions.openCheats)
                    }
                    toolButton("설정", icon: "gearshape", action: actions.openSettings)
                    toolButton("멀티", icon: "wifi", active: mp.isConnected, action: actions.multiplayer)
                    toolButton("종료", icon: "power", destructive: true) {
                        confirmQuit = true
                    }
                }
                .confirmationDialog(L10n.Pause.quitGame, isPresented: $confirmQuit, titleVisibility: .visible) {
                    Button(L10n.Pause.quit, role: .destructive, action: actions.quit)
                } message: {
                    Text(L10n.Pause.quitMessage)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, landscape ? 18 : 28)
            .padding(.top, landscape ? 16 : 2)
        }
        .frame(maxHeight: landscape ? 420 : 580)
        .background(Color(UIColor(hex: 0x111114)).opacity(0.97))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.10), lineWidth: 0.6)
        }
        .ignoresSafeArea(edges: landscape ? [] : .bottom)
    }

    private func quickButton(_ title: String, icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap(.light)
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Color(UIColor(hex: 0x09090B)) : .white.opacity(0.9))
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(active ? Color.white : .white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.95))
    }

    private func toolButton(_ title: String, icon: String, active: Bool = false,
                            destructive: Bool = false, action: @escaping () -> Void) -> some View {
        let fg: Color = destructive ? Theme.danger : (active ? .white : .white.opacity(0.84))
        let bg: Color = destructive ? Theme.danger.opacity(0.14) : (active ? .white.opacity(0.16) : .white.opacity(0.07))
        return Button {
            Haptics.tap(.light)
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                Text(title).font(.caption2.weight(.medium)).lineLimit(1)
            }
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(bg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.95))
    }

    private var newSlotTile: some View {
        let target = (1...10).first { slots[$0] == nil }
            ?? slots.min { $0.value < $1.value }?.key ?? 1
        return Button {
            Haptics.tap(.medium)
            actions.save(target)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 18, weight: .semibold))
                Text("슬롯 \(target) 저장").font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(width: 124, height: 96)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(.white.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.96))
    }

    private func slotTile(_ slot: Int, date: Date) -> some View {
        let _ = history.pictureVersion
        let pic = UIImage(contentsOfFile: PlayHistory.slotURL(game.historyKey, slot).path)
        return Button {
            Haptics.tap(.medium)
            actions.load(slot)
        } label: {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let pic {
                        Image(uiImage: pic).resizable().scaledToFill()
                    } else {
                        ZStack { Color.white.opacity(0.08); Image(systemName: "photo").foregroundStyle(.white.opacity(0.4)) }
                    }
                }
                .frame(width: 124, height: 96)
                .clipped()

                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 1) {
                    Text("슬롯 \(slot)").font(.caption.weight(.semibold)).foregroundStyle(.white).monospacedDigit()
                    Text(date.shortPlayedText).font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
                }
                .padding(8)
            }
            .frame(width: 124, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.96))
        .contextMenu {
            Button { actions.load(slot) } label: { Label("불러오기", systemImage: "arrow.counterclockwise") }
            Button { actions.save(slot) } label: { Label("여기에 저장 (덮어쓰기)", systemImage: "square.and.arrow.down") }
        }
    }
}

private struct LoadingOverlay: View {
    let stage: Int
    let progress: Double
    let game: Game

    var body: some View {
        VStack(spacing: 14) {
            GameIcon(game: game, size: 64, radius: 15)
            Text(game.title).font(.headline).foregroundStyle(.white)
            ProgressView(value: stage >= 2 ? progress : nil)
                .progressViewStyle(.linear)
                .tint(Theme.accent)
                .frame(width: 200)
            Text(stage >= 2 ? "셰이더 캐시 준비 중" : "시작하는 중")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(24)
        .background(Color(UIColor(hex: 0x16171B)).opacity(0.95), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

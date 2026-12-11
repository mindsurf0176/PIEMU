import SwiftUI

/// OLED surface with native-resolution software frames and controls kept inside safe areas.
struct HandheldEmulationScreen: View {
    let game: Game
    var loadSlot: Int?
    @StateObject private var host: HandheldSessionHost
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showMenu = false
    @State private var sharp = true
    @State private var swapped = false
    @State private var speed = 1
    @State private var screenshotURL: URL?

    init(game: Game, loadSlot: Int? = nil) {
        self.game = game; self.loadSlot = loadSlot
        _host = StateObject(wrappedValue: HandheldSessionHost(game: game))
    }
    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            Group {
                if landscape { landscapeLayout }
                else { portraitLayout }
            }
            .padding(.horizontal, landscape ? 12 : 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { host.start(loadSlot: loadSlot) }
        .onDisappear { host.stop() }
        .onChange(of: scenePhase) { phase in
            if phase != .active { host.pause(); showMenu = true }
        }
        .onChange(of: host.isPaused) { paused in
            // An audio interruption must not resume gameplay underneath an open menu.
            if !paused && showMenu { host.pause() }
        }
        .sheet(isPresented: $showMenu, onDismiss: {
            host.captureLastScene()
            if scenePhase == .active { host.resume() }
        }) { pauseSheet }
        .alert("게임 실행", isPresented: Binding(get: { host.errorMessage != nil }, set: { if !$0 { host.errorMessage = nil } })) {
            Button("확인", role: .cancel) { host.errorMessage = nil }
            Button("게임 종료", role: .destructive) { host.stop(); dismiss() }
        } message: { Text(host.errorMessage ?? "") }
    }

    private var portraitLayout: some View {
        GeometryReader { geo in
            VStack(spacing: 12) {
                screen(bottom: swapped)
                    .frame(height: game.system.isDualScreen ? min(geo.size.width * 0.75, geo.size.height * 0.4) : geo.size.height * 0.48)
                if game.system.isDualScreen {
                    HStack(alignment: .center, spacing: 16) {
                        key("L", .l, width: 48, height: 44)
                        screen(bottom: !swapped)
                        key("R", .r, width: 48, height: 44)
                    }
                    .frame(height: geo.size.height * 0.23)
                } else if game.system.hasShoulderButtons {
                    HStack { key("L", .l, width: 90, height: 44); Spacer(); key("R", .r, width: 90, height: 44) }
                }
                Spacer(minLength: 0)
                HStack {
                    HandheldDPad { keys in
                        for key in [HandheldKey.up, .down, .left, .right] { host.key(key, pressed: keys.contains(key)) }
                    }
                    Spacer(minLength: 20)
                    faceButtons
                }
                .frame(height: min(156, geo.size.height * 0.24))
                Spacer(minLength: 0)
                utilityBar
            }
        }
    }
    private var landscapeLayout: some View {
        VStack(spacing: 6) {
            if game.system.hasShoulderButtons {
                HStack { key("L", .l, width: 82, height: 44); Spacer(); key("R", .r, width: 82, height: 44) }
            }
            HStack(spacing: 12) {
                HandheldDPad { keys in
                    for key in [HandheldKey.up, .down, .left, .right] { host.key(key, pressed: keys.contains(key)) }
                }.frame(width: 128)
                if game.system.isDualScreen {
                    GeometryReader { geo in
                        HStack(spacing: 10) {
                            screen(bottom: swapped).frame(width: (geo.size.width - 10) * 0.56)
                            screen(bottom: !swapped).frame(width: (geo.size.width - 10) * 0.44)
                        }
                    }
                } else { screen(bottom: false) }
                faceButtons.frame(width: 132)
            }
            utilityBar
        }
    }

    private func screen(bottom: Bool) -> some View {
        GeometryReader { geo in
            let image = bottom ? host.bottomImage : host.topImage
            let aspect: CGFloat = game.system == .gba ? 1.5 : game.system.isDualScreen ? 4.0 / 3 : 160.0 / 144
            let width = min(geo.size.width, geo.size.height * aspect)
            let height = width / aspect
            ZStack {
                Color.black
                if let image {
                    Image(decorative: image, scale: 1).resizable().interpolation(sharp ? .none : .medium)
                } else {
                    Text(game.system.displayName).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(width: max(0, width), height: max(0, height))
            .overlay(Rectangle().strokeBorder(.white.opacity(0.15), lineWidth: 0.6))
            .overlay {
                if bottom && game.system.hasTouchScreen {
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard width > 0, height > 0 else { return }
                                host.touch(x: Int(value.location.x / width * 256), y: Int(value.location.y / height * 192))
                            }.onEnded { _ in host.releaseTouch() })
                        .accessibilityLabel("DS 터치 스크린")
                }
            }
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
    private var faceButtons: some View {
        ZStack {
            if game.system.hasXYButtons {
                key("X", .x).offset(y: -43)
                key("Y", .y).offset(x: -43)
                key("A", .a).offset(x: 43)
                key("B", .b).offset(y: 43)
            } else {
                key("B", .b, width: 58, height: 58).offset(x: -34, y: 17)
                key("A", .a, width: 58, height: 58).offset(x: 32, y: -17)
            }
        }.frame(width: 146, height: 146)
    }
    private func key(_ label: String, _ key: HandheldKey, width: CGFloat = 48, height: CGFloat = 48) -> some View {
        HandheldPressControl(label: label, width: width, height: height) { host.key(key, pressed: $0) }
    }
    private var utilityBar: some View {
        HStack(spacing: 6) {
            key("SELECT", .select, width: 76, height: 44)
            Button { host.pause(); showMenu = true } label: { utilityLabel("MENU") }
                .accessibilityLabel("일시정지 메뉴")
            Button { speed = speed == 1 ? 2 : 1; host.setFastForward(speed) } label: {
                utilityLabel(speed == 1 ? "FF" : "\(speed)×")
            }.accessibilityLabel("배속")
            key("START", .start, width: 76, height: 44)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
    private func utilityLabel(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1).foregroundStyle(.white.opacity(0.65)).frame(minWidth: 58, minHeight: 44)
            .background(Color.white.opacity(0.055), in: Capsule())
    }
    private var pauseSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(game.system.displayName).font(.caption.monospaced()).foregroundStyle(Theme.secondaryText)
                        Text(game.title).font(.title3.weight(.semibold))
                    }
                    Button("계속하기") { showMenu = false }.buttonStyle(PrimaryButtonStyle())
                    Picker("배속", selection: $speed) {
                        Text("1×").tag(1); Text("2×").tag(2); Text("3×").tag(3)
                    }.pickerStyle(.segmented).onChange(of: speed) { host.setFastForward($0) }
                    if game.system.isDualScreen {
                        Toggle("화면 전환", isOn: $swapped)
                    }
                    Toggle("픽셀 선명화", isOn: $sharp)
                    HStack {
                        Button("스크린샷") { screenshotURL = host.screenshot() }
                        Spacer()
                        if let screenshotURL { ShareLink(item: screenshotURL) { Label("공유", systemImage: "square.and.arrow.up") } }
                    }
                    Text("저장 슬롯").font(.subheadline.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(1...10, id: \.self) { slot in slotTile(slot) }
                    }
                    Button("게임 종료", role: .destructive) { host.stop(); dismiss() }
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.padding(22)
            }
            .background(Theme.background)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { showMenu = false } } }
        }
        .preferredColorScheme(.dark)
    }
    private func slotTile(_ slot: Int) -> some View {
        let exists = FileManager.default.fileExists(atPath: HandheldSessionHost.stateURL(for: game, slot: slot).path)
        let _ = PlayHistory.shared.pictureVersion
        let picture = UIImage(contentsOfFile: PlayHistory.slotURL(game.historyKey, slot).path)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Theme.raised
                if exists, let picture { Image(uiImage: picture).resizable().interpolation(.none).scaledToFit() }
                else { Image(systemName: "square.dashed").foregroundStyle(Theme.tertiaryText) }
            }.aspectRatio(1.5, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8))
            Text("슬롯 \(slot)").font(.caption.weight(.semibold)).monospacedDigit()
            HStack {
                Button("저장") { host.saveState(slot: slot) }
                Spacer()
                Button("불러오기") { host.loadState(slot: slot) }.disabled(!exists)
            }.font(.caption).buttonStyle(.borderless)
        }.padding(10).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct HandheldPressControl: View {
    let label: String
    let width: CGFloat, height: CGFloat
    let changed: (Bool) -> Void
    @GestureState private var pressed = false
    var body: some View {
        Text(label).font(.system(size: label.count > 1 ? 10 : 17, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white.opacity(pressed ? 1 : 0.7))
            .frame(width: width, height: height)
            .background(Color.white.opacity(pressed ? 0.19 : 0.07), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 0.6))
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance: 0).updating($pressed) { _, state, _ in state = true })
            .onChange(of: pressed) { changed($0) }
            .onDisappear { changed(false) }
            .accessibilityLabel(label).accessibilityAddTraits(.isButton)
            .accessibilityAction { changed(true); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { changed(false) } }
    }
}

/// A single continuous gesture gives diagonals and slides; cancellation always releases keys.
private struct HandheldDPad: View {
    let changed: (HandheldKey) -> Void
    @GestureState private var point: CGPoint?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).frame(width: 44, height: 128)
            RoundedRectangle(cornerRadius: 9).frame(width: 128, height: 44)
            Image(systemName: "plus").font(.system(size: 24, weight: .light)).foregroundStyle(.white.opacity(0.25))
        }
        .foregroundStyle(.white.opacity(point == nil ? 0.07 : 0.14))
        .frame(width: 128, height: 128).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).updating($point) { value, state, _ in state = value.location })
        .onChange(of: point) { point in
            var keys: HandheldKey = []
            if let point {
                let x = point.x - 64, y = point.y - 64
                if x < -17 { keys.insert(.left) }; if x > 17 { keys.insert(.right) }
                if y < -17 { keys.insert(.up) }; if y > 17 { keys.insert(.down) }
            }
            changed(keys)
        }
        .onDisappear { changed([]) }
        .accessibilityElement().accessibilityLabel("방향 패드")
        .accessibilityAction(named: "위") { pulse(.up) }
        .accessibilityAction(named: "아래") { pulse(.down) }
        .accessibilityAction(named: "왼쪽") { pulse(.left) }
        .accessibilityAction(named: "오른쪽") { pulse(.right) }
    }
    private func pulse(_ key: HandheldKey) { changed(key); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { changed([]) } }
}

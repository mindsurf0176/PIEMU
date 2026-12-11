import SwiftUI
import UIKit

/// OLED emulation screen for DS / GBA / GBC / GB with true UIKit multi-touch controls,
/// quick save/load, LCD grid filter, auto-resume, and automatic fullscreen on gamepad connect.
struct HandheldEmulationScreen: View {
    let game: Game
    var loadSlot: Int?
    @StateObject private var host: HandheldSessionHost
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showMenu = false
    @State private var swapped = false
    @State private var speed = 1
    @State private var screenshotURL: URL?
    @State private var toast: String?
    @State private var toastWork: DispatchWorkItem?

    init(game: Game, loadSlot: Int? = nil) {
        self.game = game; self.loadSlot = loadSlot
        _host = StateObject(wrappedValue: HandheldSessionHost(game: game))
    }

    private var showTouchControls: Bool {
        !(settings.hideVirtualControls || (settings.hideControllerWithGamepad && host.hasGamepad))
    }

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()

                displayCanvas(size: geo.size, landscape: landscape, fullScreen: !showTouchControls)

                if showTouchControls {
                    HandheldMultiTouchOverlay(
                        system: game.system,
                        isFastForward: host.isFastForward,
                        controlOpacity: CGFloat(settings.controllerOpacity),
                        hapticStrength: settings.hapticStrength,
                        onKeysChanged: { host.setVirtualKeys($0) },
                        onMenu: { openMenu() },
                        onToggleFastForward: { toggleFastForward() },
                        onQuickSave: { performQuickSave() },
                        onQuickLoad: { performQuickLoad() }
                    )
                    .ignoresSafeArea()
                } else {
                    // Minimal translucent pause button when playing fullscreen with a physical gamepad
                    HStack {
                        Button {
                            Haptics.tap(.light)
                            openMenu()
                        } label: {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 34, height: 34)
                                .background(Color.black.opacity(0.6), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                                .frame(width: 44, height: 44)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                }

                if let toast {
                    Text(toast)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(Color(UIColor(hex: 0x16161A)).opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.6))
                        .padding(.top, 12)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            host.onRequestMenu = { openMenu() }
            host.onToast = { showToast($0) }
            host.start(loadSlot: loadSlot)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            host.stop()
        }
        .onChange(of: host.isFastForward) { ff in
            if !ff && speed != 1 { speed = 1 }
            else if ff && speed == 1 { speed = 2 }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { host.pause(); showMenu = true }
        }
        .onChange(of: host.isPaused) { paused in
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

    private func openMenu() {
        host.pause()
        showMenu = true
    }

    private func toggleFastForward() {
        speed = speed == 1 ? 2 : 1
        host.setFastForward(speed)
        showToast(speed > 1 ? "배속 \(speed)×" : "일반 속도")
    }

    private func performQuickSave() {
        host.saveState(slot: 1) { ok in
            if ok { showToast("슬롯 1 빠른 저장") }
        }
    }

    private func performQuickLoad() {
        let url = HandheldSessionHost.stateURL(for: game, slot: 1)
        guard FileManager.default.fileExists(atPath: url.path) else {
            showToast("슬롯 1에 저장된 기록이 없습니다")
            return
        }
        host.loadState(slot: 1) { ok in
            if ok { showToast("슬롯 1 불러옴") }
        }
    }

    private func showToast(_ text: String) {
        toastWork?.cancel()
        withAnimation(.easeOut(duration: 0.16)) { toast = text }
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.22)) { toast = nil }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
    }

    @ViewBuilder
    private func displayCanvas(size: CGSize, landscape: Bool, fullScreen: Bool) -> some View {
        if fullScreen {
            if landscape {
                HStack(spacing: 12) {
                    if game.system.isDualScreen {
                        screen(bottom: swapped)
                        screen(bottom: !swapped)
                    } else {
                        screen(bottom: false)
                    }
                }
                .padding(14)
            } else {
                VStack(spacing: 10) {
                    if game.system.isDualScreen {
                        screen(bottom: swapped)
                        screen(bottom: !swapped)
                    } else {
                        screen(bottom: false)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 20)
            }
        } else if landscape {
            HStack(spacing: 0) {
                Spacer(minLength: 158)
                if game.system.isDualScreen {
                    HStack(spacing: 10) {
                        screen(bottom: swapped)
                        screen(bottom: !swapped)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                } else {
                    screen(bottom: false)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                }
                Spacer(minLength: 158)
            }
        } else {
            VStack(spacing: 8) {
                if game.system.isDualScreen {
                    screen(bottom: swapped)
                        .frame(maxWidth: .infinity)
                        .frame(height: min(size.width * 0.75, size.height * 0.33))
                    screen(bottom: !swapped)
                        .frame(maxWidth: max(180, size.width - 132))
                        .frame(height: min((size.width - 132) * 0.75, size.height * 0.24))
                } else {
                    screen(bottom: false)
                        .frame(maxWidth: .infinity)
                        .frame(height: min(size.width / 1.42, size.height * 0.40))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.top, 10)
        }
    }

    private func screen(bottom: Bool) -> some View {
        GeometryReader { geo in
            let image = bottom ? host.bottomImage : host.topImage
            let aspect: CGFloat = game.system == .gba ? 1.5 : game.system.isDualScreen ? 4.0 / 3 : 160.0 / 144
            let width = min(geo.size.width, geo.size.height * aspect)
            let height = width / aspect
            let filter = settings.handheldFilter
            ZStack {
                Color.black
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(filter == .smooth ? .medium : .none)
                    if filter == .lcd {
                        LCDGridOverlay(columns: game.system == .gba ? 120 : (game.system.isDualScreen ? 128 : 80),
                                       rows: game.system == .gba ? 80 : (game.system.isDualScreen ? 96 : 72))
                            .allowsHitTesting(false)
                    }
                } else {
                    Text(game.system.displayName)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(width: max(0, width), height: max(0, height))
            .overlay(Rectangle().strokeBorder(.white.opacity(0.14), lineWidth: 0.6))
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

    private var pauseSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(game.system.displayName) · \(String(format: "%.0f FPS", host.fps))")
                            .font(.caption.monospaced())
                            .foregroundStyle(Theme.secondaryText)
                        Text(game.title).font(.title3.weight(.semibold))
                    }
                    Button("계속하기") { showMenu = false }.buttonStyle(PrimaryButtonStyle())

                    VStack(alignment: .leading, spacing: 8) {
                        Text("배속").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondaryText)
                        Picker("배속", selection: $speed) {
                            Text("1×").tag(1); Text("2×").tag(2); Text("3×").tag(3)
                        }.pickerStyle(.segmented).onChange(of: speed) { host.setFastForward($0) }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("화면 필터").font(.caption.weight(.semibold)).foregroundStyle(Theme.secondaryText)
                        Picker("화면 필터", selection: Binding(get: { settings.handheldFilter }, set: { settings.handheldFilter = $0 })) {
                            ForEach(AppSettings.HandheldFilter.allCases) { f in
                                Text(f.title).tag(f)
                            }
                        }.pickerStyle(.segmented)
                    }

                    VStack(spacing: 12) {
                        if game.system.isDualScreen {
                            Toggle("상·하 화면 전환", isOn: $swapped)
                        }
                        Toggle("자동 이어하기 저장", isOn: $settings.handheldAutoResume)
                        Toggle("가상 버튼 숨기기", isOn: $settings.hideVirtualControls)
                    }

                    HStack(spacing: 12) {
                        Button("스크린샷") {
                            screenshotURL = host.screenshot()
                            if screenshotURL != nil { showToast("스크린샷 저장됨") }
                        }
                        .buttonStyle(SecondaryButtonStyle(height: 44))

                        Button("재시작") {
                            host.resetGame()
                            showMenu = false
                        }
                        .buttonStyle(SecondaryButtonStyle(height: 44))
                    }
                    if let screenshotURL {
                        ShareLink(item: screenshotURL) {
                            Label("방금 찍은 스크린샷 공유", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.medium))
                        }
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
                Button("저장") {
                    Haptics.tap(.light)
                    host.saveState(slot: slot) { ok in
                        if ok { showToast("슬롯 \(slot) 저장됨") }
                    }
                }
                Spacer()
                Button("불러오기") {
                    Haptics.tap(.medium)
                    host.loadState(slot: slot) { ok in
                        if ok {
                            showMenu = false
                            showToast("슬롯 \(slot) 불러옴")
                        }
                    }
                }.disabled(!exists)
            }.font(.caption).buttonStyle(.borderless)
        }.padding(10).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Subtle handheld LCD pixel grid overlay (zero shader/GPU overhead).
private struct LCDGridOverlay: View {
    let columns: Int
    let rows: Int

    var body: some View {
        Canvas { context, size in
            let dx = size.width / CGFloat(max(1, columns))
            let dy = size.height / CGFloat(max(1, rows))
            var path = Path()
            if dx >= 2.2 {
                var x = dx
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += dx
                }
            }
            if dy >= 2.2 {
                var y = dy
                while y < size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += dy
                }
            }
            context.stroke(path, with: .color(.black.opacity(0.24)), lineWidth: 0.65)
        }
    }
}

// MARK: - True Multi-Touch UIKit OLED Controller Overlay

private struct HandheldMultiTouchOverlay: UIViewRepresentable {
    let system: GameSystem
    let isFastForward: Bool
    let controlOpacity: CGFloat
    let hapticStrength: Int
    let onKeysChanged: (HandheldKey) -> Void
    let onMenu: () -> Void
    let onToggleFastForward: () -> Void
    let onQuickSave: () -> Void
    let onQuickLoad: () -> Void

    func makeUIView(context: Context) -> HandheldMultiTouchUIView {
        let view = HandheldMultiTouchUIView(system: system)
        view.onKeysChanged = onKeysChanged
        view.onMenu = onMenu
        view.onToggleFastForward = onToggleFastForward
        view.onQuickSave = onQuickSave
        view.onQuickLoad = onQuickLoad
        view.isFastForward = isFastForward
        view.alpha = max(0.15, min(1.0, controlOpacity))
        view.hapticStrength = hapticStrength
        return view
    }

    func updateUIView(_ uiView: HandheldMultiTouchUIView, context: Context) {
        uiView.onKeysChanged = onKeysChanged
        uiView.onMenu = onMenu
        uiView.onToggleFastForward = onToggleFastForward
        uiView.onQuickSave = onQuickSave
        uiView.onQuickLoad = onQuickLoad
        uiView.isFastForward = isFastForward
        uiView.alpha = max(0.15, min(1.0, controlOpacity))
        uiView.hapticStrength = hapticStrength
    }
}

private final class HandheldMultiTouchUIView: UIView {
    private enum ControlKind: Equatable {
        case key(HandheldKey)
        case dpad
        case menu
        case fastForward
        case quickSave
        case quickLoad
    }

    private final class Control {
        let kind: ControlKind
        var label: String
        let isRound: Bool
        var frame: CGRect = .zero
        let shape = CAShapeLayer()
        let text = CATextLayer()
        let icon = CAShapeLayer()
        let activeArms = CAShapeLayer()
        let dpadMarks = CAShapeLayer()
        var pressed = false
        var dpadKeys: HandheldKey = []

        var usesIcon: Bool {
            switch kind {
            case .quickSave, .quickLoad, .fastForward, .menu: return true
            default: return false
            }
        }

        init(kind: ControlKind, label: String, isRound: Bool = false) {
            self.kind = kind; self.label = label; self.isRound = isRound
            shape.lineWidth = 0.9
            text.alignmentMode = .center
            text.contentsScale = UIScreen.main.scale
            text.string = label
            text.font = UIFont.monospacedSystemFont(ofSize: 14, weight: .semibold)
            icon.lineWidth = 1.75
            icon.lineCap = .round
            icon.lineJoin = .round
            icon.fillColor = UIColor.clear.cgColor
            dpadMarks.strokeColor = UIColor(white: 1, alpha: 0.36).cgColor
            dpadMarks.fillColor = UIColor.clear.cgColor
            dpadMarks.lineWidth = 1.6
            dpadMarks.lineCap = .round
            dpadMarks.lineJoin = .round
        }

        func layout() {
            shape.frame = frame
            let bounds = CGRect(origin: .zero, size: frame.size)
            if kind == .dpad {
                shape.path = Self.crossPath(in: bounds)
                activeArms.frame = frame
                dpadMarks.frame = frame
                dpadMarks.path = Self.chevronsPath(in: bounds)
                text.isHidden = true
                icon.isHidden = true
            } else if usesIcon {
                let radius = min(bounds.height / 2, 13)
                shape.path = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
                text.isHidden = true
                icon.isHidden = false
                icon.frame = frame
                icon.path = Self.iconPath(for: kind, in: bounds)
            } else {
                let radius = isRound ? min(bounds.width, bounds.height) / 2 : min(bounds.height / 2, 13)
                shape.path = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
                text.isHidden = false
                icon.isHidden = true
                let fontSize: CGFloat = label.count == 1 ? 18 : (label.count <= 2 ? 11 : 9.5)
                text.fontSize = fontSize
                text.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
                text.frame = CGRect(x: frame.minX, y: frame.midY - fontSize * 0.65, width: frame.width, height: fontSize * 1.3)
            }
            refresh(activeHighlight: false)
        }

        func refresh(activeHighlight: Bool) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            text.string = label
            if kind == .dpad {
                shape.fillColor = UIColor(hex: 0x1A1A20, alpha: 0.90).cgColor
                shape.strokeColor = UIColor(white: 1, alpha: 0.18).cgColor
                activeArms.fillColor = UIColor(white: 1, alpha: 0.30).cgColor
                activeArms.path = Self.armsPath(dpadKeys, in: CGRect(origin: .zero, size: frame.size))
            } else {
                let lit = pressed || activeHighlight
                let fg = (lit ? UIColor(hex: 0x09090B) : UIColor(hex: 0xECECF0)).cgColor
                shape.fillColor = (lit ? UIColor(hex: 0xF5F5F7, alpha: 0.95) : UIColor(hex: 0x1A1A20, alpha: 0.88)).cgColor
                shape.strokeColor = UIColor(white: 1, alpha: lit ? 0.58 : 0.18).cgColor
                text.foregroundColor = fg
                if kind == .fastForward {
                    icon.fillColor = fg
                    icon.strokeColor = fg
                    icon.lineWidth = 1.1
                } else {
                    icon.fillColor = UIColor.clear.cgColor
                    icon.strokeColor = fg
                    icon.lineWidth = 1.75
                }
            }
            CATransaction.commit()
        }

        static func iconPath(for kind: ControlKind, in r: CGRect) -> CGPath {
            let cx = r.midX, cy = r.midY
            let p = CGMutablePath()
            switch kind {
            case .quickSave:
                // Down arrow into tray (Save)
                p.move(to: CGPoint(x: cx, y: cy - 6.5))
                p.addLine(to: CGPoint(x: cx, y: cy + 2.0))
                p.move(to: CGPoint(x: cx - 3.5, y: cy - 1.3))
                p.addLine(to: CGPoint(x: cx, y: cy + 2.2))
                p.addLine(to: CGPoint(x: cx + 3.5, y: cy - 1.3))
                p.move(to: CGPoint(x: cx - 6.0, y: cy + 2.8))
                p.addLine(to: CGPoint(x: cx - 6.0, y: cy + 6.3))
                p.addLine(to: CGPoint(x: cx + 6.0, y: cy + 6.3))
                p.addLine(to: CGPoint(x: cx + 6.0, y: cy + 2.8))
            case .quickLoad:
                // Up arrow out of tray (Load)
                p.move(to: CGPoint(x: cx, y: cy + 2.2))
                p.addLine(to: CGPoint(x: cx, y: cy - 6.3))
                p.move(to: CGPoint(x: cx - 3.5, y: cy - 2.8))
                p.addLine(to: CGPoint(x: cx, y: cy - 6.3))
                p.addLine(to: CGPoint(x: cx + 3.5, y: cy - 2.8))
                p.move(to: CGPoint(x: cx - 6.0, y: cy + 2.8))
                p.addLine(to: CGPoint(x: cx - 6.0, y: cy + 6.3))
                p.addLine(to: CGPoint(x: cx + 6.0, y: cy + 6.3))
                p.addLine(to: CGPoint(x: cx + 6.0, y: cy + 2.8))
            case .fastForward:
                // Double play triangles (Fast-Forward)
                p.move(to: CGPoint(x: cx - 7.5, y: cy - 4.8))
                p.addLine(to: CGPoint(x: cx - 0.5, y: cy))
                p.addLine(to: CGPoint(x: cx - 7.5, y: cy + 4.8))
                p.closeSubpath()
                p.move(to: CGPoint(x: cx + 0.5, y: cy - 4.8))
                p.addLine(to: CGPoint(x: cx + 7.5, y: cy))
                p.addLine(to: CGPoint(x: cx + 0.5, y: cy + 4.8))
                p.closeSubpath()
            case .menu:
                // Crisp 3-bar menu icon
                for dy: CGFloat in [-4.0, 0.0, 4.0] {
                    p.move(to: CGPoint(x: cx - 6.5, y: cy + dy))
                    p.addLine(to: CGPoint(x: cx + 6.5, y: cy + dy))
                }
            default:
                break
            }
            return p
        }

        static func chevronsPath(in r: CGRect) -> CGPath {
            let t = r.width / 3
            let cx = r.midX, cy = r.midY
            let s = t * 0.16, d = t * 1.12
            let p = CGMutablePath()
            // Up
            p.move(to: CGPoint(x: cx - s, y: cy - d + s))
            p.addLine(to: CGPoint(x: cx, y: cy - d))
            p.addLine(to: CGPoint(x: cx + s, y: cy - d + s))
            // Down
            p.move(to: CGPoint(x: cx - s, y: cy + d - s))
            p.addLine(to: CGPoint(x: cx, y: cy + d))
            p.addLine(to: CGPoint(x: cx + s, y: cy + d - s))
            // Left
            p.move(to: CGPoint(x: cx - d + s, y: cy - s))
            p.addLine(to: CGPoint(x: cx - d, y: cy))
            p.addLine(to: CGPoint(x: cx - d + s, y: cy + s))
            // Right
            p.move(to: CGPoint(x: cx + d - s, y: cy - s))
            p.addLine(to: CGPoint(x: cx + d, y: cy))
            p.addLine(to: CGPoint(x: cx + d - s, y: cy + s))
            // Subtle center pivot circle
            let cr = t * 0.20
            p.addEllipse(in: CGRect(x: cx - cr, y: cy - cr, width: cr * 2, height: cr * 2))
            return p
        }

        static func crossPath(in r: CGRect) -> CGPath {
            let t = r.width / 3
            let pts: [CGPoint] = [
                CGPoint(x: t, y: 0), CGPoint(x: 2 * t, y: 0), CGPoint(x: 2 * t, y: t),
                CGPoint(x: r.width, y: t), CGPoint(x: r.width, y: 2 * t), CGPoint(x: 2 * t, y: 2 * t),
                CGPoint(x: 2 * t, y: r.height), CGPoint(x: t, y: r.height), CGPoint(x: t, y: 2 * t),
                CGPoint(x: 0, y: 2 * t), CGPoint(x: 0, y: t), CGPoint(x: t, y: t),
            ]
            let p = CGMutablePath()
            p.move(to: CGPoint(x: (pts[0].x + pts[1].x) / 2, y: pts[0].y))
            for i in 1...12 {
                let corner = pts[i % 12], next = pts[(i + 1) % 12]
                p.addArc(tangent1End: corner, tangent2End: next, radius: i % 3 == 2 ? t * 0.12 : t * 0.22)
            }
            p.closeSubpath()
            return p
        }

        static func armsPath(_ keys: HandheldKey, in r: CGRect) -> CGPath {
            let t = r.width / 3
            let p = UIBezierPath()
            if keys.contains(.right) { p.append(UIBezierPath(roundedRect: CGRect(x: 2 * t, y: t, width: t, height: t).insetBy(dx: 2, dy: 2), cornerRadius: 5)) }
            if keys.contains(.up) { p.append(UIBezierPath(roundedRect: CGRect(x: t, y: 0, width: t, height: t).insetBy(dx: 2, dy: 2), cornerRadius: 5)) }
            if keys.contains(.left) { p.append(UIBezierPath(roundedRect: CGRect(x: 0, y: t, width: t, height: t).insetBy(dx: 2, dy: 2), cornerRadius: 5)) }
            if keys.contains(.down) { p.append(UIBezierPath(roundedRect: CGRect(x: t, y: 2 * t, width: t, height: t).insetBy(dx: 2, dy: 2), cornerRadius: 5)) }
            return p.cgPath
        }
    }

    let system: GameSystem
    var onKeysChanged: ((HandheldKey) -> Void)?
    var onMenu: (() -> Void)?
    var onToggleFastForward: (() -> Void)?
    var onQuickSave: (() -> Void)?
    var onQuickLoad: (() -> Void)?
    var hapticStrength: Int = 2
    var isFastForward = false {
        didSet {
            if let ff = controls.first(where: { $0.kind == .fastForward }) {
                ff.refresh(activeHighlight: isFastForward)
            }
        }
    }

    private var controls: [Control] = []
    private var activeTouches: [ObjectIdentifier: (controlIdx: Int, point: CGPoint)] = [:]
    private var lastKeys: HandheldKey = []
    private let softHaptic = UIImpactFeedbackGenerator(style: .soft)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let heavyHaptic = UIImpactFeedbackGenerator(style: .heavy)

    init(system: GameSystem) {
        self.system = system
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        buildControls()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func pulseHaptic() {
        switch hapticStrength {
        case 1: softHaptic.impactOccurred()
        case 2: mediumHaptic.impactOccurred()
        case 3: heavyHaptic.impactOccurred()
        default: break
        }
    }

    private func buildControls() {
        controls.append(Control(kind: .dpad, label: ""))
        controls.append(Control(kind: .key(.a), label: "A", isRound: true))
        controls.append(Control(kind: .key(.b), label: "B", isRound: true))
        if system.hasXYButtons {
            controls.append(Control(kind: .key(.x), label: "X", isRound: true))
            controls.append(Control(kind: .key(.y), label: "Y", isRound: true))
        }
        if system.hasShoulderButtons {
            controls.append(Control(kind: .key(.l), label: "L"))
            controls.append(Control(kind: .key(.r), label: "R"))
        }
        controls.append(Control(kind: .key(.select), label: "SELECT"))
        controls.append(Control(kind: .quickSave, label: ""))
        controls.append(Control(kind: .quickLoad, label: ""))
        controls.append(Control(kind: .fastForward, label: ""))
        controls.append(Control(kind: .menu, label: ""))
        controls.append(Control(kind: .key(.start), label: "START"))

        for c in controls {
            layer.addSublayer(c.shape)
            if c.kind == .dpad {
                layer.addSublayer(c.activeArms)
                layer.addSublayer(c.dpadMarks)
            }
            layer.addSublayer(c.text)
            if c.usesIcon {
                layer.addSublayer(c.icon)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let safe = bounds.inset(by: safeAreaInsets)
        let landscape = bounds.width > bounds.height

        func place(_ kind: ControlKind, _ rect: CGRect) {
            if let c = controls.first(where: { $0.kind == kind }) {
                c.frame = rect.integral
                c.layout()
                if c.kind == .fastForward && isFastForward {
                    c.refresh(activeHighlight: true)
                }
            }
        }

        let utilKinds: [ControlKind] = [.key(.select), .quickSave, .quickLoad, .fastForward, .menu, .key(.start)]

        if landscape {
            // Ergonomic horizontal layout: controls sit in the natural lower-half thumb arc (~62% down),
            // with generous top corner shoulder paddles.
            let leftX = safe.minX + 16
            let rightX = safe.maxX - 16
            let dpadSize: CGFloat = min(134, safe.height * 0.40)
            let thumbY = safe.maxY - max(108, dpadSize * 0.58 + 26)

            place(.dpad, CGRect(x: leftX, y: thumbY - dpadSize / 2, width: dpadSize, height: dpadSize))

            if system.hasXYButtons {
                let s: CGFloat = 46, step: CGFloat = 44
                let cx = rightX - 72
                place(.key(.x), CGRect(x: cx - s / 2, y: thumbY - step - s / 2, width: s, height: s))
                place(.key(.b), CGRect(x: cx - s / 2, y: thumbY + step - s / 2, width: s, height: s))
                place(.key(.y), CGRect(x: cx - step - s / 2, y: thumbY - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + step - s / 2, y: thumbY - s / 2, width: s, height: s))
            } else {
                let s: CGFloat = 62
                let cx = rightX - 70
                place(.key(.b), CGRect(x: cx - 35 - s / 2, y: thumbY + 15 - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + 33 - s / 2, y: thumbY - 15 - s / 2, width: s, height: s))
            }

            if system.hasShoulderButtons {
                place(.key(.l), CGRect(x: leftX, y: safe.minY + 10, width: 92, height: 40))
                place(.key(.r), CGRect(x: rightX - 92, y: safe.minY + 10, width: 92, height: 40))
            }

            let utilY = safe.maxY - 32
            let uw: CGFloat = 56, uh: CGFloat = 30, gap: CGFloat = 7
            let total = uw * CGFloat(utilKinds.count) + gap * CGFloat(utilKinds.count - 1)
            let ux = bounds.midX - total / 2
            for (idx, kind) in utilKinds.enumerated() {
                place(kind, CGRect(x: ux + CGFloat(idx) * (uw + gap), y: utilY, width: uw, height: uh))
            }
        } else {
            // Ergonomic portrait layout: comfortable mid-lower thumb zone (no bottom-edge cramping!),
            // spacious D-Pad & oversized face buttons, and well-spaced Select/Start + utility strip.
            let padW = safe.width
            let utilY = safe.maxY - 36

            if system.isDualScreen {
                let dpadSize: CGFloat = min(136, padW * 0.35)
                let screenBottom = safe.minY + 10
                    + min(safe.width * 0.75, safe.height * 0.33) + 8
                    + min((safe.width - 132) * 0.75, safe.height * 0.24)
                let thumbY = (screenBottom + (utilY - 10)) / 2

                place(.dpad, CGRect(x: safe.minX + 20, y: thumbY - dpadSize / 2, width: dpadSize, height: dpadSize))

                let s: CGFloat = 50, step: CGFloat = 47
                let cx = safe.maxX - 84
                place(.key(.x), CGRect(x: cx - s / 2, y: thumbY - step - s / 2, width: s, height: s))
                place(.key(.b), CGRect(x: cx - s / 2, y: thumbY + step - s / 2, width: s, height: s))
                place(.key(.y), CGRect(x: cx - step - s / 2, y: thumbY - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + step - s / 2, y: thumbY - s / 2, width: s, height: s))

                // Ergonomic L / R side paddles flanking the DS bottom touch screen
                let topH = min(safe.width * 0.75, safe.height * 0.33)
                let botH = min((safe.width - 132) * 0.75, safe.height * 0.24)
                let botMidY = safe.minY + 10 + topH + 8 + botH / 2
                let sw: CGFloat = 50, sh: CGFloat = 54
                place(.key(.l), CGRect(x: safe.minX + 8, y: botMidY - sh / 2, width: sw, height: sh))
                place(.key(.r), CGRect(x: safe.maxX - sw - 8, y: botMidY - sh / 2, width: sw, height: sh))

                let gap: CGFloat = 6
                let uw: CGFloat = min(56, (safe.width - 24 - gap * CGFloat(utilKinds.count - 1)) / CGFloat(utilKinds.count))
                let uh: CGFloat = 31
                let total = uw * CGFloat(utilKinds.count) + gap * CGFloat(utilKinds.count - 1)
                let ux = bounds.midX - total / 2
                for (idx, kind) in utilKinds.enumerated() {
                    place(kind, CGRect(x: ux + CGFloat(idx) * (uw + gap), y: utilY, width: uw, height: uh))
                }
            } else {
                // Single-screen handheld (GBA / GBC / GB): generous ergonomic thumb deck right in the sweet spot!
                let screenBottom = safe.minY + 10 + min(safe.width / 1.42, safe.height * 0.40)
                let deckTop = screenBottom + (system.hasShoulderButtons ? 62 : 24)
                let startSelectY = utilY - 48
                let thumbY = (deckTop + startSelectY) / 2
                let dpadSize: CGFloat = min(146, padW * 0.37)

                place(.dpad, CGRect(x: safe.minX + 24, y: thumbY - dpadSize / 2, width: dpadSize, height: dpadSize))

                let s: CGFloat = 66
                let cx = safe.maxX - 88
                place(.key(.b), CGRect(x: cx - 37 - s / 2, y: thumbY + 17 - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + 35 - s / 2, y: thumbY - 17 - s / 2, width: s, height: s))

                if system.hasShoulderButtons {
                    let sw: CGFloat = 94, sh: CGFloat = 40
                    let sy = screenBottom + 14
                    place(.key(.l), CGRect(x: safe.minX + 18, y: sy, width: sw, height: sh))
                    place(.key(.r), CGRect(x: safe.maxX - sw - 18, y: sy, width: sw, height: sh))
                }

                // Dedicated comfortable SELECT & START pills right under the thumb arc
                let ssW: CGFloat = 78, ssH: CGFloat = 32, ssGap: CGFloat = 18
                place(.key(.select), CGRect(x: bounds.midX - ssGap / 2 - ssW, y: startSelectY, width: ssW, height: ssH))
                place(.key(.start), CGRect(x: bounds.midX + ssGap / 2, y: startSelectY, width: ssW, height: ssH))

                // Clean 4-pill icon utility strip at the bottom (Save · Load · Fast-Forward · Menu)
                let singleUtils: [ControlKind] = [.quickSave, .quickLoad, .fastForward, .menu]
                let gap: CGFloat = 10
                let uw: CGFloat = 64, uh: CGFloat = 31
                let total = uw * CGFloat(singleUtils.count) + gap * CGFloat(singleUtils.count - 1)
                let ux = bounds.midX - total / 2
                for (idx, kind) in singleUtils.enumerated() {
                    place(kind, CGRect(x: ux + CGFloat(idx) * (uw + gap), y: utilY, width: uw, height: uh))
                }
            }
        }
    }

    private func hitControlIndex(at point: CGPoint, slack: CGFloat = 12) -> Int? {
        for (i, c) in controls.enumerated() where c.frame.contains(point) {
            return i
        }
        var bestIdx: Int?
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (i, c) in controls.enumerated() where c.frame.insetBy(dx: -slack, dy: -slack).contains(point) {
            let clampedX = min(max(point.x, c.frame.minX), c.frame.maxX)
            let clampedY = min(max(point.y, c.frame.minY), c.frame.maxY)
            let d = hypot(point.x - clampedX, point.y - clampedY)
            if d < bestDist {
                bestDist = d
                bestIdx = i
            }
        }
        return bestIdx
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hitControlIndex(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        var didTap = false
        for t in touches {
            let p = t.location(in: self)
            guard let idx = hitControlIndex(at: p) else { continue }
            switch controls[idx].kind {
            case .menu:
                pulseHaptic(); onMenu?()
            case .fastForward:
                pulseHaptic(); onToggleFastForward?()
            case .quickSave:
                pulseHaptic(); onQuickSave?()
            case .quickLoad:
                pulseHaptic(); onQuickLoad?()
            default:
                activeTouches[ObjectIdentifier(t)] = (idx, p)
                didTap = true
            }
        }
        if didTap { pulseHaptic() }
        recomputeKeys()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let existing = activeTouches[id] else { continue }
            let p = t.location(in: self)
            let kind = controls[existing.controlIdx].kind
            if kind == .dpad {
                activeTouches[id] = (existing.controlIdx, p)
            } else if case .key = kind {
                if let newIdx = hitControlIndex(at: p, slack: 6), case .key = controls[newIdx].kind {
                    if newIdx != existing.controlIdx { pulseHaptic() }
                    activeTouches[id] = (newIdx, p)
                } else {
                    activeTouches[id] = (existing.controlIdx, p)
                }
            }
        }
        recomputeKeys()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { activeTouches.removeValue(forKey: ObjectIdentifier(t)) }
        recomputeKeys()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    private func recomputeKeys() {
        var nextKeys: HandheldKey = []
        var dpadDirs: HandheldKey = []
        var pressedIndices = Set<Int>()

        for (_, info) in activeTouches {
            let c = controls[info.controlIdx]
            pressedIndices.insert(info.controlIdx)
            switch c.kind {
            case .key(let k):
                nextKeys.insert(k)
            case .dpad:
                let dx = info.point.x - c.frame.midX
                let dy = info.point.y - c.frame.midY
                let dead = c.frame.width * 0.13
                if dx < -dead { dpadDirs.insert(.left) }
                if dx > dead { dpadDirs.insert(.right) }
                if dy < -dead { dpadDirs.insert(.up) }
                if dy > dead { dpadDirs.insert(.down) }
                nextKeys.formUnion(dpadDirs)
            case .menu, .fastForward, .quickSave, .quickLoad:
                break
            }
        }

        for (i, c) in controls.enumerated() {
            let isPressed = pressedIndices.contains(i)
            let dpadChanged = c.kind == .dpad && c.dpadKeys != dpadDirs
            if c.pressed != isPressed || dpadChanged {
                c.pressed = isPressed
                if c.kind == .dpad { c.dpadKeys = dpadDirs }
                c.refresh(activeHighlight: c.kind == .fastForward && isFastForward)
            }
        }

        if nextKeys != lastKeys {
            lastKeys = nextKeys
            onKeysChanged?(nextKeys)
        }
    }
}

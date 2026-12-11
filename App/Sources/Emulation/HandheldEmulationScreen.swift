import SwiftUI
import UIKit

/// OLED emulation screen for DS / GBA / GBC / GB with true UIKit multi-touch controls.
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
            ZStack {
                Color.black.ignoresSafeArea()

                // Display canvas positioned above (portrait) or centered between (landscape) touch controls.
                displayCanvas(size: geo.size, landscape: landscape)

                // True multi-touch UIKit overlay (captures only control regions; DS touch passes through).
                HandheldMultiTouchOverlay(
                    system: game.system,
                    isFastForward: speed > 1,
                    onKeysChanged: { host.setVirtualKeys($0) },
                    onMenu: { host.pause(); showMenu = true },
                    onToggleFastForward: {
                        speed = speed == 1 ? 2 : 1
                        host.setFastForward(speed)
                    }
                )
                .ignoresSafeArea()
            }
        }
        .foregroundStyle(.white)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            host.start(loadSlot: loadSlot)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            host.stop()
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

    @ViewBuilder
    private func displayCanvas(size: CGSize, landscape: Bool) -> some View {
        if landscape {
            HStack(spacing: 0) {
                Spacer(minLength: 144)
                if game.system.isDualScreen {
                    HStack(spacing: 10) {
                        screen(bottom: swapped)
                        screen(bottom: !swapped)
                    }
                    .padding(.vertical, 18)
                } else {
                    screen(bottom: false)
                        .padding(.vertical, 14)
                }
                Spacer(minLength: 144)
            }
            .padding(.bottom, 34)
        } else {
            VStack(spacing: 10) {
                if game.system.isDualScreen {
                    screen(bottom: swapped)
                        .frame(maxWidth: .infinity)
                        .frame(height: min(size.width * 0.75, size.height * 0.36))
                    screen(bottom: !swapped)
                        .frame(maxWidth: max(180, size.width - 124))
                        .frame(height: min((size.width - 124) * 0.75, size.height * 0.25))
                } else {
                    screen(bottom: false)
                        .frame(maxWidth: .infinity)
                        .frame(height: min(size.width / 1.45, size.height * 0.44))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.top, 8)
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
                Button("저장") { Haptics.tap(.light); host.saveState(slot: slot) }
                Spacer()
                Button("불러오기") {
                    Haptics.tap(.medium)
                    host.loadState(slot: slot) { ok in
                        if ok { showMenu = false }
                    }
                }.disabled(!exists)
            }.font(.caption).buttonStyle(.borderless)
        }.padding(10).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - True Multi-Touch UIKit OLED Controller Overlay

private struct HandheldMultiTouchOverlay: UIViewRepresentable {
    let system: GameSystem
    let isFastForward: Bool
    let onKeysChanged: (HandheldKey) -> Void
    let onMenu: () -> Void
    let onToggleFastForward: () -> Void

    func makeUIView(context: Context) -> HandheldMultiTouchUIView {
        let view = HandheldMultiTouchUIView(system: system)
        view.onKeysChanged = onKeysChanged
        view.onMenu = onMenu
        view.onToggleFastForward = onToggleFastForward
        view.isFastForward = isFastForward
        return view
    }

    func updateUIView(_ uiView: HandheldMultiTouchUIView, context: Context) {
        uiView.onKeysChanged = onKeysChanged
        uiView.onMenu = onMenu
        uiView.onToggleFastForward = onToggleFastForward
        uiView.isFastForward = isFastForward
    }
}

private final class HandheldMultiTouchUIView: UIView {
    private enum ControlKind: Equatable {
        case key(HandheldKey)
        case dpad
        case menu
        case fastForward
    }

    private final class Control {
        let kind: ControlKind
        var label: String
        let isRound: Bool
        var frame: CGRect = .zero
        let shape = CAShapeLayer()
        let text = CATextLayer()
        let activeArms = CAShapeLayer()
        var pressed = false
        var dpadKeys: HandheldKey = []

        init(kind: ControlKind, label: String, isRound: Bool = false) {
            self.kind = kind; self.label = label; self.isRound = isRound
            shape.lineWidth = 0.9
            text.alignmentMode = .center
            text.contentsScale = UIScreen.main.scale
            text.string = label
            text.font = UIFont.monospacedSystemFont(ofSize: 14, weight: .semibold)
        }

        func layout() {
            shape.frame = frame
            let bounds = CGRect(origin: .zero, size: frame.size)
            if kind == .dpad {
                shape.path = Self.crossPath(in: bounds)
                activeArms.frame = frame
                text.isHidden = true
            } else {
                let radius = isRound ? min(bounds.width, bounds.height) / 2 : min(bounds.height / 2, 12)
                shape.path = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
                let fontSize: CGFloat = label.count == 1 ? 16 : 10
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
                shape.fillColor = UIColor(hex: 0x1A1A20, alpha: 0.88).cgColor
                shape.strokeColor = UIColor(white: 1, alpha: 0.16).cgColor
                activeArms.fillColor = UIColor(white: 1, alpha: 0.30).cgColor
                activeArms.path = Self.armsPath(dpadKeys, in: CGRect(origin: .zero, size: frame.size))
            } else {
                let lit = pressed || activeHighlight
                shape.fillColor = (lit ? UIColor(hex: 0xF5F5F7, alpha: 0.95) : UIColor(hex: 0x1A1A20, alpha: 0.86)).cgColor
                shape.strokeColor = UIColor(white: 1, alpha: lit ? 0.55 : 0.16).cgColor
                text.foregroundColor = (lit ? UIColor(hex: 0x09090B) : UIColor(hex: 0xE5E5EA)).cgColor
            }
            CATransaction.commit()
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
    var isFastForward = false {
        didSet {
            if let ff = controls.first(where: { $0.kind == .fastForward }) {
                ff.label = isFastForward ? "2×" : "FF"
                ff.refresh(activeHighlight: isFastForward)
            }
        }
    }

    private var controls: [Control] = []
    private var activeTouches: [ObjectIdentifier: (controlIdx: Int, point: CGPoint)] = [:]
    private var lastKeys: HandheldKey = []
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    init(system: GameSystem) {
        self.system = system
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        buildControls()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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
        controls.append(Control(kind: .menu, label: "MENU"))
        controls.append(Control(kind: .fastForward, label: "FF"))
        controls.append(Control(kind: .key(.start), label: "START"))

        for c in controls {
            layer.addSublayer(c.shape)
            if c.kind == .dpad { layer.addSublayer(c.activeArms) }
            layer.addSublayer(c.text)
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
            }
        }

        if landscape {
            let leftX = safe.minX + 12
            let rightX = safe.maxX - 12
            let midY = bounds.midY - 6
            let dpadSize: CGFloat = min(116, safe.height * 0.36)
            place(.dpad, CGRect(x: leftX, y: midY - dpadSize / 2, width: dpadSize, height: dpadSize))

            if system.hasXYButtons {
                let s: CGFloat = 44, step: CGFloat = 40
                let cx = rightX - 66
                place(.key(.x), CGRect(x: cx - s / 2, y: midY - step - s / 2, width: s, height: s))
                place(.key(.b), CGRect(x: cx - s / 2, y: midY + step - s / 2, width: s, height: s))
                place(.key(.y), CGRect(x: cx - step - s / 2, y: midY - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + step - s / 2, y: midY - s / 2, width: s, height: s))
            } else {
                let s: CGFloat = 54
                let cx = rightX - 64
                place(.key(.b), CGRect(x: cx - 32 - s / 2, y: midY + 14 - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + 30 - s / 2, y: midY - 14 - s / 2, width: s, height: s))
            }

            if system.hasShoulderButtons {
                place(.key(.l), CGRect(x: leftX, y: safe.minY + 8, width: 64, height: 34))
                place(.key(.r), CGRect(x: rightX - 64, y: safe.minY + 8, width: 64, height: 34))
            }

            let utilY = safe.maxY - 30
            let uw: CGFloat = 62, uh: CGFloat = 28, gap: CGFloat = 8
            let total = uw * 4 + gap * 3
            let ux = bounds.midX - total / 2
            place(.key(.select), CGRect(x: ux, y: utilY, width: uw, height: uh))
            place(.menu, CGRect(x: ux + (uw + gap), y: utilY, width: uw, height: uh))
            place(.fastForward, CGRect(x: ux + (uw + gap) * 2, y: utilY, width: uw, height: uh))
            place(.key(.start), CGRect(x: ux + (uw + gap) * 3, y: utilY, width: uw, height: uh))
        } else {
            let padW = safe.width
            let utilY = safe.maxY - 36
            let dpadSize: CGFloat = min(132, padW * 0.34)
            let thumbCenterY = utilY - 96

            place(.dpad, CGRect(x: safe.minX + 18, y: thumbCenterY - dpadSize / 2, width: dpadSize, height: dpadSize))

            if system.hasXYButtons {
                let s: CGFloat = 48, step: CGFloat = 45
                let cx = safe.maxX - 78
                place(.key(.x), CGRect(x: cx - s / 2, y: thumbCenterY - step - s / 2, width: s, height: s))
                place(.key(.b), CGRect(x: cx - s / 2, y: thumbCenterY + step - s / 2, width: s, height: s))
                place(.key(.y), CGRect(x: cx - step - s / 2, y: thumbCenterY - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + step - s / 2, y: thumbCenterY - s / 2, width: s, height: s))
            } else {
                let s: CGFloat = 58
                let cx = safe.maxX - 78
                place(.key(.b), CGRect(x: cx - 34 - s / 2, y: thumbCenterY + 16 - s / 2, width: s, height: s))
                place(.key(.a), CGRect(x: cx + 32 - s / 2, y: thumbCenterY - 16 - s / 2, width: s, height: s))
            }

            if system.hasShoulderButtons {
                let shoulderY: CGFloat = system.isDualScreen
                    ? safe.minY + min(safe.width * 0.75, safe.height * 0.36) + 52
                    : thumbCenterY - dpadSize / 2 - 58
                let sw: CGFloat = system.isDualScreen ? 48 : 76
                let sh: CGFloat = 38
                place(.key(.l), CGRect(x: safe.minX + 8, y: shoulderY, width: sw, height: sh))
                place(.key(.r), CGRect(x: safe.maxX - sw - 8, y: shoulderY, width: sw, height: sh))
            }

            let uw: CGFloat = 68, uh: CGFloat = 30, gap: CGFloat = 8
            let total = uw * 4 + gap * 3
            let ux = bounds.midX - total / 2
            place(.key(.select), CGRect(x: ux, y: utilY, width: uw, height: uh))
            place(.menu, CGRect(x: ux + (uw + gap), y: utilY, width: uw, height: uh))
            place(.fastForward, CGRect(x: ux + (uw + gap) * 2, y: utilY, width: uw, height: uh))
            place(.key(.start), CGRect(x: ux + (uw + gap) * 3, y: utilY, width: uw, height: uh))
        }
    }

    private func hitControlIndex(at point: CGPoint, slack: CGFloat = 8) -> Int? {
        for (i, c) in controls.enumerated() where c.frame.insetBy(dx: -slack, dy: -slack).contains(point) {
            return i
        }
        return nil
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hitControlIndex(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        var didTap = false
        for t in touches {
            let p = t.location(in: self)
            guard let idx = hitControlIndex(at: p) else { continue }
            let kind = controls[idx].kind
            if kind == .menu {
                haptic.impactOccurred()
                onMenu?()
                continue
            }
            if kind == .fastForward {
                haptic.impactOccurred()
                onToggleFastForward?()
                continue
            }
            activeTouches[ObjectIdentifier(t)] = (idx, p)
            didTap = true
        }
        if didTap { haptic.impactOccurred() }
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
                // Allow sliding smoothly between face buttons (e.g., B -> A).
                if let newIdx = hitControlIndex(at: p, slack: 6), case .key = controls[newIdx].kind {
                    if newIdx != existing.controlIdx { haptic.impactOccurred() }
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
            case .menu, .fastForward:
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

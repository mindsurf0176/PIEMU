import AVFoundation
import Combine
import GameController
import UIKit

/// Stereo-frame-aligned audio ring buffer with bounded ~125ms latency (prevents channel swap and drift).
private final class HandheldAudioRing {
    private let lock = NSLock()
    private var capacityFrames: Int = 6144
    private var samples = [Int16](repeating: 0, count: 6144 * 2)
    private var readFrame = 0
    private var writeFrame = 0
    private var frameCount = 0
    private var gain: Float = 1

    func configure(sampleRate: Int) {
        lock.lock(); defer { lock.unlock() }
        let target = max(2048, min(8192, sampleRate / 8))
        if target != capacityFrames {
            capacityFrames = target
            samples = [Int16](repeating: 0, count: target * 2)
        }
        readFrame = 0; writeFrame = 0; frameCount = 0
    }

    func setVolume(_ volume: Double) {
        lock.lock(); gain = Float(max(0, min(1, volume))); lock.unlock()
    }

    func clear() {
        lock.lock(); readFrame = 0; writeFrame = 0; frameCount = 0; lock.unlock()
    }

    func push(_ input: [Int16], frames: Int) {
        let validFrames = min(frames, input.count / 2)
        guard validFrames > 0 else { return }
        lock.lock(); defer { lock.unlock() }
        for f in 0..<validFrames {
            if frameCount == capacityFrames {
                readFrame = (readFrame + 1) % capacityFrames
                frameCount -= 1
            }
            let dst = writeFrame * 2
            let src = f * 2
            samples[dst] = input[src]
            samples[dst + 1] = input[src + 1]
            writeFrame = (writeFrame + 1) % capacityFrames
            frameCount += 1
        }
    }

    func render(_ frames: Int, _ buffers: UnsafeMutablePointer<AudioBufferList>) {
        guard lock.try() else {
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            for b in list.indices {
                if let data = list[b].mData { memset(data, 0, Int(list[b].mDataByteSize)) }
            }
            return
        }
        defer { lock.unlock() }
        let list = UnsafeMutableAudioBufferListPointer(buffers)
        let vol = gain
        for f in 0..<frames {
            var left: Float = 0, right: Float = 0
            if frameCount > 0 {
                let src = readFrame * 2
                left = Float(samples[src]) / 32768 * vol
                right = Float(samples[src + 1]) / 32768 * vol
                readFrame = (readFrame + 1) % capacityFrames
                frameCount -= 1
            }
            for b in list.indices {
                guard let data = list[b].mData?.assumingMemoryBound(to: Float.self) else { continue }
                let channels = Int(list[b].mNumberChannels)
                for c in 0..<channels {
                    data[f * channels + c] = (list.count == 1 ? c : b) == 0 ? left : right
                }
            }
        }
    }
}

/// Owns all mutable core state off the main actor, including backend creation and teardown.
private final class HandheldLoop {
    let system: GameSystem
    let ring: HandheldAudioRing
    private var backend: HandheldCoreBackend?
    private let condition = NSCondition()
    private var commands: [(HandheldCoreBackend) -> Void] = []
    private var stopped = false, paused = false
    private var speed = 1
    private var autoSaveURL: URL?
    private var thread: Thread?
    var onFrame: ((CGImage?, CGImage?, Double) -> Void)?

    private var frameInterval: TimeInterval {
        switch system {
        case .nds: return 1.0 / 59.8261
        case .gba, .gbc, .gb: return 1.0 / 59.7275
        case .n3ds: return 1.0 / 60.0
        }
    }

    init(system: GameSystem, ring: HandheldAudioRing) {
        self.system = system
        self.ring = ring
    }

    func enqueue(_ command: @escaping (HandheldCoreBackend) -> Void) {
        condition.lock(); commands.append(command); condition.signal(); condition.unlock()
    }

    func setPaused(_ value: Bool) {
        condition.lock(); paused = value; condition.signal(); condition.unlock()
    }

    func setSpeed(_ value: Int) {
        condition.lock(); speed = value; condition.unlock()
    }

    func stop(autoSaveURL: URL?) {
        condition.lock()
        self.autoSaveURL = autoSaveURL
        stopped = true
        condition.signal()
        condition.unlock()
    }

    func start(factory: @escaping () -> HandheldCoreBackend?,
               rom: URL,
               save: URL,
               loaded: @escaping (Bool, Int, String?) -> Void) {
        let worker = Thread { [self] in
            guard let core = factory(), core.system == system else {
                loaded(false, 0, "\(system.displayName) 코어를 사용할 수 없습니다.")
                return
            }
            self.backend = core
            guard core.loadROM(at: rom, saveURL: save) else {
                core.unload()
                self.backend = nil
                loaded(false, 0, "게임을 열지 못했습니다. ROM 파일을 확인해 주세요.")
                return
            }
            let rate = core.sampleRate
            ring.configure(sampleRate: rate)
            loaded(true, rate, nil)

            var audio = [Int16](repeating: 0, count: 8192)
            var deadline = ProcessInfo.processInfo.systemUptime
            var lastReport = deadline, lastFlush = deadline
            var frames = 0
            let step = frameInterval

            while true {
                condition.lock()
                if paused && commands.isEmpty && !stopped {
                    _ = condition.wait(until: Date(timeIntervalSinceNow: 0.1))
                }
                let quit = stopped, waiting = paused, multiplier = speed
                let finalAutoSave = autoSaveURL
                let pending = commands; commands.removeAll(keepingCapacity: true)
                condition.unlock()

                for command in pending { command(core) }
                if quit {
                    if let finalAutoSave { _ = core.saveState(to: finalAutoSave) }
                    break
                }
                if waiting { deadline = ProcessInfo.processInfo.systemUptime; continue }

                autoreleasepool {
                    for _ in 0..<multiplier {
                        core.runFrame()
                        let n = audio.withUnsafeMutableBufferPointer {
                            core.popAudioSamples(into: $0.baseAddress!, maxFrames: 4096)
                        }
                        if multiplier == 1 && n > 0 { ring.push(audio, frames: min(n, 4096)) }
                        frames += 1
                    }
                    let now = ProcessInfo.processInfo.systemUptime
                    let fps = Double(frames) / max(0.001, now - lastReport)
                    onFrame?(Self.image(core.copyTopScreenRGBA()), Self.image(core.copyBottomScreenRGBA()), fps)
                    if now - lastReport >= 1 { frames = 0; lastReport = now }
                    if now - lastFlush >= 30 { core.flushSave(); lastFlush = now }
                }
                deadline += step
                let delay = deadline - ProcessInfo.processInfo.systemUptime
                if delay > 0 { Thread.sleep(forTimeInterval: delay) }
                else if delay < -0.1 { deadline = ProcessInfo.processInfo.systemUptime }
            }
            core.setKeys(0); core.releaseTouch(); core.flushSave(); core.unload(); ring.clear()
            self.backend = nil
        }
        worker.name = "PIEMU Handheld Emulation"
        worker.qualityOfService = .userInteractive
        thread = worker
        worker.start()
    }

    static func image(_ frame: (width: Int, height: Int, data: Data)?) -> CGImage? {
        guard let frame, frame.width > 0, frame.height > 0, frame.width <= 4096, frame.height <= 4096,
              frame.data.count >= frame.width * frame.height * 4,
              let provider = CGDataProvider(data: frame.data as CFData) else { return nil }
        return CGImage(width: frame.width, height: frame.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: frame.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

@MainActor
final class HandheldSessionHost: ObservableObject {
    @Published private(set) var topImage: CGImage?
    @Published private(set) var bottomImage: CGImage?
    @Published private(set) var fps: Double = 0
    @Published private(set) var isPaused = true
    @Published private(set) var isFastForward = false
    @Published private(set) var hasGamepad = false
    @Published var errorMessage: String?

    var onRequestMenu: (() -> Void)?
    var onToast: ((String) -> Void)?

    let game: Game
    private var loop: HandheldLoop?
    private let ring = HandheldAudioRing()
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var subscriptions = Set<AnyCancellable>()
    private var virtualKeys: HandheldKey = [], controllerKeys: HandheldKey = []
    private var running = false, ready = false, resumeAfterInterruption = false
    private var initialSlot: Int?
    private var boundControllers = Set<ObjectIdentifier>()
    private var restoreControllerCallbacks: [() -> Void] = []
    private var prevL2 = false, prevR2 = false, prevHome = false

    init(game: Game) {
        self.game = game
        self.hasGamepad = GCController.controllers().contains { $0.extendedGamepad != nil }
        AppSettings.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.ring.setVolume(AppSettings.shared.volume) }
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).sink { [weak self] note in
            Task { @MainActor in self?.interrupted(note) }
        }.store(in: &subscriptions)
        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification] {
            NotificationCenter.default.publisher(for: name).sink { [weak self] _ in
                Task { @MainActor in self?.pause() }
            }.store(in: &subscriptions)
        }
        NotificationCenter.default.publisher(for: .GCControllerDidConnect).sink { [weak self] _ in
            Task { @MainActor in self?.configureControllers() }
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .GCControllerDidDisconnect).sink { [weak self] _ in
            Task { @MainActor in
                self?.controllerKeys = []
                self?.hasGamepad = GCController.controllers().contains { $0.extendedGamepad != nil }
                self?.sendKeys()
            }
        }.store(in: &subscriptions)
    }

    static func stateURL(for game: Game, slot: Int) -> URL {
        GameLibrary.documentsDirectory.appendingPathComponent("Core/states/\(game.system.rawValue)/\(game.storageHash).slot\(slot).state")
    }

    static func autoStateURL(for game: Game) -> URL {
        GameLibrary.documentsDirectory.appendingPathComponent("Core/states/\(game.system.rawValue)/\(game.storageHash).auto.state")
    }

    func start(loadSlot: Int? = nil) {
        guard !running else { return }
        let root = GameLibrary.documentsDirectory.appendingPathComponent("Core", isDirectory: true)
        let system = game.system
        let factory: () -> HandheldCoreBackend? = system == .nds
            ? { HandheldBackendRegistry.makeMelonDSBackend?(root) }
            : { HandheldBackendRegistry.makeMGBABackend?(system) }
        let save = root.appendingPathComponent("saves/\(system.rawValue)/\(game.storageHash).sav")
        do {
            for dir in [save.deletingLastPathComponent(), Self.stateURL(for: game, slot: 1).deletingLastPathComponent()] {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        } catch { errorMessage = error.localizedDescription; return }
        running = true; initialSlot = loadSlot; isPaused = false
        let loop = HandheldLoop(system: system, ring: ring)
        self.loop = loop
        loop.onFrame = { [weak self] top, bottom, fps in
            DispatchQueue.main.async {
                guard let self, self.running else { return }
                self.topImage = top; self.bottomImage = bottom; self.fps = fps
            }
        }
        loop.start(factory: factory, rom: game.url, save: save) { [weak self] success, rate, errorText in
            Task { @MainActor in
                guard let self, self.running else { return }
                guard success else {
                    self.errorMessage = errorText ?? "게임을 열지 못했습니다."
                    self.stop(); return
                }
                self.ready = true
                PlayHistory.shared.sessionStarted(self.game)
                self.configureAudio(sampleRate: rate)
                self.configureControllers()
                if let slot = self.initialSlot {
                    self.loadState(slot: slot) { ok in
                        if ok { self.onToast?("슬롯 \(slot) 불러옴") }
                    }
                } else if AppSettings.shared.handheldAutoResume {
                    let autoURL = Self.autoStateURL(for: self.game)
                    if FileManager.default.fileExists(atPath: autoURL.path) {
                        self.loadStateFile(autoURL, quiet: true) { ok in
                            if ok { self.onToast?("마지막 지점에서 이어하기") }
                        }
                    }
                }
                if self.isPaused { self.engine.pause() }
            }
        }
    }

    private func configureAudio(sampleRate: Int) {
        guard sampleRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 2) else {
            errorMessage = "코어의 오디오 형식이 올바르지 않습니다."; return
        }
        ring.setVolume(AppSettings.shared.volume)
        let ring = self.ring
        let node = AVAudioSourceNode(format: format) { _, _, count, buffers in
            ring.render(Int(count), buffers); return noErr
        }
        source = node; engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: format)
        if !isPaused { startAudio() }
    }

    private func startAudio() {
        guard source != nil else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch { errorMessage = "오디오를 시작하지 못했습니다: \(error.localizedDescription)" }
    }

    func pause() {
        guard running else { return }
        isPaused = true; loop?.setPaused(true)
        virtualKeys = []; controllerKeys = []; sendKeys(); releaseTouch()
        engine.pause(); ring.clear()
        let autoURL = AppSettings.shared.handheldAutoResume ? Self.autoStateURL(for: game) : nil
        loop?.enqueue { core in
            core.flushSave()
            if let autoURL { _ = core.saveState(to: autoURL) }
        }
        captureLastScene()
    }

    func resume() {
        guard running else { return }
        ring.clear(); isPaused = false; loop?.setPaused(false); startAudio()
    }

    func setFastForward(_ multiplier: Int) {
        let speed = min(3, max(1, multiplier)); isFastForward = speed > 1
        ring.clear(); loop?.setSpeed(speed)
    }

    func resetGame() {
        guard ready else { return }
        ring.clear()
        try? FileManager.default.removeItem(at: Self.autoStateURL(for: game))
        loop?.enqueue { $0.reset() }
        onToast?("게임 재시작")
    }

    func setVirtualKeys(_ keys: HandheldKey) {
        guard virtualKeys != keys else { return }
        virtualKeys = keys
        sendKeys()
    }

    func key(_ key: HandheldKey, pressed: Bool) {
        var next = virtualKeys
        if pressed { next.formUnion(key) } else { next.subtract(key) }
        setVirtualKeys(next)
    }

    private func sendKeys() {
        let mask = isPaused ? 0 : virtualKeys.union(controllerKeys).rawValue
        loop?.enqueue { $0.setKeys(mask) }
    }

    func touch(x: Int, y: Int) {
        guard !isPaused else { return }
        let cx = min(255, max(0, x)), cy = min(191, max(0, y))
        loop?.enqueue { $0.setTouch(x: cx, y: cy) }
    }

    func releaseTouch() {
        loop?.enqueue { $0.releaseTouch() }
    }

    func saveState(slot: Int, completion: ((Bool) -> Void)? = nil) {
        guard (1...10).contains(slot), ready else { completion?(false); return }
        let url = Self.stateURL(for: game, slot: slot), image = topImage
        loop?.enqueue { [weak self] core in
            let success = core.saveState(to: url)
            Task { @MainActor in
                guard let self else { return }
                if success, let image { PlayHistory.shared.storeSlotPicture(UIImage(cgImage: image), game: self.game, slot: slot) }
                if !success { self.errorMessage = "슬롯 \(slot)에 저장하지 못했습니다." }
                self.objectWillChange.send()
                completion?(success)
            }
        }
    }

    func loadState(slot: Int, completion: ((Bool) -> Void)? = nil) {
        guard (1...10).contains(slot), ready else { completion?(false); return }
        loadStateFile(Self.stateURL(for: game, slot: slot), quiet: false, slotLabel: slot, completion: completion)
    }

    private func loadStateFile(_ url: URL, quiet: Bool, slotLabel: Int? = nil, completion: ((Bool) -> Void)? = nil) {
        guard ready else { completion?(false); return }
        loop?.enqueue { [weak self] core in
            let success = core.loadState(from: url)
            let top = success ? HandheldLoop.image(core.copyTopScreenRGBA()) : nil
            let bottom = success ? HandheldLoop.image(core.copyBottomScreenRGBA()) : nil
            Task { @MainActor in
                guard let self else { return }
                self.ring.clear()
                if success {
                    if let top { self.topImage = top }
                    if let bottom { self.bottomImage = bottom }
                } else if !quiet {
                    let label = slotLabel.map { "슬롯 \($0)" } ?? "저장 파일"
                    self.errorMessage = "\(label)을 불러오지 못했습니다."
                }
                completion?(success)
            }
        }
    }

    func captureLastScene() {
        guard let topImage else { return }
        PlayHistory.shared.storeHandheldScene(UIImage(cgImage: topImage), game: game)
    }

    @discardableResult func screenshot() -> URL? {
        guard let topImage, let data = UIImage(cgImage: topImage).pngData() else { return nil }
        let dir = GameLibrary.documentsDirectory.appendingPathComponent("Core/screenshots", isDirectory: true)
        let url = dir.appendingPathComponent("\(game.system.rawValue)-\(UUID().uuidString).png")
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); try data.write(to: url); return url }
        catch { errorMessage = error.localizedDescription; return nil }
    }

    func stop() {
        guard running else { return }
        let autoURL = (ready && AppSettings.shared.handheldAutoResume) ? Self.autoStateURL(for: game) : nil
        captureLastScene(); running = false; isPaused = true
        loop?.stop(autoSaveURL: autoURL); loop = nil; engine.stop(); ring.clear()
        if let source { engine.detach(source); self.source = nil }
        if ready { PlayHistory.shared.sessionEnded() }; ready = false
        restoreControllerCallbacks.forEach { $0() }
        restoreControllerCallbacks.removeAll(); boundControllers.removeAll()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func interrupted(_ note: Notification) {
        let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
        if type == .began { resumeAfterInterruption = !isPaused; pause() }
        else if type == .ended {
            let flags = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            if resumeAfterInterruption && flags.contains(.shouldResume) && UIApplication.shared.applicationState == .active { resume() }
            resumeAfterInterruption = false
        }
    }

    private func configureControllers() {
        guard running, game.system != .n3ds else { return }
        hasGamepad = GCController.controllers().contains { $0.extendedGamepad != nil }
        for controller in GCController.controllers() {
            guard let pad = controller.extendedGamepad,
                  boundControllers.insert(ObjectIdentifier(controller)).inserted else { continue }
            let previous = pad.valueChangedHandler
            restoreControllerCallbacks.append { pad.valueChangedHandler = previous }
            let buttons = [pad.buttonA, pad.buttonB, pad.buttonX, pad.buttonY,
                           pad.leftShoulder, pad.rightShoulder, pad.leftTrigger, pad.rightTrigger,
                           pad.buttonMenu, pad.buttonOptions, pad.buttonHome,
                           pad.dpad.up, pad.dpad.down, pad.dpad.left, pad.dpad.right].compactMap { $0 }
            for button in buttons {
                let pressed = button.pressedChangedHandler, value = button.valueChangedHandler
                restoreControllerCallbacks.append { button.pressedChangedHandler = pressed; button.valueChangedHandler = value }
                button.pressedChangedHandler = nil; button.valueChangedHandler = nil
            }
            for stick in [pad.leftThumbstick, pad.rightThumbstick, pad.dpad] {
                let previous = stick.valueChangedHandler
                restoreControllerCallbacks.append { stick.valueChangedHandler = previous }
                stick.valueChangedHandler = nil
            }
            pad.valueChangedHandler = { [weak self] pad, _ in
                var keys: HandheldKey = []
                if pad.buttonB.isPressed { keys.insert(.a) }; if pad.buttonA.isPressed { keys.insert(.b) }
                if pad.buttonY.isPressed { keys.insert(.x) }; if pad.buttonX.isPressed { keys.insert(.y) }
                if pad.leftShoulder.isPressed { keys.insert(.l) }; if pad.rightShoulder.isPressed { keys.insert(.r) }
                if pad.buttonMenu.isPressed { keys.insert(.start) }; if pad.buttonOptions?.isPressed == true { keys.insert(.select) }
                if pad.dpad.left.isPressed || pad.leftThumbstick.xAxis.value < -0.35 { keys.insert(.left) }
                if pad.dpad.right.isPressed || pad.leftThumbstick.xAxis.value > 0.35 { keys.insert(.right) }
                if pad.dpad.up.isPressed || pad.leftThumbstick.yAxis.value > 0.35 { keys.insert(.up) }
                if pad.dpad.down.isPressed || pad.leftThumbstick.yAxis.value < -0.35 { keys.insert(.down) }
                let l2 = pad.leftTrigger.isPressed
                let r2 = pad.rightTrigger.isPressed
                let home = pad.buttonHome?.isPressed == true
                let result = keys
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.controllerKeys = result
                    self.sendKeys()
                    self.handleGamepadHotkeys(l2: l2, r2: r2, home: home)
                }
            }
        }
    }

    private func handleGamepadHotkeys(l2: Bool, r2: Bool, home: Bool) {
        defer { prevL2 = l2; prevR2 = r2; prevHome = home }
        guard !isPaused else { return }
        if (home && !prevHome) || (l2 && r2 && !(prevL2 && prevR2)) {
            onRequestMenu?()
            return
        }
        if r2 && !prevR2 && !l2 {
            let next = isFastForward ? 1 : 2
            setFastForward(next)
            onToast?(next > 1 ? "배속 \(next)×" : "일반 속도")
        } else if l2 && !prevL2 && !r2 {
            saveState(slot: 1) { [weak self] ok in
                if ok { self?.onToast?("슬롯 1 빠른 저장") }
            }
        }
    }
}

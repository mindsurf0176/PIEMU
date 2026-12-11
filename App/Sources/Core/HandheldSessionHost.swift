import AVFoundation
import Combine
import GameController
import UIKit

/// The audio callback only touches preallocated storage and never calls a core or SwiftUI.
private final class HandheldAudioRing {
    private let lock = NSLock()
    private var samples = [Int16](repeating: 0, count: 131_072)
    private var read = 0, write = 0, count = 0
    private var gain: Float = 1
    func setVolume(_ volume: Double) { lock.lock(); gain = Float(max(0, min(1, volume))); lock.unlock() }
    func clear() { lock.lock(); read = 0; write = 0; count = 0; lock.unlock() }
    func push(_ input: [Int16], frames: Int) {
        lock.lock(); defer { lock.unlock() }
        for i in 0..<min(frames * 2, input.count) {
            if count == samples.count { read = (read + 1) % samples.count; count -= 1 }
            samples[write] = input[i]; write = (write + 1) % samples.count; count += 1
        }
    }
    func render(_ frames: Int, _ buffers: UnsafeMutablePointer<AudioBufferList>) {
        lock.lock(); defer { lock.unlock() }
        let list = UnsafeMutableAudioBufferListPointer(buffers)
        for f in 0..<frames {
            var left: Float = 0, right: Float = 0
            if count >= 2 {
                left = Float(samples[read]) / 32768 * gain; read = (read + 1) % samples.count
                right = Float(samples[read]) / 32768 * gain; read = (read + 1) % samples.count; count -= 2
            }
            for b in list.indices {
                guard let data = list[b].mData?.assumingMemoryBound(to: Float.self) else { continue }
                let channels = Int(list[b].mNumberChannels)
                for c in 0..<channels { data[f * channels + c] = (list.count == 1 ? c : b) == 0 ? left : right }
            }
        }
    }
}

/// Owns all mutable core state off the main actor. Commands run even while paused.
private final class HandheldLoop {
    let backend: HandheldCoreBackend
    let ring: HandheldAudioRing
    private let condition = NSCondition()
    private var commands: [() -> Void] = []
    private var stopped = false, paused = false
    private var speed = 1
    private var thread: Thread?
    var onFrame: ((CGImage?, CGImage?, Double) -> Void)?
    init(backend: HandheldCoreBackend, ring: HandheldAudioRing) { self.backend = backend; self.ring = ring }
    func enqueue(_ command: @escaping () -> Void) {
        condition.lock(); commands.append(command); condition.signal(); condition.unlock()
    }
    func setPaused(_ value: Bool) {
        condition.lock(); paused = value; condition.signal(); condition.unlock()
    }
    func setSpeed(_ value: Int) { condition.lock(); speed = value; condition.unlock() }
    func stop() { condition.lock(); stopped = true; condition.signal(); condition.unlock() }
    func start(rom: URL, save: URL, loaded: @escaping (Bool, Int) -> Void) {
        let worker = Thread { [self] in
            guard backend.loadROM(at: rom, saveURL: save) else {
                backend.unload(); loaded(false, 0); return
            }
            loaded(true, backend.sampleRate)
            var audio = [Int16](repeating: 0, count: 8192)
            var deadline = ProcessInfo.processInfo.systemUptime
            var lastReport = deadline, lastFlush = deadline
            var frames = 0
            while true {
                condition.lock()
                if paused && commands.isEmpty && !stopped { _ = condition.wait(until: Date(timeIntervalSinceNow: 0.1)) }
                let quit = stopped, waiting = paused, multiplier = speed
                let pending = commands; commands.removeAll(keepingCapacity: true)
                condition.unlock()
                for command in pending { command() }
                if quit { break }
                if waiting { deadline = ProcessInfo.processInfo.systemUptime; continue }
                autoreleasepool {
                    for _ in 0..<multiplier {
                        backend.runFrame()
                        // Drain even at fast forward; avoid high-speed audio and unbounded core queues.
                        let n = audio.withUnsafeMutableBufferPointer { backend.popAudioSamples(into: $0.baseAddress!, maxFrames: 4096) }
                        if multiplier == 1 && n > 0 { ring.push(audio, frames: min(n, 4096)) }
                        frames += 1
                    }
                    let now = ProcessInfo.processInfo.systemUptime
                    let fps = Double(frames) / max(0.001, now - lastReport)
                    onFrame?(Self.image(backend.copyTopScreenRGBA()), Self.image(backend.copyBottomScreenRGBA()), fps)
                    if now - lastReport >= 1 { frames = 0; lastReport = now }
                    if now - lastFlush >= 15 { backend.flushSave(); lastFlush = now }
                }
                deadline += 1.0 / 60
                let delay = deadline - ProcessInfo.processInfo.systemUptime
                if delay > 0 { Thread.sleep(forTimeInterval: delay) }
                else if delay < -0.1 { deadline = ProcessInfo.processInfo.systemUptime }
            }
            backend.setKeys(0); backend.releaseTouch(); backend.flushSave(); backend.unload(); ring.clear()
        }
        worker.name = "PIEMU Handheld Emulation"; worker.qualityOfService = .userInteractive
        thread = worker; worker.start()
    }
    private static func image(_ frame: (width: Int, height: Int, data: Data)?) -> CGImage? {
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
    @Published var errorMessage: String?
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

    init(game: Game) {
        self.game = game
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
            Task { @MainActor in self?.controllerKeys = []; self?.sendKeys() }
        }.store(in: &subscriptions)
    }

    static func stateURL(for game: Game, slot: Int) -> URL {
        GameLibrary.documentsDirectory.appendingPathComponent("Core/states/\(game.system.rawValue)/\(game.storageHash).slot\(slot).state")
    }
    func start(loadSlot: Int? = nil) {
        guard !running else { return }
        let root = GameLibrary.documentsDirectory.appendingPathComponent("Core", isDirectory: true)
        let backend = game.system == .nds ? HandheldBackendRegistry.makeMelonDSBackend?(root)
            : HandheldBackendRegistry.makeMGBABackend?(game.system)
        guard let backend, backend.system == game.system else {
            errorMessage = "\(game.system.displayName) 코어를 사용할 수 없습니다."; return
        }
        let save = root.appendingPathComponent("saves/\(game.system.rawValue)/\(game.storageHash).sav")
        do {
            for dir in [save.deletingLastPathComponent(), Self.stateURL(for: game, slot: 1).deletingLastPathComponent()] {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        } catch { errorMessage = error.localizedDescription; return }
        running = true; initialSlot = loadSlot; isPaused = false
        let loop = HandheldLoop(backend: backend, ring: ring)
        self.loop = loop
        loop.onFrame = { [weak self] top, bottom, fps in
            DispatchQueue.main.async {
                guard let self, self.running else { return }
                self.topImage = top; self.bottomImage = bottom; self.fps = fps
            }
        }
        loop.start(rom: game.url, save: save) { [weak self] success, rate in
            Task { @MainActor in
                guard let self, self.running else { return }
                guard success else {
                    self.errorMessage = "게임을 열지 못했습니다. ROM 파일을 확인해 주세요."
                    self.stop(); return
                }
                self.ready = true
                PlayHistory.shared.sessionStarted(self.game)
                self.configureAudio(sampleRate: rate)
                self.configureControllers()
                if let slot = self.initialSlot { self.loadState(slot: slot) }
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
        loop?.enqueue { [weak loop] in loop?.backend.flushSave() }
        captureLastScene()
    }
    func resume() { guard running else { return }; ring.clear(); isPaused = false; loop?.setPaused(false); startAudio() }
    func setFastForward(_ multiplier: Int) {
        let speed = min(3, max(1, multiplier)); isFastForward = speed > 1
        ring.clear(); loop?.setSpeed(speed)
    }
    func key(_ key: HandheldKey, pressed: Bool) {
        if pressed { virtualKeys.formUnion(key) } else { virtualKeys.subtract(key) }; sendKeys()
    }
    private func sendKeys() {
        let mask = isPaused ? 0 : virtualKeys.union(controllerKeys).rawValue
        loop?.enqueue { [weak loop] in loop?.backend.setKeys(mask) }
    }
    func touch(x: Int, y: Int) {
        guard !isPaused else { return }
        loop?.enqueue { [weak loop] in loop?.backend.setTouch(x: min(255, max(0, x)), y: min(191, max(0, y))) }
    }
    func releaseTouch() { loop?.enqueue { [weak loop] in loop?.backend.releaseTouch() } }
    func saveState(slot: Int) {
        guard (1...10).contains(slot), ready else { return }
        let url = Self.stateURL(for: game, slot: slot), image = topImage
        loop?.enqueue { [weak self, weak loop] in
            let success = loop?.backend.saveState(to: url) == true
            Task { @MainActor in
                guard let self else { return }
                if success, let image { PlayHistory.shared.storeSlotPicture(UIImage(cgImage: image), game: self.game, slot: slot) }
                if !success { self.errorMessage = "슬롯 \(slot)에 저장하지 못했습니다." }
                self.objectWillChange.send()
            }
        }
    }
    func loadState(slot: Int) {
        guard (1...10).contains(slot), ready else { return }
        let url = Self.stateURL(for: game, slot: slot)
        loop?.enqueue { [weak self, weak loop] in
            let success = loop?.backend.loadState(from: url) == true
            Task { @MainActor in
                self?.ring.clear()
                if !success { self?.errorMessage = "슬롯 \(slot)을 불러오지 못했습니다." }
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
        captureLastScene(); running = false; isPaused = true
        loop?.stop(); loop = nil; engine.stop(); ring.clear()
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
        for controller in GCController.controllers() {
            guard let pad = controller.extendedGamepad,
                  boundControllers.insert(ObjectIdentifier(controller)).inserted else { continue }
            // InputManager's 3DS handlers survive its stop(). Temporarily detach them and
            // restore ownership on exit so handheld input never leaks into Azahar.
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
                // Nintendo positions, matching the existing 3DS controller mapping.
                if pad.buttonB.isPressed { keys.insert(.a) }; if pad.buttonA.isPressed { keys.insert(.b) }
                if pad.buttonY.isPressed { keys.insert(.x) }; if pad.buttonX.isPressed { keys.insert(.y) }
                if pad.leftShoulder.isPressed { keys.insert(.l) }; if pad.rightShoulder.isPressed { keys.insert(.r) }
                if pad.buttonMenu.isPressed { keys.insert(.start) }; if pad.buttonOptions?.isPressed == true { keys.insert(.select) }
                if pad.dpad.left.isPressed || pad.leftThumbstick.xAxis.value < -0.35 { keys.insert(.left) }
                if pad.dpad.right.isPressed || pad.leftThumbstick.xAxis.value > 0.35 { keys.insert(.right) }
                if pad.dpad.up.isPressed || pad.leftThumbstick.yAxis.value > 0.35 { keys.insert(.up) }
                if pad.dpad.down.isPressed || pad.leftThumbstick.yAxis.value < -0.35 { keys.insert(.down) }
                let result = keys
                Task { @MainActor in self?.controllerKeys = result; self?.sendKeys() }
            }
        }
    }
}

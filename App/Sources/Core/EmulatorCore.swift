import AVFoundation
import AzaharCore
import Foundation
import QuartzCore
import UIKit

/// Swift façade over the AzaharCore C API. One instance for the whole app.
@MainActor
final class EmulatorCore: ObservableObject {
    static let shared = EmulatorCore()

    enum RunState: Equatable {
        case idle
        case loading(stage: Int, progress: Double)
        case running
        case paused
        case failed(String)
    }

    @Published private(set) var state: RunState = .idle
    @Published private(set) var perf = AZPerfStats()
    /// A save/load state request that failed while the game kept running (raw core message).
    @Published private(set) var stateError: String?
    @Published private(set) var currentGame: Game?
    @Published var isFastForward = false {
        didSet { az_set_speed_override(isFastForward ? Double(AppSettings.shared.fastForwardSpeed) : 0) }
    }

    let userDirectory: URL
    private var emuThread: Thread?
    private var perfTimer: Timer?
    private(set) var isInitialized = false

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        // Visible in the Files app (UIFileSharingEnabled) so users can drop in sysdata / saves.
        userDirectory = docs.appendingPathComponent("Core", isDirectory: true)
    }

    // MARK: - Lifetime

    func initialize() {
        guard !isInitialized else { return }
        try? FileManager.default.createDirectory(at: userDirectory, withIntermediateDirectories: true)

        AppSettings.shared.writeCoreConfig(to: userDirectory)

        let moltenVK = Bundle.main.privateFrameworksPath.map { "\($0)/MoltenVK.framework/MoltenVK" }
        isInitialized = az_init(userDirectory.path, moltenVK)

        MultiplayerManager.shared.ensureInit()
        az_set_keyboard_callback(coreKeyboardCallback, nil)
        az_set_loading_callback(coreLoadingCallback, nil)
    }

    fileprivate func loadingProgress(stage: Int, progress: Double, uptime: TimeInterval) {
        if stage == 0 {
            PerformanceManager.shared.hitchClockDidStart(at: uptime)
        }
        if stage >= 4 {
            if case .loading = state { state = .running }
        } else {
            state = .loading(stage: stage, progress: progress)
        }
    }

    var coreVersion: String {
        guard let p = az_core_version() else { return "?" }
        defer { az_free(p) }
        return String(cString: p)
    }

    var jitStatus: AZJitStatus { az_jit_status() }

    func reloadSettings() {
        updateMicPermissionStatus()
        AppSettings.shared.writeCoreConfig(to: userDirectory)
        az_reload_settings()
    }

    func updateMicPermissionStatus() {
        let perm = AVAudioSession.sharedInstance().recordPermission
        az_set_mic_permission_granted(perm == .granted)
        let input = AppSettings.shared.audioInputType
        if (input == 0 || input == 4) && perm == .undetermined {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                az_set_mic_permission_granted(granted)
            }
        }
    }

    // MARK: - Session

    /// The console username games show (Yahtzee's player list, friend data…) follows the multiplayer
    /// nickname, so players see the same name in Bifold's room and in the game. The 3DS keeps at
    /// most 10 UTF-16 units.
    nonisolated static func consoleName(for nickname: String) -> String {
        var name = ""
        for ch in nickname.trimmingCharacters(in: .whitespacesAndNewlines) {
            guard name.utf16.count + String(ch).utf16.count <= 10 else { break }
            name.append(ch)
        }
        return name
    }

    /// Writes the nickname into the emulated console's config savegame. Only while no game runs
    /// (the core refuses otherwise); called before every boot and when the nickname changes.
    func syncConsoleUsername() {
        let name = Self.consoleName(for: AppSettings.shared.nickname)
        guard !name.isEmpty, !az_is_running() else { return }
        var current = ""
        if let p = az_get_console_username() { current = String(cString: p); az_free(p) }
        if current != name { az_set_console_username(name) }
    }

    func start(_ game: Game) {
        guard emuThread == nil else { return }
        syncConsoleUsername()
        reloadSettings()
        currentGame = game
        state = .loading(stage: 0, progress: 0)
        PlayHistory.shared.sessionStarted(game)
        let session = PerformanceManager.shared.sessionDidStart()

        let path = game.url.path
        let thread = Thread { [weak self] in
            let cursor = PerformanceManager.readHitches(after: 0).cursor
            Task { @MainActor in PerformanceManager.shared.setHitchCursor(cursor, for: session) }
            let result = az_run_game(path)
            let details: String = {
                guard let p = az_last_error_details() else { return "" }
                defer { az_free(p) }
                return String(cString: p)
            }()
            Task { @MainActor in self?.sessionEnded(result: result, details: details) }
        }
        thread.name = "Azahar.Emu"
        thread.qualityOfService = .userInteractive
        thread.stackSize = 16 << 20 // HLE services recurse deeply
        emuThread = thread
        thread.start()

        perfTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in
                let core = EmulatorCore.shared
                var stats = AZPerfStats()
                if let c = az_take_state_error() {
                    core.stateError = String(cString: c)
                    az_free(c)
                }
                if az_get_perf_stats(&stats) {
                    core.perf = stats
                    if case .loading = core.state, stats.system_fps > 0 { core.state = .running }
                }
                PerformanceManager.shared.pollHitches()
            }
        }
    }

    private func sessionEnded(result: AZResult, details: String) {
        emuThread = nil
        PlayHistory.shared.sessionEnded()
        perfTimer?.invalidate()
        perfTimer = nil
        PerformanceManager.shared.sessionDidEnd()
        isFastForward = false
        switch result {
        case AZ_RESULT_SUCCESS, AZ_RESULT_SHUTDOWN_REQUESTED:
            state = .idle
        default:
            state = .failed(Self.describe(result, details: details))
        }
        currentGame = nil
    }

    func setPaused(_ paused: Bool, file: String = #fileID, line: Int = #line) {
        #if DEBUG
        if RemotePlay.enabled { RemotePlay.log("setPaused(\(paused)) from \(file):\(line) state=\(state)") }
        #endif
        guard emuThread != nil else { return }
        az_pause(paused)
        state = paused ? .paused : .running
    }

    func stop() {
        // A keyboard applet may be blocking the emulation thread; release it first.
        KeyboardBridge.cancel()
        az_stop()
    }

    func saveState(slot: Int) { az_save_state(Int32(slot)) }
    func loadState(slot: Int) { az_load_state(Int32(slot)) }

    func saveStates() -> [SaveStateInfo] {
        guard let p = az_list_save_states() else { return [] }
        defer { az_free(p) }
        let data = Data(String(cString: p).utf8)
        return (try? JSONDecoder().decode([SaveStateInfo].self, from: data)) ?? []
    }

    /// Screenshot of both screens to `url` (needs the game running: the renderer takes it on its
    /// next presented frame). Waits off the main thread, up to ~2 s.
    func capture(to url: URL) async -> Bool {
        let path = url.path
        return await Task.detached { az_screenshot(path) }.value
    }

    /// Waits for the renderer off the main thread (up to ~2 s).
    func screenshot() async -> URL? {
        let dir = userDirectory.appendingPathComponent("screenshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("shot-\(Int(Date().timeIntervalSince1970)).png")
        let path = url.path
        let ok = await Task.detached { az_screenshot(path) }.value
        return ok ? url : nil
    }

    static func describe(_ result: AZResult, details: String) -> String {
        let base: String
        switch result {
        case AZ_RESULT_ERROR_GET_LOADER: base = "인식할 수 없는 게임 파일 형식입니다."
        case AZ_RESULT_ERROR_ENCRYPTED: base = "암호화된 파일입니다. PIEMU는 복호화된 게임 파일(.cci/.3ds 복호화 버전 또는 설치된 CIA)만 지원합니다."
        case AZ_RESULT_ERROR_INVALID_FORMAT: base = "게임 파일이 손상되었거나 형식이 올바르지 않습니다."
        case AZ_RESULT_ERROR_SYSTEM_FILES: base = "필요한 시스템 파일이 없습니다. 설정 → 본체 및 시스템 파일에서 보유한 기기의 시스템 파일을 가져와 주세요."
        case AZ_RESULT_ERROR_VIDEO_CORE: base = "그래픽 초기화에 실패했습니다 (Vulkan/MoltenVK)."
        case AZ_RESULT_ERROR_NO_SURFACE: base = "렌더링 화면이 아직 준비되지 않았습니다. 다시 시도해 주세요."
        case AZ_RESULT_ERROR_GBA_TITLE: base = "GBA 버추얼 콘솔 게임은 지원하지 않습니다."
        case AZ_RESULT_ERROR_SYSTEM_MODE: base = "게임에 필요한 시스템 모드를 확인할 수 없습니다."
        default: base = "에뮬레이터 오류가 발생했습니다."
        }
        return details.isEmpty ? base : "\(base)\n\(details)"
    }
}

struct SaveStateInfo: Decodable, Identifiable {
    let slot: Int
    let time: TimeInterval
    var id: Int { slot }
    var date: Date { Date(timeIntervalSince1970: time) }
}

// MARK: - C callbacks (file scope so they are not actor-isolated)

private let coreKeyboardCallback: AZKeyboardCallback = { hint, maxLength, multiline, buttons, outButton, _ in
    KeyboardBridge.present(hint: hint.map { String(cString: $0) } ?? "",
                           maxLength: Int(maxLength), multiline: multiline,
                           buttonCount: Int(buttons), outButton: outButton)
}

private let coreLoadingCallback: AZLoadingCallback = { stage, value, total, _ in
    let progress = total > 0 ? Double(value) / Double(total) : 0
    let uptime = ProcessInfo.processInfo.systemUptime
    Task { @MainActor in
        EmulatorCore.shared.loadingProgress(stage: Int(stage), progress: progress, uptime: uptime)
    }
}

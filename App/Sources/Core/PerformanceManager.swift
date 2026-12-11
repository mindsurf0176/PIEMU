import AzaharCore
import OSLog
import SwiftUI
import UIKit

enum PerformancePreset: String, CaseIterable, Identifiable {
    case balanced, performance, quality, batterySaver, custom

    static let isMemoryConstrained = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced: return "균형 · 권장"
        case .performance: return "속도 우선"
        case .quality: return "화질 우선"
        case .batterySaver: return "저발열 · 절전"
        case .custom: return "사용자 지정"
        }
    }

    var resolutionFactor: Int? {
        switch self {
        case .balanced: return Self.isMemoryConstrained ? 1 : 2
        case .performance, .batterySaver: return 1
        case .quality: return Self.isMemoryConstrained ? 2 : 3
        case .custom: return nil
        }
    }

    var cpuClock: Int? {
        switch self {
        case .balanced, .performance: return 50
        case .quality: return 65
        case .batterySaver: return 40
        case .custom: return nil
        }
    }
}

@MainActor
final class PerformanceManager: ObservableObject {
    static let shared = PerformanceManager()

    @Published private(set) var thermalState = ProcessInfo.processInfo.thermalState
    @Published private(set) var isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published private(set) var thermalRecommendation: String?
    @Published private(set) var recentHitchCount = 0
    /// Longest recorded stall in the last 30 seconds.
    @Published private(set) var lastHitchMs: Double = 0
    @Published private(set) var memoryWarningCount = 0
    @Published private(set) var recommendedPresetForDevice: PerformancePreset =
        PerformancePreset.isMemoryConstrained ? .performance : .balanced
    @Published private(set) var statusMessage: String?

    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.minseo.piemu",
                             category: "Performance")
    private var sessionID: UUID?
    private var hitchCursor: UInt64?
    private var hitchClockStart: TimeInterval?
    private var recentHitches: [AZHitch] = []
    private var hitchPoll: Task<Void, Never>?
    private var protectedThermalState: ProcessInfo.ThermalState?

    private init() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(powerOrThermalStateChanged),
                           name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(powerOrThermalStateChanged),
                           name: .NSProcessInfoPowerStateDidChange, object: nil)
        center.addObserver(self, selector: #selector(memoryWarningReceived),
                           name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        updateRecommendation()
    }

    func apply(preset: PerformancePreset) {
        let settings = AppSettings.shared
        settings.performancePreset = preset
        settings.sessionResolutionOverride = nil
        guard let resolution = preset.resolutionFactor, let clock = preset.cpuClock else { return }

        settings.resolutionFactor = resolution
        settings.cpuClockAuto = preset == .balanced
        settings.cpuClock = clock
        settings.audioStretching = true
        settings.skipDuplicateFrames = preset == .performance || preset == .batterySaver
        settings.disableRightEyeRender = settings.skipDuplicateFrames
        if preset == .batterySaver {
            settings.frameLimit = 100
        } else {
            settings.asyncShaders = true
            settings.asyncPresentation = true
        }
        statusMessage = nil

        let core = EmulatorCore.shared
        if case .loading = core.state { return }
        if core.isInitialized { core.reloadSettings() }
    }

    func sessionDidStart() -> UUID {
        let id = UUID()
        sessionID = id
        AppSettings.shared.sessionResolutionOverride = nil
        return id
    }

    func sessionDidEnd() {
        sessionID = nil
        hitchCursor = nil
        hitchClockStart = nil
        hitchPoll?.cancel()
        hitchPoll = nil
        recentHitches.removeAll()
        recentHitchCount = 0
        lastHitchMs = 0
        protectedThermalState = nil
        statusMessage = nil
        AppSettings.shared.sessionResolutionOverride = nil
    }

    func setHitchCursor(_ cursor: UInt64, for session: UUID) {
        guard sessionID == session else { return }
        hitchCursor = cursor
    }

    func hitchClockDidStart(at uptime: TimeInterval) {
        guard sessionID != nil, hitchClockStart == nil else { return }
        hitchClockStart = uptime
    }

    /// The core retains hitches across sessions. Read once on the emulation thread before boot
    /// to capture a cursor past the prior session, then read each gameplay batch off the main actor.
    nonisolated static func readHitches(after cursor: UInt64) -> (cursor: UInt64, hitches: [AZHitch]) {
        var next = cursor
        var buffer = [AZHitch](repeating: AZHitch(), count: 256)
        let count = Int(az_get_hitches(&next, &buffer, Int32(buffer.count)))
        buffer.removeLast(buffer.count - count)
        return (next, buffer)
    }

    func pollHitches() {
        applyThermalSafeStepDownIfNeeded()
        guard hitchPoll == nil, let session = sessionID,
              let cursor = hitchCursor, let start = hitchClockStart else { return }
        let state = EmulatorCore.shared.state
        guard state == .running || state == .paused else { return }

        hitchPoll = Task {
            let batch = await Task.detached(priority: .utility) {
                Self.readHitches(after: cursor)
            }.value
            guard sessionID == session else { return }
            hitchPoll = nil
            hitchCursor = batch.cursor
            recentHitches.append(contentsOf: batch.hitches)
            let cutoff = ProcessInfo.processInfo.systemUptime - start - 30
            recentHitches.removeAll { $0.at_s < cutoff }
            let count = recentHitches.count
            let maximum = recentHitches.map(\.gap_ms).max() ?? 0
            if count != recentHitchCount { recentHitchCount = count }
            if maximum != lastHitchMs { lastHitchMs = maximum }
        }
    }

    func applyThermalSafeStepDownIfNeeded() {
        guard thermalState == .serious || thermalState == .critical else { return }
        if let protectedThermalState, protectedThermalState.rawValue >= thermalState.rawValue { return }
        let current = AppSettings.shared.effectiveResolutionFactor
        let next = thermalState == .critical ? 1 : max(1, current - 1)
        if lowerResolution(to: next, reason: "기기 발열") {
            protectedThermalState = thermalState
        }
    }

    @objc private nonisolated func powerOrThermalStateChanged() {
        Task { @MainActor in
            thermalState = ProcessInfo.processInfo.thermalState
            isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
            if thermalState == .nominal || thermalState == .fair {
                protectedThermalState = nil
            }
            updateRecommendation()
            applyThermalSafeStepDownIfNeeded()
        }
    }

    @objc private nonisolated func memoryWarningReceived() {
        Task { @MainActor in
            memoryWarningCount += 1
            log.warning("System memory warning \(self.memoryWarningCount, privacy: .public)")
            let current = AppSettings.shared.effectiveResolutionFactor
            _ = lowerResolution(to: max(1, current - 1), reason: "메모리 부족")
        }
    }

    private func updateRecommendation() {
        if thermalState == .critical || thermalState == .serious {
            thermalRecommendation = "기기 온도가 높습니다. 저발열 · 절전 프리셋을 권장합니다."
        } else if isLowPowerMode {
            thermalRecommendation = "저전력 모드에서는 저발열 · 절전 프리셋을 권장합니다."
        } else {
            thermalRecommendation = nil
        }
    }

    @discardableResult
    private func lowerResolution(to resolution: Int, reason: String) -> Bool {
        let settings = AppSettings.shared
        let core = EmulatorCore.shared
        guard settings.autoThermalProtection, sessionID != nil,
              core.state == .running || core.state == .paused, az_is_running(),
              settings.effectiveResolutionFactor > 1 else { return false }
        let target = max(1, resolution)
        guard target < settings.effectiveResolutionFactor else { return false }
        settings.sessionResolutionOverride = target
        core.reloadSettings()
        statusMessage = "\(reason)으로 이번 세션 해상도를 \(target)×로 임시 낮췄습니다."
        log.notice("Protection temporarily lowered session resolution to \(target, privacy: .public)x")
        return true
    }
}

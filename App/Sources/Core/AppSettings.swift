import Foundation
import SwiftUI

/// User-facing settings. App-only preferences live in UserDefaults; emulator settings are also
/// written to <Documents>/Azahar/config/ios-config.ini, which the core reads (keys are
/// Azahar's own setting names, so the file matches a desktop qt-config.ini).
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    enum ScreenLayout: Int, CaseIterable, Identifiable {
        case stacked = 0, single = 1, largeSmall = 2, sideBySide = 3, hybrid = 4
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .stacked: return "상하 배치"
            case .single: return "단일 화면"
            case .largeSmall: return "큰 화면 + 작은 화면"
            case .sideBySide: return "좌우 나란히"
            case .hybrid: return "하이브리드"
            }
        }
        /// Value of Settings::LayoutOption on non-Android builds
        /// (Default, SingleScreen, LargeScreen, SideScreen, SeparateWindows, HybridScreen, Custom).
        var coreValue: Int {
            switch self {
            case .stacked: return 0
            case .single: return 1
            case .largeSmall: return 2
            case .sideBySide: return 3
            case .hybrid: return 5
            }
        }
    }

    enum PortraitLayout: Int, CaseIterable, Identifiable {
        case topFullWidth = 0
        case original = 2

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .topFullWidth: return "상단 꽉 차게"
            case .original: return "기본 비율 (1:1)"
            }
        }
    }

    enum SmallScreenPosition: Int, CaseIterable, Identifiable {
        case topRight = 0, middleRight = 1, bottomRight = 2
        case topLeft = 3, middleLeft = 4, bottomLeft = 5
        case aboveLarge = 6, belowLarge = 7

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .topRight: return "오른쪽 위"
            case .middleRight: return "오른쪽 가운데"
            case .bottomRight: return "오른쪽 아래"
            case .topLeft: return "왼쪽 위"
            case .middleLeft: return "왼쪽 가운데"
            case .bottomLeft: return "왼쪽 아래"
            case .aboveLarge: return "큰 화면 위"
            case .belowLarge: return "큰 화면 아래"
            }
        }
    }

    enum AspectRatioOption: Int, CaseIterable, Identifiable {
        case automatic = 0, r16_9 = 1, r4_3 = 2, r21_9 = 3, r16_10 = 4, stretch = 5
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .automatic: return "기본 비율"
            case .r16_9: return "16:9"
            case .r4_3: return "4:3"
            case .r21_9: return "21:9"
            case .r16_10: return "16:10"
            case .stretch: return "화면 채우기 (늘리기)"
            }
        }
    }

    enum PerfOverlay: Int, CaseIterable, Identifiable {
        case off = 0, fps = 1, detailed = 2
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .off: return "표시 안 함"
            case .fps: return "FPS만 표시"
            case .detailed: return "상세 (FPS, 속도, 프레임 시간)"
            }
        }
        var shortTitle: String {
            switch self {
            case .off: return "성능 표시 끔"
            case .fps: return "FPS"
            case .detailed: return "상세"
            }
        }
    }

    enum HandheldFilter: String, CaseIterable, Identifiable {
        case sharp, lcd, smooth
        var id: String { rawValue }
        var title: String {
            switch self {
            case .sharp: return "선명"
            case .lcd: return "LCD 격자"
            case .smooth: return "부드럽게"
            }
        }
    }

    // MARK: - Handheld (DS / GBA / GBC / GB)
    @AppStorage("handheldAutoResume") var handheldAutoResume = true { willSet { objectWillChange.send() } }
    @AppStorage("handheldFilter") private var handheldFilterRaw = HandheldFilter.sharp.rawValue { willSet { objectWillChange.send() } }

    var handheldFilter: HandheldFilter {
        get { HandheldFilter(rawValue: handheldFilterRaw) ?? .sharp }
        set { handheldFilterRaw = newValue.rawValue }
    }

    // MARK: - Skin & Layout
    @AppStorage("skinID") var skinID = ManicSkin.standardID { willSet { objectWillChange.send() } }
    @AppStorage("skinOpacity") var skinOpacity = 1.0 { willSet { objectWillChange.send() } }
    @AppStorage("hideVirtualControls") var hideVirtualControls = false { willSet { objectWillChange.send() } }
    @AppStorage("flexPreset") private var flexPresetRaw = FlexScreenPreset.skinDefault.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("flexScale") var flexScale = 1.0 { willSet { objectWillChange.send() } }
    @AppStorage("flexGap") var flexGap = 0.0 { willSet { objectWillChange.send() } }
    @AppStorage("flexOffsetY") var flexOffsetY = 0.0 { willSet { objectWillChange.send() } }

    var flexPreset: FlexScreenPreset {
        get { FlexScreenPreset(rawValue: flexPresetRaw) ?? .skinDefault }
        set { flexPresetRaw = newValue.rawValue }
    }

    // MARK: - Bifold Built-in Layout (used when skinID == "none" or hidden standard bezel)
    @AppStorage("landscapeLayout") private var landscapeLayoutRaw = ScreenLayout.sideBySide.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("portraitLayout") private var portraitLayoutRaw = PortraitLayout.topFullWidth.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("swapScreens") var swapScreens = false { willSet { objectWillChange.send() } }
    @AppStorage("uprightScreen") var uprightScreen = false { willSet { objectWillChange.send() } }
    @AppStorage("largeScreenProportion") var largeScreenProportion = 4.0 { willSet { objectWillChange.send() } }
    @AppStorage("smallScreenPosition") private var smallScreenPositionRaw = SmallScreenPosition.bottomRight.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("screenGap") var screenGap = 0 { willSet { objectWillChange.send() } }
    @AppStorage("aspectRatio") private var aspectRatioRaw = AspectRatioOption.automatic.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("useIntegerScaling") var useIntegerScaling = false { willSet { objectWillChange.send() } }
    @AppStorage("bgRed") var bgRed = 0.0 { willSet { objectWillChange.send() } }
    @AppStorage("bgGreen") var bgGreen = 0.0 { willSet { objectWillChange.send() } }
    @AppStorage("bgBlue") var bgBlue = 0.0 { willSet { objectWillChange.send() } }

    var landscapeLayout: ScreenLayout {
        get { ScreenLayout(rawValue: landscapeLayoutRaw) ?? .sideBySide }
        set { landscapeLayoutRaw = newValue.rawValue }
    }
    var portraitLayout: PortraitLayout {
        get { PortraitLayout(rawValue: portraitLayoutRaw) ?? .topFullWidth }
        set { portraitLayoutRaw = newValue.rawValue }
    }
    var smallScreenPosition: SmallScreenPosition {
        get { SmallScreenPosition(rawValue: smallScreenPositionRaw) ?? .bottomRight }
        set { smallScreenPositionRaw = newValue.rawValue }
    }
    var aspectRatio: AspectRatioOption {
        get { AspectRatioOption(rawValue: aspectRatioRaw) ?? .automatic }
        set { aspectRatioRaw = newValue.rawValue }
    }

    // MARK: - Graphics & Renderer
    @AppStorage("graphicsAPI") var graphicsAPI = 2 { willSet { objectWillChange.send() } } // 2 = Vulkan, 0 = Software
    @AppStorage("resolutionFactor") var resolutionFactor = PerformancePreset.balanced.resolutionFactor ?? 2 { willSet { objectWillChange.send() } } // 0 = auto, 1..10
    /// Temporary per-session resolution cap set by thermal/memory protection (never persisted).
    @Published var sessionResolutionOverride: Int? = nil
    var effectiveResolutionFactor: Int { sessionResolutionOverride ?? resolutionFactor }
    @AppStorage("useHWShader") var useHWShader = true { willSet { objectWillChange.send() } }
    @AppStorage("spirvShaderGen") var spirvShaderGen = true { willSet { objectWillChange.send() } }
    @AppStorage("disableSpirvOptimizer") var disableSpirvOptimizer = true { willSet { objectWillChange.send() } }
    @AppStorage("asyncShaders") var asyncShaders = true { willSet { objectWillChange.send() } }
    @AppStorage("asyncPresentation") var asyncPresentation = true { willSet { objectWillChange.send() } }
    @AppStorage("diskShaderCache") var diskShaderCache = true { willSet { objectWillChange.send() } }
    @AppStorage("accurateMul") var accurateMul = true { willSet { objectWillChange.send() } }
    @AppStorage("skipDuplicateFrames") var skipDuplicateFrames = false { willSet { objectWillChange.send() } }
    @AppStorage("disableRightEyeRender") var disableRightEyeRender = false { willSet { objectWillChange.send() } }
    @AppStorage("textureFilter") var textureFilter = 0 { willSet { objectWillChange.send() } }
    @AppStorage("textureSampling") var textureSampling = 0 { willSet { objectWillChange.send() } }
    @AppStorage("linearFiltering") var linearFiltering = true { willSet { objectWillChange.send() } }
    @AppStorage("vsync") var vsync = true { willSet { objectWillChange.send() } }
    @AppStorage("render3D") var render3D = 0 { willSet { objectWillChange.send() } }
    @AppStorage("factor3D") var factor3D = 0 { willSet { objectWillChange.send() } }
    @AppStorage("swapEyes3D") var swapEyes3D = false { willSet { objectWillChange.send() } }
    @AppStorage("monoRenderOption") var monoRenderOption = 0 { willSet { objectWillChange.send() } }
    @AppStorage("simulateGPUTimings") var simulateGPUTimings = false { willSet { objectWillChange.send() } }
    @AppStorage("delayGameRenderThreadUs") var delayGameRenderThreadUs = 0 { willSet { objectWillChange.send() } }
    @AppStorage("customTextures") var customTextures = false { willSet { objectWillChange.send() } }
    @AppStorage("preloadTextures") var preloadTextures = false { willSet { objectWillChange.send() } }
    @AppStorage("asyncCustomLoading") var asyncCustomLoading = true { willSet { objectWillChange.send() } }
    @AppStorage("dumpTextures") var dumpTextures = false { willSet { objectWillChange.send() } }

    // MARK: - Performance & Storage
    @AppStorage("performancePreset") private var performancePresetRaw = PerformancePreset.balanced.rawValue { willSet { objectWillChange.send() } }
    @AppStorage("autoThermalProtection") var autoThermalProtection = true { willSet { objectWillChange.send() } }
    var performancePreset: PerformancePreset {
        get { PerformancePreset(rawValue: performancePresetRaw) ?? .balanced }
        set { performancePresetRaw = newValue.rawValue }
    }

    @AppStorage("useCPUJIT") var useCPUJIT = false { willSet { objectWillChange.send() } }
    @AppStorage("cpuClock") var cpuClock = 100 { willSet { objectWillChange.send() } }
    @AppStorage("cpuClockAuto") var cpuClockAuto = true { willSet { objectWillChange.send() } }
    var effectiveCPUClock: Int { cpuClockAuto ? 50 : cpuClock }
    @AppStorage("frameLimit") var frameLimit = 100 { willSet { objectWillChange.send() } }
    @AppStorage("fastForwardSpeed") var fastForwardSpeed = 300 { willSet { objectWillChange.send() } }
    @AppStorage("deterministicAsyncOps") var deterministicAsyncOps = false { willSet { objectWillChange.send() } }
    @AppStorage("asyncFSOps") var asyncFSOps = true { willSet { objectWillChange.send() } }
    @AppStorage("compressCIAInstalls") var compressCIAInstalls = false { willSet { objectWillChange.send() } }
    @AppStorage("deleteCIAAfterInstall") var deleteCIAAfterInstall = false { willSet { objectWillChange.send() } }

    // MARK: - Developer
    @AppStorage("perfOverlay") private var perfOverlayRaw = PerfOverlay.off.rawValue { willSet { objectWillChange.send() } }
    var perfOverlay: PerfOverlay {
        get { PerfOverlay(rawValue: perfOverlayRaw) ?? .off }
        set { perfOverlayRaw = newValue.rawValue }
    }

    // MARK: - Audio & Mic
    @AppStorage("volume") var volume = 1.0 { willSet { objectWillChange.send() } }
    @AppStorage("audioStretching") var audioStretching = true { willSet { objectWillChange.send() } }
    @AppStorage("lleAudio") var lleAudio = false { willSet { objectWillChange.send() } }
    @AppStorage("audioEmulation") var audioEmulation = 0 { willSet { objectWillChange.send() } }
    @AppStorage("realtimeAudio") var realtimeAudio = false { willSet { objectWillChange.send() } }
    @AppStorage("audioOutputType") var audioOutputType = 0 { willSet { objectWillChange.send() } }
    @AppStorage("audioInputType") var audioInputType = 1 { willSet { objectWillChange.send() } }
    @AppStorage("simulateHeadphones") var simulateHeadphones = false { willSet { objectWillChange.send() } }

    // MARK: - System
    @AppStorage("isNew3DS") var isNew3DS = true { willSet { objectWillChange.send() } }
    @AppStorage("region") var region = -1 { willSet { objectWillChange.send() } }
    @AppStorage("applyRegionFreePatch") var applyRegionFreePatch = true { willSet { objectWillChange.send() } }
    @AppStorage("lleApplets") var lleApplets = false { willSet { objectWillChange.send() } }
    @AppStorage("useVirtualSD") var useVirtualSD = true { willSet { objectWillChange.send() } }
    @AppStorage("enableRequiredOnlineLLE") var enableRequiredOnlineLLE = false { willSet { objectWillChange.send() } }
    @AppStorage("initClock") var initClock = 0 { willSet { objectWillChange.send() } }
    @AppStorage("initTime") var initTime = 946681277 { willSet { objectWillChange.send() } }
    @AppStorage("initTicksType") var initTicksType = 0 { willSet { objectWillChange.send() } }
    @AppStorage("initTicksOverride") var initTicksOverride = 0 { willSet { objectWillChange.send() } }
    @AppStorage("stepsPerHour") var stepsPerHour = 0 { willSet { objectWillChange.send() } }
    @AppStorage("pluginLoader") var pluginLoader = false { willSet { objectWillChange.send() } }
    @AppStorage("allowPluginLoader") var allowPluginLoader = true { willSet { objectWillChange.send() } }

    // MARK: - Controls
    @AppStorage("controllerOpacity") var controllerOpacity = 0.85 { willSet { objectWillChange.send() } }
    @AppStorage("haptics") var haptics = true { willSet { objectWillChange.send() } }
    @AppStorage("hapticStrength") var hapticStrength = 2 { willSet { objectWillChange.send() } } // 0 off, 1 soft, 2 medium, 3 heavy
    @AppStorage("stickDeadzone") var stickDeadzone = 0.08 { willSet { objectWillChange.send() } }
    @AppStorage("motionControls") var motionControls = true { willSet { objectWillChange.send() } }
    @AppStorage("hideControllerWithGamepad") var hideControllerWithGamepad = true { willSet { objectWillChange.send() } }

    // MARK: - Multiplayer
    @AppStorage("nickname") var nickname = "" { willSet { objectWillChange.send() } }
    @AppStorage("lobbyURL") var lobbyURL = "" { willSet { objectWillChange.send() } }
    @AppStorage("lobbyToken") var lobbyToken = "" { willSet { objectWillChange.send() } }
    @AppStorage("lanDiscovery") var lanDiscovery = true { willSet { objectWillChange.send() } }

    var effectiveHapticStrength: Int { haptics ? hapticStrength : 0 }

    private init() {
        let d = UserDefaults.standard
        let saved = d.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        if saved["cpuClockAuto"] == nil, let manual = saved["cpuClock"] as? Int, manual != 100 {
            cpuClockAuto = false
        }
        if !d.bool(forKey: "controllerOpacityMigrated") {
            if d.object(forKey: "controllerOpacity") != nil, abs(controllerOpacity - 0.55) < 0.001 { controllerOpacity = 0.85 }
            d.set(true, forKey: "controllerOpacityMigrated")
        }
        if d.object(forKey: "audioEmulation") == nil, d.bool(forKey: "lleAudio") {
            audioEmulation = 1
        }
        if d.object(forKey: "hapticStrength") == nil, d.object(forKey: "haptics") != nil, !haptics {
            hapticStrength = 0
        }
        if nickname.isEmpty {
            nickname = "iOS-" + String(UUID().uuidString.prefix(4))
        }
        if lobbyToken.isEmpty {
            lobbyToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        }
    }

    func markCustomPresetIfNeeded() {
        if performancePreset != .custom {
            performancePreset = .custom
        }
    }

    func resetFlexLayout() {
        flexPreset = .skinDefault
        flexScale = 1.0
        flexGap = 0.0
        flexOffsetY = 0.0
    }

    func resetAdvancedDefaults() {
        graphicsAPI = 2
        resolutionFactor = 2
        useHWShader = true
        spirvShaderGen = true
        disableSpirvOptimizer = true
        asyncShaders = true
        asyncPresentation = true
        diskShaderCache = true
        accurateMul = true
        skipDuplicateFrames = false
        disableRightEyeRender = false
        textureFilter = 0
        textureSampling = 0
        linearFiltering = true
        vsync = true
        render3D = 0
        factor3D = 0
        swapEyes3D = false
        monoRenderOption = 0
        simulateGPUTimings = false
        delayGameRenderThreadUs = 0
        customTextures = false
        preloadTextures = false
        asyncCustomLoading = true
        dumpTextures = false

        useCPUJIT = false
        cpuClockAuto = true
        cpuClock = 100
        frameLimit = 100
        fastForwardSpeed = 300
        deterministicAsyncOps = false
        asyncFSOps = true
        compressCIAInstalls = false

        audioEmulation = 0
        lleAudio = false
        audioStretching = true
        realtimeAudio = false
        volume = 1.0
        audioOutputType = 0
        audioInputType = 1
        simulateHeadphones = false

        isNew3DS = true
        region = -1
        applyRegionFreePatch = true
        lleApplets = false
        useVirtualSD = true
        enableRequiredOnlineLLE = false
        initClock = 0
        initTime = 946681277
        initTicksType = 0
        initTicksOverride = 0
        stepsPerHour = 0
        pluginLoader = false
        allowPluginLoader = true

        bgRed = 0.0
        bgGreen = 0.0
        bgBlue = 0.0
    }

    private func fmt(_ v: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), v)
    }

    /// Writes the emulator part of the settings for the core.
    func writeCoreConfig(to userDirectory: URL) {
        #if APPSTORE
        let allowJIT = false
        #else
        let allowJIT = useCPUJIT
        #endif
        let effectiveAPI = graphicsAPI == 1 ? 2 : graphicsAPI
        let effectiveAudioEmu = lleAudio && audioEmulation == 0 ? 1 : audioEmulation
        let ini = """
        ; Written by PIEMU. Edit settings in the app instead of here.
        [Core]
        use_cpu_jit = \(allowJIT)
        cpu_clock_percentage = \(effectiveCPUClock)
        deterministic_async_operations = \(deterministicAsyncOps)

        [Renderer]
        graphics_api = \(effectiveAPI)
        use_hw_shader = \(useHWShader)
        shaders_accurate_mul = \(accurateMul)
        use_disk_shader_cache = \(diskShaderCache)
        async_shader_compilation = \(asyncShaders)
        async_presentation = \(asyncPresentation)
        spirv_shader_gen = \(spirvShaderGen)
        disable_spirv_optimizer = \(disableSpirvOptimizer)
        resolution_factor = \(effectiveResolutionFactor)
        frame_limit = \(frameLimit)
        use_vsync = \(vsync)
        use_skip_duplicate_frames = \(skipDuplicateFrames)
        use_integer_scaling = \(useIntegerScaling)
        texture_filter = \(textureFilter)
        texture_sampling = \(textureSampling)
        filter_mode = \(linearFiltering)
        disable_right_eye_render = \(disableRightEyeRender)
        render_3d = \(render3D)
        factor_3d = \(factor3D)
        swap_eyes_3d = \(swapEyes3D)
        mono_render_option = \(monoRenderOption)
        bg_red = \(fmt(bgRed))
        bg_green = \(fmt(bgGreen))
        bg_blue = \(fmt(bgBlue))
        simulate_3ds_gpu_timings = \(simulateGPUTimings)
        delay_game_render_thread_us = \(delayGameRenderThreadUs)

        [Utility]
        custom_textures = \(customTextures)
        preload_textures = \(preloadTextures)
        async_custom_loading = \(asyncCustomLoading)
        dump_textures = \(dumpTextures)

        [Layout]
        layout_option = \(landscapeLayout.coreValue)
        portrait_layout_option = \(portraitLayout.rawValue)
        swap_screen = \(swapScreens)
        upright_screen = \(uprightScreen)
        large_screen_proportion = \(fmt(largeScreenProportion))
        small_screen_position = \(smallScreenPosition.rawValue)
        screen_gap = \(screenGap)
        aspect_ratio = \(aspectRatio.rawValue)

        [Audio]
        audio_emulation = \(effectiveAudioEmu)
        enable_audio_stretching = \(audioStretching)
        enable_realtime_audio = \(realtimeAudio)
        volume = \(fmt(volume))
        output_type = \(audioOutputType)
        input_type = \(audioInputType)
        simulate_headphones_plugged = \(simulateHeadphones)

        [System]
        is_new_3ds = \(isNew3DS)
        lle_applets = \(lleApplets)
        region_value = \(region)
        apply_region_free_patch = \(applyRegionFreePatch)
        enable_required_online_lle_modules = \(enableRequiredOnlineLLE)
        init_clock = \(initClock)
        init_time = \(initTime)
        init_ticks_type = \(initTicksType)
        init_ticks_override = \(initTicksOverride)
        steps_per_hour = \(stepsPerHour)
        plugin_loader = \(pluginLoader)
        allow_plugin_loader = \(allowPluginLoader)

        [Data Storage]
        use_virtual_sd = \(useVirtualSD)
        async_fs_operations = \(asyncFSOps)
        compress_cia_installs = \(compressCIAInstalls)

        [WebService]
        web_api_url = \(lobbyURL)
        network_token = \(lobbyToken)

        [Miscellaneous]
        log_filter = *:Info

        """
        let url = userDirectory.appendingPathComponent("config/ios-config.ini")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? ini.write(to: url, atomically: true, encoding: .utf8)
    }
}

// Reads user_dir/config/ios-config.ini (written by the Swift settings screen) into
// Settings::values. Keys are Azahar's own setting labels, so the file is easy to compare
// with a desktop qt-config.ini. Licensed under GPLv2 or any later version.

#include <INIReader.h>
#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#include "az_internal.h"
#include "common/file_util.h"
#include "common/logging/backend.h"
#include "common/logging/filter.h"
#include "common/logging/log.h"
#include "common/settings.h"
#include "core/hle/service/service.h"

namespace AzIOS::Config {

namespace {

constexpr const char* kDefaultIni = R"([Core]
use_cpu_jit = true
cpu_clock_percentage = 100
deterministic_async_operations = false

[Renderer]
graphics_api = 2
use_hw_shader = true
use_shader_jit = true
shaders_accurate_mul = true
use_disk_shader_cache = true
async_shader_compilation = true
async_presentation = true
spirv_shader_gen = true
disable_spirv_optimizer = true
resolution_factor = 2
frame_limit = 100
use_vsync = true
use_skip_duplicate_frames = false
use_integer_scaling = false
texture_filter = 0
texture_sampling = 0
filter_mode = true
disable_right_eye_render = false
render_3d = 0
factor_3d = 0
swap_eyes_3d = false
mono_render_option = 0
bg_red = 0.0
bg_green = 0.0
bg_blue = 0.0
simulate_3ds_gpu_timings = false
delay_game_render_thread_us = 0

[Utility]
custom_textures = false
preload_textures = false
async_custom_loading = true
dump_textures = false

[Layout]
layout_option = 0
portrait_layout_option = 0
swap_screen = false
upright_screen = false
large_screen_proportion = 4
small_screen_position = 2
screen_gap = 0
aspect_ratio = 0

[Audio]
audio_emulation = 0
enable_audio_stretching = true
enable_realtime_audio = false
volume = 1
output_type = 0
input_type = 1
simulate_headphones_plugged = false

[System]
is_new_3ds = true
lle_applets = false
region_value = -1
apply_region_free_patch = true
enable_required_online_lle_modules = false
init_clock = 0
init_time = 946681277
init_ticks_type = 0
init_ticks_override = 0
steps_per_hour = 0
plugin_loader = false
allow_plugin_loader = true

[Data Storage]
use_virtual_sd = true
async_fs_operations = true
compress_cia_installs = false

[WebService]
web_api_url =
network_token =

[Miscellaneous]
log_filter = *:Info
)";

template <typename T, bool ranged>
void Read(INIReader& ini, const std::string& section, Settings::Setting<T, ranged>& setting) {
    if constexpr (std::is_same_v<T, bool>) {
        setting = ini.GetBoolean(section, setting.GetLabel(), setting.GetDefault());
    } else if constexpr (std::is_same_v<T, std::string>) {
        setting = ini.Get(section, setting.GetLabel(), setting.GetDefault());
    } else if constexpr (std::is_floating_point_v<T>) {
        setting = static_cast<T>(
            ini.GetReal(section, setting.GetLabel(), static_cast<double>(setting.GetDefault())));
    } else {
        setting = static_cast<T>(ini.GetInteger(section, setting.GetLabel(),
                                                static_cast<long>(setting.GetDefault())));
    }
}

void BindInput() {
    auto& profile = Settings::values.current_input_profile;
    for (int i = 0; i < Settings::NativeButton::NumButtons; ++i) {
        // AZButton is declared in the same order as Settings::NativeButton.
        profile.buttons[i] = Pad::ButtonParam(i);
    }
    for (int i = 0; i < Settings::NativeAnalog::NumAnalogs; ++i) {
        profile.analogs[i] = Pad::StickParam(i);
    }
    profile.motion_device = Pad::MotionParam();
    profile.touch_device = "engine:emu_window";
}

} // namespace

std::string Path() {
    return FileUtil::GetUserPath(FileUtil::UserPath::ConfigDir) + "ios-config.ini";
}

void Load() {
    const std::string path = Path();
    if (!FileUtil::Exists(path)) {
        FileUtil::CreateFullPath(path);
        FileUtil::WriteStringToFile(true, path, kDefaultIni);
    }

    std::string buffer;
    FileUtil::ReadFileToString(true, path, buffer);
    INIReader ini(buffer.c_str(), buffer.size());
    if (ini.ParseError() < 0) {
        LOG_ERROR(Config, "Could not parse {}, using defaults", path);
        buffer = kDefaultIni;
    }
    INIReader parsed(buffer.c_str(), buffer.size());
    auto& v = Settings::values;

    // Core
    Read(parsed, "Core", v.use_cpu_jit);
    Read(parsed, "Core", v.cpu_clock_percentage);
    Read(parsed, "Core", v.deterministic_async_operations);

    // Renderer
    Read(parsed, "Renderer", v.graphics_api);
    Read(parsed, "Renderer", v.use_hw_shader);
    Read(parsed, "Renderer", v.use_shader_jit);
    Read(parsed, "Renderer", v.shaders_accurate_mul);
    Read(parsed, "Renderer", v.use_disk_shader_cache);
    Read(parsed, "Renderer", v.async_shader_compilation);
    Read(parsed, "Renderer", v.async_presentation);
    Read(parsed, "Renderer", v.spirv_shader_gen);
    Read(parsed, "Renderer", v.disable_spirv_optimizer);
    Read(parsed, "Renderer", v.resolution_factor);
    Read(parsed, "Renderer", v.frame_limit);
    Read(parsed, "Renderer", v.use_vsync);
    Read(parsed, "Renderer", v.use_skip_duplicate_frames);
    Read(parsed, "Renderer", v.use_integer_scaling);
    Read(parsed, "Renderer", v.texture_filter);
    Read(parsed, "Renderer", v.texture_sampling);
    Read(parsed, "Renderer", v.filter_mode);
    Read(parsed, "Renderer", v.disable_right_eye_render);
    Read(parsed, "Renderer", v.render_3d);
    Read(parsed, "Renderer", v.factor_3d);
    Read(parsed, "Renderer", v.swap_eyes_3d);
    Read(parsed, "Renderer", v.mono_render_option);
    Read(parsed, "Renderer", v.bg_red);
    Read(parsed, "Renderer", v.bg_green);
    Read(parsed, "Renderer", v.bg_blue);
    Read(parsed, "Renderer", v.simulate_3ds_gpu_timings);
    Read(parsed, "Renderer", v.delay_game_render_thread_us);

    // Utility
    Read(parsed, "Utility", v.custom_textures);
    Read(parsed, "Utility", v.preload_textures);
    Read(parsed, "Utility", v.async_custom_loading);
    Read(parsed, "Utility", v.dump_textures);

    // Layout
    Read(parsed, "Layout", v.layout_option);
    Read(parsed, "Layout", v.portrait_layout_option);
    Read(parsed, "Layout", v.swap_screen);
    Read(parsed, "Layout", v.upright_screen);
    Read(parsed, "Layout", v.large_screen_proportion);
    Read(parsed, "Layout", v.small_screen_position);
    Read(parsed, "Layout", v.screen_gap);
    Read(parsed, "Layout", v.aspect_ratio);

    // Audio
    Read(parsed, "Audio", v.audio_emulation);
    Read(parsed, "Audio", v.enable_audio_stretching);
    Read(parsed, "Audio", v.enable_realtime_audio);
    Read(parsed, "Audio", v.volume);
    Read(parsed, "Audio", v.output_type);
    Read(parsed, "Audio", v.input_type);
    Read(parsed, "Audio", v.simulate_headphones_plugged);

    // System
    Read(parsed, "System", v.is_new_3ds);
    Read(parsed, "System", v.lle_applets);
    Read(parsed, "System", v.region_value);
    Read(parsed, "System", v.apply_region_free_patch);
    Read(parsed, "System", v.init_clock);
    Read(parsed, "System", v.init_time);
    Read(parsed, "System", v.init_ticks_type);
    Read(parsed, "System", v.init_ticks_override);
    Read(parsed, "System", v.steps_per_hour);
    Read(parsed, "System", v.plugin_loader_enabled);
    Read(parsed, "System", v.allow_plugin_loader);

    // Data Storage
    Read(parsed, "Data Storage", v.use_virtual_sd);
    Read(parsed, "Data Storage", v.async_fs_operations);
    Read(parsed, "Data Storage", v.compress_cia_installs);

    // Every HLE service module needs an entry, otherwise Service::Init() throws.
    for (const auto& service_module : Service::service_module_map) {
        v.lle_modules[service_module.name] =
            parsed.GetBoolean("Debugging", "LLE\\" + service_module.name, false);
    }
    Read(parsed, "System", v.enable_required_online_lle_modules);

    // Web service (lobby)
    Read(parsed, "WebService", v.web_api_url);
    Read(parsed, "WebService", v.network_token);

    // Logging
    Read(parsed, "Miscellaneous", v.log_filter);
    Common::Log::Filter filter;
    filter.ParseFilterString(v.log_filter.GetValue());
    Common::Log::SetGlobalFilter(filter);

#if !defined(__APPLE__)
    // Host-side unit tests have no GPU surface; use the software rasteriser.
    v.graphics_api = Settings::GraphicsAPI::Software;
#elif TARGET_OS_SIMULATOR
    // The iOS Simulator's Metal driver aborts on MoltenVK texel buffers (MTLSimBuffer
    // newTextureWithDescriptor), so the simulator always uses the software renderer.
    v.graphics_api = Settings::GraphicsAPI::Software;
#else
    if (v.graphics_api.GetValue() == Settings::GraphicsAPI::OpenGL) {
        v.graphics_api = Settings::GraphicsAPI::Vulkan;
    }
#endif

    {
        auto& st = GetState();
        std::scoped_lock lock{st.info_mutex};
        st.configured_layout_option = static_cast<int>(v.layout_option.GetValue());
        st.configured_portrait_layout_option =
            static_cast<int>(v.portrait_layout_option.GetValue());
    }
    ApplyCustomLayoutOverrideIfActive();

    // JIT policy: never ask the core for JIT if the process cannot map executable pages,
    // otherwise dynarmic would crash on its first block.
    const AZJitStatus jit = DetectJit(true);
    if (jit == AZ_JIT_UNAVAILABLE || jit == AZ_JIT_DISABLED_BUILD) {
        v.use_cpu_jit = false;
        v.use_shader_jit = false;
    }
#if defined(__APPLE__)
    // The shader JIT is x86-64 only; there is nothing to gain on ARM.
    v.use_shader_jit = false;
#endif

    BindInput();
    LOG_INFO(Config, "Loaded {} (cpu_jit={}, api={})", path, v.use_cpu_jit.GetValue(),
             static_cast<int>(v.graphics_api.GetValue()));
}

void ApplyCustomLayoutOverrideIfActive() {
    bool active = false;
    uint16_t tx = 0, ty = 0, tw = 0, th = 0;
    uint16_t bx = 0, by = 0, bw = 0, bh = 0;
    {
        auto& st = GetState();
        std::scoped_lock lock{st.info_mutex};
        active = st.custom_layout_active;
        tx = st.custom_top_x;
        ty = st.custom_top_y;
        tw = st.custom_top_w;
        th = st.custom_top_h;
        bx = st.custom_bot_x;
        by = st.custom_bot_y;
        bw = st.custom_bot_w;
        bh = st.custom_bot_h;
    }
    if (!active) {
        return;
    }
    auto& v = Settings::values;
    v.layout_option = Settings::LayoutOption::CustomLayout;
    v.portrait_layout_option = Settings::PortraitLayoutOption::PortraitCustomLayout;
    const bool swapped = v.swap_screen.GetValue();
    // CustomFrameLayout swaps top and bottom when swap_screen is true, whereas
    // AzaharCore's custom_top/bot are already resolved for top/bottom LCD content.
    const uint16_t sx = swapped ? bx : tx;
    const uint16_t sy = swapped ? by : ty;
    const uint16_t sw = swapped ? bw : tw;
    const uint16_t sh = swapped ? bh : th;
    const uint16_t dx = swapped ? tx : bx;
    const uint16_t dy = swapped ? ty : by;
    const uint16_t dw = swapped ? tw : bw;
    const uint16_t dh = swapped ? th : bh;
    v.custom_top_x = sx;
    v.custom_top_y = sy;
    v.custom_top_width = sw;
    v.custom_top_height = sh;
    v.custom_bottom_x = dx;
    v.custom_bottom_y = dy;
    v.custom_bottom_width = dw;
    v.custom_bottom_height = dh;
    v.custom_portrait_top_x = sx;
    v.custom_portrait_top_y = sy;
    v.custom_portrait_top_width = sw;
    v.custom_portrait_top_height = sh;
    v.custom_portrait_bottom_x = dx;
    v.custom_portrait_bottom_y = dy;
    v.custom_portrait_bottom_width = dw;
    v.custom_portrait_bottom_height = dh;
}

} // namespace AzIOS::Config

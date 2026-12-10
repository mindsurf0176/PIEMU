// EmuWindow for iOS: hands a CAMetalLayer to the Vulkan renderer (MoltenVK).
// Licensed under GPLv2 or any later version.

#include <algorithm>
#include <cmath>

#include "az_internal.h"
#include "common/dynamic_library/dynamic_library.h"
#include "common/logging/log.h"
#include "common/settings.h"

namespace AzIOS {

namespace {

/// The Vulkan renderer asks the graphics context for the driver library. On iOS the frontend
/// supplies the embedded MoltenVK so the core does not need to guess a dylib name.
class GraphicsContextApple final : public Frontend::GraphicsContext {
public:
    explicit GraphicsContextApple(std::shared_ptr<Common::DynamicLibrary> lib)
        : driver_library{std::move(lib)} {}

    std::shared_ptr<Common::DynamicLibrary> GetDriverLibrary() override {
        return driver_library;
    }

private:
    std::shared_ptr<Common::DynamicLibrary> driver_library;
};

Frontend::WindowSystemType SurfaceType() {
#if defined(__APPLE__)
    return Frontend::WindowSystemType::MacOS; // VK_EXT_metal_surface, used for iOS too
#else
    return Frontend::WindowSystemType::Headless;
#endif
}

} // namespace

EmuWindowApple::EmuWindowApple(std::shared_ptr<Common::DynamicLibrary> driver_library_)
    : Frontend::EmuWindow(false), driver_library{std::move(driver_library_)} {
    auto& st = GetState();
    void* surface = nullptr;
    int w = 0, h = 0;
    bool is_portrait = false;
    {
        std::scoped_lock lock{st.info_mutex};
        surface = st.surface;
        w = st.surface_width;
        h = st.surface_height;
        is_portrait = st.surface_portrait;
    }
    SetSurface(surface, w, h, is_portrait);
}

EmuWindowApple::~EmuWindowApple() = default;

void EmuWindowApple::PollEvents() {
    NoteFrame();
}

bool EmuWindowApple::SetSurface(void* surface, int width_, int height_, bool is_portrait) {
    const bool changed = window_info.render_surface != surface || width != width_ ||
                         height != height_ || portrait != is_portrait;
    width = std::max(width_, 1);
    height = std::max(height_, 1);
    portrait = is_portrait;

    window_info.type = surface ? SurfaceType() : Frontend::WindowSystemType::Headless;
    window_info.render_surface = surface;
    window_info.render_surface_scale = 1.0f; // sizes are already in pixels

    RelayoutForCurrentSettings();
    return changed;
}

void EmuWindowApple::RelayoutForCurrentSettings() {
    auto& st = GetState();
    bool custom_active = false;
    uint16_t tx = 0, ty = 0, tw = 0, th = 0;
    uint16_t bx = 0, by = 0, bw = 0, bh = 0;
    {
        std::scoped_lock lock{st.info_mutex};
        custom_active = st.custom_layout_active;
        tx = st.custom_top_x;
        ty = st.custom_top_y;
        tw = st.custom_top_w;
        th = st.custom_top_h;
        bx = st.custom_bot_x;
        by = st.custom_bot_y;
        bw = st.custom_bot_w;
        bh = st.custom_bot_h;
    }

    if (custom_active && width > 0 && height > 0) {
        const u32 fw = static_cast<u32>(width);
        const u32 fh = static_cast<u32>(height);
        auto clamp_rect = [fw, fh](uint16_t x, uint16_t y, uint16_t w, uint16_t h) {
            const u32 left = std::min<u32>(x, fw);
            const u32 top = std::min<u32>(y, fh);
            const u32 right = std::min<u32>(left + w, fw);
            const u32 bottom = std::min<u32>(top + h, fh);
            return Common::Rectangle<u32>{left, top, right, bottom};
        };

        Layout::FramebufferLayout layout{};
        layout.width = fw;
        layout.height = fh;
        layout.top_screen_enabled = tw > 0 && th > 0;
        layout.bottom_screen_enabled = bw > 0 && bh > 0;
        layout.top_screen = clamp_rect(tx, ty, tw, th);
        layout.bottom_screen = clamp_rect(bx, by, bw, bh);
        layout.is_rotated = true;
        layout.additional_screen_enabled = false;
        layout.render_3d_mode = get3DMode();
        NotifyFramebufferLayoutChanged(layout);
        return;
    }

    UpdateCurrentFramebufferLayout(static_cast<unsigned>(width), static_cast<unsigned>(height),
                                   portrait);
}

std::unique_ptr<Frontend::GraphicsContext> EmuWindowApple::CreateSharedContext() const {
    return std::make_unique<GraphicsContextApple>(driver_library);
}

std::shared_ptr<Common::DynamicLibrary> EmuWindowApple::GetDriverLibrary() {
    return driver_library;
}

bool EmuWindowApple::OnTouchBegin(float x, float y) {
    return TouchPressed(static_cast<unsigned>(std::max(0.0f, std::round(x))),
                        static_cast<unsigned>(std::max(0.0f, std::round(y))));
}

void EmuWindowApple::OnTouchMove(float x, float y) {
    TouchMoved(static_cast<unsigned>(std::max(0.0f, std::round(x))),
               static_cast<unsigned>(std::max(0.0f, std::round(y))));
}

void EmuWindowApple::OnTouchEnd() {
    TouchReleased();
}

} // namespace AzIOS

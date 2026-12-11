// PIEMU headless melonDS 1.0 bridge. GPL-3.0-or-later.
#include "MelonDSCore.h"
#include "NDS.h"
#include "Args.h"
#include "Savestate.h"
#include <algorithm>
#include <array>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

namespace melonDS::Platform { void SetLocalDirectory(const std::string&); }
struct MelonDSCtx {
    std::string user_dir, rom_path, save_path;
    std::unique_ptr<melonDS::NDS> nds;
    std::array<uint32_t, 256 * 192> top{}, bottom{};
    static constexpr size_t AudioCapacity = 32768;
    std::array<int16_t, AudioCapacity * 2> audio{};
    size_t audio_read = 0, audio_count = 0;
    std::mutex audio_mutex;
    bool loaded = false;
};
namespace {
uint16_t le16(const uint8_t* p) { return p[0] | (uint16_t(p[1]) << 8); }
uint32_t le32(const uint8_t* p) { return le16(p) | (uint32_t(le16(p + 2)) << 16); }
std::vector<uint8_t> readFile(const char* path) {
    if (!path || !*path) return {};
    std::unique_ptr<FILE, decltype(&fclose)> f(fopen(path, "rb"), fclose);
    if (!f || fseeko(f.get(), 0, SEEK_END)) return {};
    auto len = ftello(f.get());
    if (len <= 0 || len > 0x40000000 || fseeko(f.get(), 0, SEEK_SET)) return {};
    std::vector<uint8_t> b(static_cast<size_t>(len));
    if (fread(b.data(), 1, b.size(), f.get()) != b.size()) return {};
    return b;
}
bool writeFile(const char* path, const void* bytes, size_t size) {
    if (!path || !*path) return false;
    std::string temp = std::string(path) + ".tmp";
    FILE* f = fopen(temp.c_str(), "wb");
    if (!f) return false;
    bool ok = fwrite(bytes, 1, size, f) == size;
    if (fflush(f)) ok = false;
    if (fclose(f)) ok = false;
    if (ok) ok = rename(temp.c_str(), path) == 0;
    if (!ok) remove(temp.c_str());
    return ok;
}
bool validROM(const std::vector<uint8_t>& b) {
    if (b.size() < 0x200) return false;
    for (size_t offset : {size_t(0x20), size_t(0x30)}) {
        uint32_t start = le32(&b[offset]), len = le32(&b[offset + 12]);
        if (!len || start < 0x200 || start > b.size() || len > b.size() - start) return false;
    }
    uint32_t arm9 = le32(b.data()+0x20);
    if (arm9 >= 0x4000 && arm9 < 0x8000 && b.size()-arm9 < 0x800) return false;
    if (b[0x12] & 2) for (size_t offset : {size_t(0x1C0), size_t(0x1D0)}) {
        uint32_t start = le32(&b[offset]), len = le32(&b[offset+12]);
        if (start > b.size() || len > b.size()-start) return false;
    }
    return true;
}
bool validState(const std::vector<uint8_t>& b) {
    // Upstream FindSection trusts section lengths; reject truncated or zero
    // lengths here before handing a user-selected file to the core.
    if (b.size() < 16 || memcmp(b.data(), "MELN", 4) || le32(b.data()+8) != b.size()) return false;
    size_t pos = 16;
    while (pos < b.size()) {
        if (b.size()-pos < 16) return false;
        uint32_t len = le32(b.data()+pos+4);
        if (len < 16 || len > b.size()-pos) return false;
        pos += len;
    }
    return pos == b.size();
}
void clearAudio(MelonDSCtx* c) {
    std::lock_guard<std::mutex> lock(c->audio_mutex);
    c->audio_read = c->audio_count = 0;
}
void copyVideo(MelonDSCtx* c) {
    // 1.0 GPU2D_Soft expands RGB6 to BGRA8 with B in bits 0..7.
    // Store channels explicitly so the C API always exposes RGBA bytes.
    for (int screen = 0; screen < 2; ++screen) {
        auto* src = c->nds->GPU.Framebuffer[c->nds->GPU.FrontBuffer][screen].get();
        auto* dst = reinterpret_cast<uint8_t*>((screen ? c->bottom : c->top).data());
        for (size_t i = 0; i < 256 * 192; ++i) {
            uint32_t pixel = src[i];
            dst[i*4] = (pixel >> 16) & 255; dst[i*4+1] = (pixel >> 8) & 255;
            dst[i*4+2] = pixel & 255; dst[i*4+3] = 255;
        }
    }
}
void boot(MelonDSCtx* c) {
    melonDS::Platform::SetLocalDirectory(c->user_dir);
    c->nds->Reset();
    c->nds->SetupDirectBoot(c->rom_path);
    time_t now = time(nullptr); struct tm t{};
    if (localtime_r(&now, &t)) c->nds->RTC.SetDateTime(t.tm_year+1900, t.tm_mon+1, t.tm_mday, t.tm_hour, t.tm_min, t.tm_sec);
    c->nds->SetKeyMask(0xFFF);
    c->nds->Start();
    clearAudio(c);
    copyVideo(c);
}
}
// Called synchronously by Platform::WriteNDSSave with the owning NDS UserData.
void piemu_melonds_write_save(const unsigned char* p, unsigned n, void* userdata) {
    auto* c = static_cast<MelonDSCtx*>(userdata);
    if (!c || c->save_path.empty() || !p || !n) return;
    try { if (!writeFile(c->save_path.c_str(), p, n)) fprintf(stderr, "melonDS: save flush failed\n"); } catch (...) {}
}
extern "C" {
MelonDSCtx* nds_create(const char* dir) {
    try {
        auto c = std::make_unique<MelonDSCtx>();
        c->user_dir = dir ? dir : "";
        melonDS::Platform::SetLocalDirectory(c->user_dir);
        melonDS::NDSArgs args; args.JIT = std::nullopt; args.GDB = std::nullopt;
        c->nds = std::make_unique<melonDS::NDS>(std::move(args), c.get());
        c->top.fill(0xFF000000); c->bottom.fill(0xFF000000);
        return c.release();
    } catch (...) { return nullptr; }
}
void nds_destroy(MelonDSCtx* c) { if (c) { nds_unload(c); delete c; } }
bool nds_load_rom(MelonDSCtx* c, const char* path, const char* save) {
    if (!c) return false;
    try {
        auto rom = readFile(path);
        if (!validROM(rom)) return false;
        // Upstream copies its full 4 KiB header even for tiny homebrew ROMs.
        if (rom.size() < 4096) rom.resize(4096);
        auto cart = melonDS::NDSCart::ParseROM(rom.data(), uint32_t(rom.size()), c);
        if (!cart) return false;
        auto savedata = readFile(save);
        if (!savedata.empty()) cart->SetSaveMemory(savedata.data(), uint32_t(savedata.size()));
        nds_unload(c);
        c->rom_path = path; c->save_path = save ? save : "";
        c->nds->SetNDSCart(std::move(cart));
        boot(c); c->loaded = true;
        return true;
    } catch (...) { nds_unload(c); return false; }
}
void nds_flush_save(MelonDSCtx* c) { if (c && c->loaded) piemu_melonds_write_save(c->nds->GetNDSSave(), c->nds->GetNDSSaveLength(), c); }
void nds_unload(MelonDSCtx* c) {
    if (!c) return;
    nds_flush_save(c); c->nds->Stop(); c->loaded = false;
    c->nds->EjectCart(); c->rom_path.clear(); c->save_path.clear(); clearAudio(c);
    c->top.fill(0xFF000000); c->bottom.fill(0xFF000000);
}
void nds_reset(MelonDSCtx* c) { if (c && c->loaded) { nds_flush_save(c); try { boot(c); } catch (...) { nds_unload(c); } } }
void nds_run_frame(MelonDSCtx* c) {
    if (!c || !c->loaded) return;
    c->nds->RunFrame(); copyVideo(c);
    int16_t samples[2048]; int frames;
    while ((frames = c->nds->SPU.ReadOutput(samples, 1024)) > 0) {
        std::lock_guard<std::mutex> lock(c->audio_mutex);
        for (int i = 0; i < frames; ++i) {
            if (c->audio_count == c->AudioCapacity) { c->audio_read = (c->audio_read + 1) % c->AudioCapacity; --c->audio_count; }
            size_t pos = (c->audio_read + c->audio_count++) % c->AudioCapacity;
            c->audio[pos*2] = samples[i*2]; c->audio[pos*2+1] = samples[i*2+1];
        }
    }
}
const uint32_t* nds_get_top_rgba(MelonDSCtx* c, int32_t* w, int32_t* h) { if (w) *w = c ? 256 : 0; if (h) *h = c ? 192 : 0; return c ? c->top.data() : nullptr; }
const uint32_t* nds_get_bottom_rgba(MelonDSCtx* c, int32_t* w, int32_t* h) { if (w) *w = c ? 256 : 0; if (h) *h = c ? 192 : 0; return c ? c->bottom.data() : nullptr; }
// Conventional DS frontend playback rate; output is native stereo PCM.
int32_t nds_get_sample_rate(MelonDSCtx*) { return 32768; }
size_t nds_pop_audio_samples(MelonDSCtx* c, int16_t* out, size_t max) {
    if (!c || !out) return 0;
    std::lock_guard<std::mutex> lock(c->audio_mutex);
    size_t count = std::min(max, c->audio_count);
    for (size_t i = 0; i < count; ++i) { size_t p = (c->audio_read + i) % c->AudioCapacity; out[i*2] = c->audio[p*2]; out[i*2+1] = c->audio[p*2+1]; }
    c->audio_read = (c->audio_read + count) % c->AudioCapacity; c->audio_count -= count;
    return count;
}
void nds_set_keys(MelonDSCtx* c, uint32_t keys) { if (c) c->nds->SetKeyMask((~keys) & 0xFFF); }
void nds_touch_screen(MelonDSCtx* c, int32_t x, int32_t y) { if (c) c->nds->TouchScreen(std::clamp(x, 0, 255), std::clamp(y, 0, 191)); }
void nds_release_screen(MelonDSCtx* c) { if (c) c->nds->ReleaseScreen(); }
bool nds_save_state_file(MelonDSCtx* c, const char* path) {
    if (!c || !c->loaded) return false;
    try { melonDS::Savestate s; bool ok = c->nds->DoSavestate(&s); s.Finish(); return ok && !s.Error && writeFile(path, s.Buffer(), s.Length()); } catch (...) { return false; }
}
bool nds_load_state_file(MelonDSCtx* c, const char* path) {
    if (!c || !c->loaded) return false;
    try {
        auto b = readFile(path); if (!validState(b)) return false;
        melonDS::Savestate backup; if (!c->nds->DoSavestate(&backup)) return false; backup.Finish();
        melonDS::Savestate s(b.data(), uint32_t(b.size()), false);
        if (s.Error || !c->nds->DoSavestate(&s) || s.Error) {
            melonDS::Savestate restore(backup.Buffer(), backup.Length(), false); c->nds->DoSavestate(&restore); return false;
        }
        c->nds->SPU.DrainOutput(); clearAudio(c); copyVideo(c); return true;
    } catch (...) { return false; }
}
bool nds_probe_rom(const char* path, NDSRomInfo* out) {
    if (!out) return false;
    *out = {};
    try {
        auto b = readFile(path); if (!validROM(b)) return false;
        memcpy(out->title, b.data(), 12); memcpy(out->game_code, b.data()+12, 4);
        uint32_t banner = le32(b.data()+0x68);
        if (!banner || banner > b.size() || b.size()-banner < 0x840) return true;
        const uint8_t* p = b.data()+banner;
        // Prefer English, falling back to Japanese for banners without English.
        const uint8_t* title = p + (le16(p+0x340) ? 0x340 : 0x240);
        std::string utf8;
        for (size_t i = 0; i < 128; ++i) {
            uint32_t cp = le16(title+i*2); if (!cp) break;
            if (cp >= 0xD800 && cp <= 0xDBFF && i+1 < 128) {
                uint16_t lo = le16(title+(i+1)*2);
                if (lo >= 0xDC00 && lo <= 0xDFFF) { cp = 0x10000 + ((cp-0xD800)<<10) + lo-0xDC00; ++i; } else cp = 0xFFFD;
            } else if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;
            std::string bytes;
            if (cp < 0x80) bytes += char(cp);
            else if (cp < 0x800) { bytes += char(0xC0 | (cp>>6)); bytes += char(0x80 | (cp&63)); }
            else if (cp < 0x10000) { bytes += char(0xE0 | (cp>>12)); bytes += char(0x80 | ((cp>>6)&63)); bytes += char(0x80 | (cp&63)); }
            else { bytes += char(0xF0 | (cp>>18)); bytes += char(0x80 | ((cp>>12)&63)); bytes += char(0x80 | ((cp>>6)&63)); bytes += char(0x80 | (cp&63)); }
            if (utf8.size()+bytes.size() > 127) break;
            utf8 += bytes;
        }
        if (!utf8.empty()) { memset(out->title, 0, sizeof(out->title)); memcpy(out->title, utf8.data(), utf8.size()); }
        for (int y = 0; y < 32; ++y) for (int x = 0; x < 32; ++x) {
            int index = ((y/8)*4+x/8)*32 + (y%8)*4 + (x%8)/2;
            int color = (p[0x20+index] >> ((x&1)*4)) & 15;
            uint16_t rgb = le16(p+0x220+color*2);
            auto* dst = out->icon_rgba+(y*32+x)*4;
            for (int channel = 0; channel < 3; ++channel) { int v = (rgb>>(channel*5))&31; dst[channel] = (v<<3)|(v>>2); }
            dst[3] = color ? 255 : 0;
        }
        out->has_icon = true; return true;
    } catch (...) { *out = {}; return false; }
}
const char* nds_core_version(void) { return "melonDS 1.0 (e099cfdc5a38141135e9d5747bebae8f640978c4; interpreter)"; }
}

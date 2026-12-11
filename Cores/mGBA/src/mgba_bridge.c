/* SPDX-License-Identifier: MPL-2.0 */
#include "MGBACore.h"
#include <mgba/flags.h>
#include <mgba/core/core.h>
#include <mgba/core/blip_buf.h>
#include <mgba/core/serialize.h>
#include <mgba/core/version.h>
#include <mgba/internal/defines.h>
#include <mgba/internal/gba/gba.h>
#include <mgba/internal/gb/gb.h>
#include <mgba-util/vfs.h>
#include <pthread.h>

#ifdef COLOR_16_BIT
#error "PIEMU requires the default 32-bit mGBA renderer"
#endif

enum { AUDIO_RATE = 48000, AUDIO_HEADROOM = 8192, VIDEO_PIXELS = 256 * 224 };
struct MGBACtx {
    struct mAVStream stream; /* First member: callback stream is the context. */
    struct mCore* core;
    struct VFile* save; /* Owned and closed by mGBA. */
    pthread_mutex_t core_lock;
    pthread_mutex_t audio_lock;
    color_t pixels[VIDEO_PIXELS];
    uint32_t rgba[VIDEO_PIXELS];
    unsigned width, height;
    int16_t* audio;
    size_t capacity, head, count;
};

/* Called with audio_lock held. Reserve before emulating so allocation failure
 * leaves queued audio intact and does not advance/drop an emulated frame. */
static bool reserve_audio(MGBACtx* ctx) {
    if (ctx->capacity - ctx->count >= AUDIO_HEADROOM) return true;
    if (ctx->capacity > SIZE_MAX / (4 * sizeof(int16_t))) return false;
    size_t capacity = ctx->capacity ? ctx->capacity * 2 : AUDIO_HEADROOM;
    int16_t* next = malloc(capacity * 2 * sizeof(*next));
    if (!next) return false;
    for (size_t i = 0; i < ctx->count; ++i) {
        size_t old = (ctx->head + i) % ctx->capacity;
        next[i * 2] = ctx->audio[old * 2];
        next[i * 2 + 1] = ctx->audio[old * 2 + 1];
    }
    free(ctx->audio);
    ctx->audio = next;
    ctx->capacity = capacity;
    ctx->head = 0;
    return true;
}

static void collect_audio(struct mAVStream* stream, struct blip_t* left, struct blip_t* right) {
    MGBACtx* ctx = (MGBACtx*) stream;
    int available = blip_samples_avail(left);
    int other = blip_samples_avail(right);
    if (other < available) available = other;
    while (available > 0) {
        size_t tail = (ctx->head + ctx->count) % ctx->capacity;
        size_t n = ctx->capacity - tail;
        if (n > (size_t) available) n = (size_t) available;
        /* 8192 reserved frames exceed a 48 kHz GBA/GB frame plus blip residue. */
        assert(n <= ctx->capacity - ctx->count);
        blip_read_samples(left, &ctx->audio[tail * 2], (int) n, 1);
        blip_read_samples(right, &ctx->audio[tail * 2 + 1], (int) n, 1);
        ctx->count += n;
        available -= (int) n;
    }
}

static void configure_audio(MGBACtx* ctx) {
    for (int i = 0; i < 2; ++i) {
        struct blip_t* channel = ctx->core->getAudioChannel(ctx->core, i);
        blip_clear(channel);
        blip_set_rates(channel, ctx->core->frequency(ctx->core), AUDIO_RATE);
    }
    ctx->head = ctx->count = 0;
}

static void convert_video(MGBACtx* ctx) {
    ctx->core->desiredVideoDimensions(ctx->core, &ctx->width, &ctx->height);
    assert(ctx->width * ctx->height <= VIDEO_PIXELS);
    /* mGBA's default color_t is 0x00BBGGRR. Write bytes explicitly so the
     * public contract does not depend on host uint32_t endianness. */
    uint8_t* bytes = (uint8_t*) ctx->rgba;
    for (size_t i = 0; i < ctx->width * ctx->height; ++i) {
        uint32_t c = ctx->pixels[i];
        bytes[4 * i] = (uint8_t) c;
        bytes[4 * i + 1] = (uint8_t) (c >> 8);
        bytes[4 * i + 2] = (uint8_t) (c >> 16);
        bytes[4 * i + 3] = 255;
    }
}

static void flush_locked(MGBACtx* ctx) {
    if (!ctx->core || !ctx->save) return;
    /* Force the native cleaner, including RTC trailers and masked-save
     * writeback, without waiting another 15 emulated frames. */
    uint32_t frame = ctx->core->frameCounter(ctx->core);
    if (ctx->core->platform(ctx->core) == mPLATFORM_GBA) {
        struct GBA* gba = ctx->core->board;
        gba->memory.savedata.dirty = mSAVEDATA_DIRT_SEEN;
        gba->memory.savedata.dirtAge = frame - mSAVEDATA_CLEANUP_THRESHOLD - 1;
        GBASavedataClean(&gba->memory.savedata, frame);
    } else {
        struct GB* gb = ctx->core->board;
        gb->sramDirty = mSAVEDATA_DIRT_SEEN;
        gb->sramDirtAge = frame - mSAVEDATA_CLEANUP_THRESHOLD - 1;
        GBSramClean(gb, frame);
    }
    ctx->save->sync(ctx->save, NULL, 0);
}

static void unload_locked(MGBACtx* ctx) {
    if (ctx->core) {
        flush_locked(ctx);
        ctx->core->setAVStream(ctx->core, NULL);
        ctx->core->unloadROM(ctx->core);
        mCoreConfigDeinit(&ctx->core->config);
        ctx->core->deinit(ctx->core); /* Also frees the core itself. */
    }
    ctx->core = NULL;
    ctx->save = NULL;
    ctx->width = ctx->height = 0;
    pthread_mutex_lock(&ctx->audio_lock);
    ctx->head = ctx->count = 0;
    pthread_mutex_unlock(&ctx->audio_lock);
}

MGBACtx* mgba_create(void) {
    MGBACtx* ctx = calloc(1, sizeof(*ctx));
    if (!ctx) return NULL;
    if (pthread_mutex_init(&ctx->core_lock, NULL)) { free(ctx); return NULL; }
    if (pthread_mutex_init(&ctx->audio_lock, NULL)) {
        pthread_mutex_destroy(&ctx->core_lock); free(ctx); return NULL;
    }
    ctx->stream.postAudioBuffer = collect_audio;
    return ctx;
}

void mgba_unload(MGBACtx* ctx) {
    if (!ctx) return;
    pthread_mutex_lock(&ctx->core_lock);
    unload_locked(ctx);
    pthread_mutex_unlock(&ctx->core_lock);
}

void mgba_destroy(MGBACtx* ctx) {
    if (!ctx) return;
    mgba_unload(ctx);
    pthread_mutex_destroy(&ctx->core_lock);
    pthread_mutex_destroy(&ctx->audio_lock);
    free(ctx->audio);
    free(ctx);
}

bool mgba_load_rom(MGBACtx* ctx, const char* rom_path, const char* save_path) {
    if (!ctx || !rom_path) return false;
    pthread_mutex_lock(&ctx->core_lock);
    unload_locked(ctx);
    bool ok = false;
    ctx->core = mCoreFind(rom_path);
    if (!ctx->core) goto done;
    if (!ctx->core->init(ctx->core)) {
        free(ctx->core); ctx->core = NULL; goto done;
    }
    mCoreInitConfig(ctx->core, NULL);
    ctx->core->opts.useBios = false;
    ctx->core->opts.skipBios = true;
    ctx->core->opts.sampleRate = AUDIO_RATE;
    ctx->core->opts.audioBuffers = 1024;
    mCoreConfigSetDefaultIntValue(&ctx->core->config, "useBios", 0);
    mCoreConfigSetDefaultIntValue(&ctx->core->config, "skipBios", 1);
    mCoreConfigSetDefaultIntValue(&ctx->core->config, "sgb.borders", 0);
    mCoreLoadConfig(ctx->core);
    ctx->core->setVideoBuffer(ctx->core, ctx->pixels,
        ctx->core->platform(ctx->core) == mPLATFORM_GBA ? 240 : 160);
    ctx->core->setAudioBufferSize(ctx->core, 1024);
    if (!mCoreLoadFile(ctx->core, rom_path)) goto fail;
    char* default_save = NULL;
    if (!save_path || !*save_path) {
        default_save = malloc(strlen(rom_path) + 5);
        if (!default_save) goto fail;
        strcpy(default_save, rom_path);
        char* slash = strrchr(default_save, '/');
        char* dot = strrchr(default_save, '.');
        if (dot && (!slash || dot > slash)) *dot = '\0';
        strcat(default_save, ".sav");
        save_path = default_save;
    }
    struct VFile* save = VFileOpen(save_path, O_CREAT | O_RDWR);
    free(default_save);
    if (!save) goto fail;
    /* Both pinned cores take ownership of this VFile in loadSave. */
    if (!ctx->core->loadSave(ctx->core, save)) goto fail;
    ctx->save = save;
    ctx->core->reset(ctx->core);
    pthread_mutex_lock(&ctx->audio_lock);
    configure_audio(ctx);
    pthread_mutex_unlock(&ctx->audio_lock);
    ctx->core->setAVStream(ctx->core, &ctx->stream);
    memset(ctx->pixels, 0, sizeof(ctx->pixels));
    convert_video(ctx);
    ok = true;
    goto done;
fail:
    unload_locked(ctx);
done:
    pthread_mutex_unlock(&ctx->core_lock);
    return ok;
}

void mgba_reset(MGBACtx* ctx) {
    if (!ctx) return;
    pthread_mutex_lock(&ctx->core_lock);
    if (ctx->core) {
        pthread_mutex_lock(&ctx->audio_lock);
        flush_locked(ctx);
        ctx->core->reset(ctx->core);
        configure_audio(ctx);
        pthread_mutex_unlock(&ctx->audio_lock);
        memset(ctx->pixels, 0, sizeof(ctx->pixels));
        convert_video(ctx);
    }
    pthread_mutex_unlock(&ctx->core_lock);
}

void mgba_run_frame(MGBACtx* ctx) {
    if (!ctx) return;
    pthread_mutex_lock(&ctx->core_lock);
    if (ctx->core) {
        pthread_mutex_lock(&ctx->audio_lock);
        if (reserve_audio(ctx)) {
            ctx->core->runFrame(ctx->core);
            collect_audio(&ctx->stream, ctx->core->getAudioChannel(ctx->core, 0),
                          ctx->core->getAudioChannel(ctx->core, 1));
            convert_video(ctx);
        }
        pthread_mutex_unlock(&ctx->audio_lock);
    }
    pthread_mutex_unlock(&ctx->core_lock);
}

const uint32_t* mgba_get_video_rgba(MGBACtx* ctx, int32_t* width, int32_t* height) {
    if (width) *width = 0;
    if (height) *height = 0;
    if (!ctx) return NULL;
    pthread_mutex_lock(&ctx->core_lock);
    const uint32_t* pixels = ctx->core ? ctx->rgba : NULL;
    if (width) *width = (int32_t) ctx->width;
    if (height) *height = (int32_t) ctx->height;
    pthread_mutex_unlock(&ctx->core_lock);
    return pixels;
}

int32_t mgba_get_sample_rate(MGBACtx* ctx) { return ctx ? AUDIO_RATE : 0; }

size_t mgba_pop_audio_samples(MGBACtx* ctx, int16_t* out, size_t max_frames) {
    if (!ctx || !out) return 0;
    pthread_mutex_lock(&ctx->audio_lock);
    size_t count = ctx->count < max_frames ? ctx->count : max_frames;
    for (size_t i = 0; i < count; ++i) {
        size_t pos = (ctx->head + i) % ctx->capacity;
        out[i * 2] = ctx->audio[pos * 2];
        out[i * 2 + 1] = ctx->audio[pos * 2 + 1];
    }
    if (count) ctx->head = (ctx->head + count) % ctx->capacity;
    ctx->count -= count;
    pthread_mutex_unlock(&ctx->audio_lock);
    return count;
}

void mgba_set_keys(MGBACtx* ctx, uint32_t mask) {
    if (!ctx) return;
    pthread_mutex_lock(&ctx->core_lock);
    if (ctx->core) ctx->core->setKeys(ctx->core, mask & 0x3FF);
    pthread_mutex_unlock(&ctx->core_lock);
}

static bool state_file(MGBACtx* ctx, const char* path, bool save) {
    if (!ctx || !path) return false;
    pthread_mutex_lock(&ctx->core_lock);
    bool ok = false;
    if (ctx->core) {
        struct VFile* vf = VFileOpen(path, save ? O_CREAT | O_TRUNC | O_RDWR : O_RDONLY);
        if (vf) {
            pthread_mutex_lock(&ctx->audio_lock);
            int flags = SAVESTATE_SAVEDATA | SAVESTATE_RTC;
            ok = save ? mCoreSaveStateNamed(ctx->core, vf, flags)
                      : mCoreLoadStateNamed(ctx->core, vf, flags);
            if (ok && !save) { configure_audio(ctx); convert_video(ctx); }
            pthread_mutex_unlock(&ctx->audio_lock);
            if (save && ok) ok = vf->sync(vf, NULL, 0);
            if (!vf->close(vf)) ok = false;
        }
    }
    pthread_mutex_unlock(&ctx->core_lock);
    return ok;
}

bool mgba_save_state_file(MGBACtx* ctx, const char* path) { return state_file(ctx, path, true); }
bool mgba_load_state_file(MGBACtx* ctx, const char* path) { return state_file(ctx, path, false); }
void mgba_flush_save(MGBACtx* ctx) {
    if (!ctx) return;
    pthread_mutex_lock(&ctx->core_lock);
    flush_locked(ctx);
    pthread_mutex_unlock(&ctx->core_lock);
}

bool mgba_probe_rom(const char* path, MGBARomInfo* info) {
    if (!info) return false;
    memset(info, 0, sizeof(*info));
    if (!path) return false;
    MGBACtx* ctx = mgba_create();
    if (!ctx) return false;
    /* Probe is read-only: do not create/open a battery save. */
    ctx->core = mCoreFind(path);
    bool ok = false;
    if (ctx->core) {
        if (ctx->core->init(ctx->core)) {
            mCoreInitConfig(ctx->core, NULL);
            if (mCoreLoadFile(ctx->core, path)) {
                info->system = MGBA_SYS_GBA;
                if (ctx->core->platform(ctx->core) == mPLATFORM_GB) {
                    uint8_t cgb = (uint8_t) ctx->core->rawRead8(ctx->core, 0x143, 0);
                    info->system = (cgb & 0x80) ? MGBA_SYS_GBC : MGBA_SYS_GB;
                }
                ctx->core->getGameTitle(ctx->core, info->title);
                ctx->core->getGameCode(ctx->core, info->code);
                info->title[sizeof(info->title) - 1] = 0;
                info->code[sizeof(info->code) - 1] = 0;
                ok = true;
            }
        } else { free(ctx->core); ctx->core = NULL; }
    }
    mgba_destroy(ctx);
    return ok;
}

const char* mgba_core_version(void) { return projectVersion; }

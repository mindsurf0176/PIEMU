/* PIEMU melonDS bridge. GPL-3.0-or-later. */
#ifndef PIEMU_MELONDS_CORE_H
#define PIEMU_MELONDS_CORE_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct MelonDSCtx MelonDSCtx;
enum {
    NDS_KEY_A = 1 << 0, NDS_KEY_B = 1 << 1,
    NDS_KEY_SELECT = 1 << 2, NDS_KEY_START = 1 << 3,
    NDS_KEY_RIGHT = 1 << 4, NDS_KEY_LEFT = 1 << 5,
    NDS_KEY_UP = 1 << 6, NDS_KEY_DOWN = 1 << 7,
    NDS_KEY_R = 1 << 8, NDS_KEY_L = 1 << 9,
    NDS_KEY_X = 1 << 10, NDS_KEY_Y = 1 << 11
};
typedef struct {
    char title[128];
    char game_code[8];
    bool has_icon;
    uint8_t icon_rgba[32 * 32 * 4];
} NDSRomInfo;
/* Serialize calls on a context. Frame pointers remain valid until destruction.
 * Audio counts are stereo frames; the consumer may pop audio on another thread. */
MelonDSCtx* nds_create(const char* user_dir);
void nds_destroy(MelonDSCtx* ctx);
bool nds_load_rom(MelonDSCtx* ctx, const char* rom_path, const char* save_path);
void nds_unload(MelonDSCtx* ctx);
void nds_reset(MelonDSCtx* ctx);
void nds_run_frame(MelonDSCtx* ctx);
/* 256 x 192 pixels, byte order [R,G,B,A], opaque alpha. */
const uint32_t* nds_get_top_rgba(MelonDSCtx* ctx, int32_t* out_width, int32_t* out_height);
const uint32_t* nds_get_bottom_rgba(MelonDSCtx* ctx, int32_t* out_width, int32_t* out_height);
int32_t nds_get_sample_rate(MelonDSCtx* ctx);
size_t nds_pop_audio_samples(MelonDSCtx* ctx, int16_t* out_interleaved_stereo, size_t max_frames);
void nds_set_keys(MelonDSCtx* ctx, uint32_t key_mask);
void nds_touch_screen(MelonDSCtx* ctx, int32_t x, int32_t y);
void nds_release_screen(MelonDSCtx* ctx);
bool nds_save_state_file(MelonDSCtx* ctx, const char* state_path);
bool nds_load_state_file(MelonDSCtx* ctx, const char* state_path);
void nds_flush_save(MelonDSCtx* ctx);
bool nds_probe_rom(const char* rom_path, NDSRomInfo* out_info);
const char* nds_core_version(void);
#ifdef __cplusplus
}
#endif
#endif

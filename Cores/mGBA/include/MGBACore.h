#ifndef PIEMU_MGBA_CORE_H
#define PIEMU_MGBA_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct MGBACtx MGBACtx;
typedef enum { MGBA_SYS_UNKNOWN = 0, MGBA_SYS_GBA = 1, MGBA_SYS_GBC = 2, MGBA_SYS_GB = 3 } MGBASystemKind;
enum {
    MGBA_KEY_A = 1u << 0, MGBA_KEY_B = 1u << 1,
    MGBA_KEY_SELECT = 1u << 2, MGBA_KEY_START = 1u << 3,
    MGBA_KEY_RIGHT = 1u << 4, MGBA_KEY_LEFT = 1u << 5,
    MGBA_KEY_UP = 1u << 6, MGBA_KEY_DOWN = 1u << 7,
    MGBA_KEY_R = 1u << 8, MGBA_KEY_L = 1u << 9
};
typedef struct { MGBASystemKind system; char title[64]; char code[16]; } MGBARomInfo;

/* Core operations are serialized. Audio may be consumed on another thread.
 * Destroy only after all callers have stopped; video is borrowed until the
 * next run/reset/load/unload and must not be read concurrently with those. */
MGBACtx* mgba_create(void);
void mgba_destroy(MGBACtx* ctx);
/* NULL/empty save_path uses a sibling .sav file. No BIOS is required. */
bool mgba_load_rom(MGBACtx* ctx, const char* rom_path, const char* save_path);
void mgba_unload(MGBACtx* ctx);
void mgba_reset(MGBACtx* ctx);
void mgba_run_frame(MGBACtx* ctx);
/* RGBA8888 bytes [R,G,B,255], including on little-endian arm64. */
const uint32_t* mgba_get_video_rgba(MGBACtx* ctx, int32_t* out_width, int32_t* out_height);
int32_t mgba_get_sample_rate(MGBACtx* ctx);
/* Counts stereo frames (two int16_t samples per frame), not individual samples. */
size_t mgba_pop_audio_samples(MGBACtx* ctx, int16_t* out_interleaved_stereo, size_t max_frames);
void mgba_set_keys(MGBACtx* ctx, uint32_t key_mask);
bool mgba_save_state_file(MGBACtx* ctx, const char* state_path);
bool mgba_load_state_file(MGBACtx* ctx, const char* state_path);
void mgba_flush_save(MGBACtx* ctx);
bool mgba_probe_rom(const char* rom_path, MGBARomInfo* out_info);
const char* mgba_core_version(void);

#ifdef __cplusplus
}
#endif
#endif

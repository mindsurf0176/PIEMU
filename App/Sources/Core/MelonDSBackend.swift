import Foundation
import MelonDSCore

/// Swift adapter bridging PIEMU's HandheldCoreBackend protocol to the melonDS 1.0 C++ core (NDS).
final class MelonDSBackend: HandheldCoreBackend {
    let system: GameSystem = .nds
    private var ctx: OpaquePointer?

    init?(userDirectory: URL) {
        let created: OpaquePointer? = userDirectory.path.withCString { nds_create($0) }
        guard let created else { return nil }
        self.ctx = created
    }

    deinit {
        if let ctx {
            nds_unload(ctx)
            nds_destroy(ctx)
        }
    }

    func loadROM(at romURL: URL, saveURL: URL) -> Bool {
        guard let ctx else { return false }
        return romURL.path.withCString { romPath in
            saveURL.path.withCString { savePath in
                nds_load_rom(ctx, romPath, savePath)
            }
        }
    }

    func unload() {
        guard let ctx else { return }
        nds_unload(ctx)
    }

    func reset() {
        guard let ctx else { return }
        nds_reset(ctx)
    }

    func runFrame() {
        guard let ctx else { return }
        nds_run_frame(ctx)
    }

    func copyTopScreenRGBA() -> (width: Int, height: Int, data: Data)? {
        guard let ctx else { return nil }
        var w: Int32 = 0
        var h: Int32 = 0
        guard let ptr = nds_get_top_rgba(ctx, &w, &h), w > 0, h > 0 else { return nil }
        return (Int(w), Int(h), Data(bytes: ptr, count: Int(w) * Int(h) * 4))
    }

    func copyBottomScreenRGBA() -> (width: Int, height: Int, data: Data)? {
        guard let ctx else { return nil }
        var w: Int32 = 0
        var h: Int32 = 0
        guard let ptr = nds_get_bottom_rgba(ctx, &w, &h), w > 0, h > 0 else { return nil }
        return (Int(w), Int(h), Data(bytes: ptr, count: Int(w) * Int(h) * 4))
    }

    var sampleRate: Int {
        guard let ctx else { return 32768 }
        let r = Int(nds_get_sample_rate(ctx))
        return r > 0 ? r : 32768
    }

    func popAudioSamples(into buffer: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        guard let ctx, maxFrames > 0 else { return 0 }
        return nds_pop_audio_samples(ctx, buffer, maxFrames)
    }

    func setKeys(_ mask: UInt32) {
        guard let ctx else { return }
        nds_set_keys(ctx, mask)
    }

    func setTouch(x: Int, y: Int) {
        guard let ctx else { return }
        nds_touch_screen(ctx, Int32(x), Int32(y))
    }

    func releaseTouch() {
        guard let ctx else { return }
        nds_release_screen(ctx)
    }

    func saveState(to url: URL) -> Bool {
        guard let ctx else { return false }
        return url.path.withCString { nds_save_state_file(ctx, $0) }
    }

    func loadState(from url: URL) -> Bool {
        guard let ctx else { return false }
        return url.path.withCString { nds_load_state_file(ctx, $0) }
    }

    func flushSave() {
        guard let ctx else { return }
        nds_flush_save(ctx)
    }
}

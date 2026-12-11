import Foundation
import MGBACore

/// Swift adapter bridging PIEMU's HandheldCoreBackend protocol to the mGBA 0.10.5 C core (GBA/GBC/GB).
final class MGBABackend: HandheldCoreBackend {
    let system: GameSystem
    private var ctx: OpaquePointer?

    init?(system: GameSystem) {
        guard system == .gba || system == .gbc || system == .gb else { return nil }
        guard let created = mgba_create() else { return nil }
        self.system = system
        self.ctx = created
    }

    deinit {
        if let ctx {
            mgba_unload(ctx)
            mgba_destroy(ctx)
        }
    }

    func loadROM(at romURL: URL, saveURL: URL) -> Bool {
        guard let ctx else { return false }
        return romURL.path.withCString { romPath in
            saveURL.path.withCString { savePath in
                mgba_load_rom(ctx, romPath, savePath)
            }
        }
    }

    func unload() {
        guard let ctx else { return }
        mgba_unload(ctx)
    }

    func reset() {
        guard let ctx else { return }
        mgba_reset(ctx)
    }

    func runFrame() {
        guard let ctx else { return }
        mgba_run_frame(ctx)
    }

    func copyTopScreenRGBA() -> (width: Int, height: Int, data: Data)? {
        guard let ctx else { return nil }
        var w: Int32 = 0
        var h: Int32 = 0
        guard let ptr = mgba_get_video_rgba(ctx, &w, &h), w > 0, h > 0 else { return nil }
        let byteCount = Int(w) * Int(h) * 4
        return (Int(w), Int(h), Data(bytes: ptr, count: byteCount))
    }

    func copyBottomScreenRGBA() -> (width: Int, height: Int, data: Data)? {
        nil
    }

    var sampleRate: Int {
        guard let ctx else { return 48000 }
        let r = Int(mgba_get_sample_rate(ctx))
        return r > 0 ? r : 48000
    }

    func popAudioSamples(into buffer: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int {
        guard let ctx, maxFrames > 0 else { return 0 }
        return mgba_pop_audio_samples(ctx, buffer, maxFrames)
    }

    func setKeys(_ mask: UInt32) {
        guard let ctx else { return }
        mgba_set_keys(ctx, mask)
    }

    func setTouch(x: Int, y: Int) {}
    func releaseTouch() {}

    func saveState(to url: URL) -> Bool {
        guard let ctx else { return false }
        return url.path.withCString { mgba_save_state_file(ctx, $0) }
    }

    func loadState(from url: URL) -> Bool {
        guard let ctx else { return false }
        return url.path.withCString { mgba_load_state_file(ctx, $0) }
    }

    func flushSave() {
        guard let ctx else { return }
        mgba_flush_save(ctx)
    }
}

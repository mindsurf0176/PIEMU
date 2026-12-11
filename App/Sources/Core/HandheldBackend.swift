import Foundation

struct HandheldKey: OptionSet {
    let rawValue: UInt32
    static let a = Self(rawValue: 1 << 0), b = Self(rawValue: 1 << 1)
    static let select = Self(rawValue: 1 << 2), start = Self(rawValue: 1 << 3)
    static let right = Self(rawValue: 1 << 4), left = Self(rawValue: 1 << 5)
    static let up = Self(rawValue: 1 << 6), down = Self(rawValue: 1 << 7)
    static let r = Self(rawValue: 1 << 8), l = Self(rawValue: 1 << 9)
    static let x = Self(rawValue: 1 << 10), y = Self(rawValue: 1 << 11)
}

/// Every method is serialized on the session's emulation thread, including teardown.
/// Audio is interleaved signed 16-bit stereo; counts are stereo frames, not samples.
protocol HandheldCoreBackend: AnyObject {
    var system: GameSystem { get }
    func loadROM(at romURL: URL, saveURL: URL) -> Bool
    func unload()
    func reset()
    func runFrame()
    func copyTopScreenRGBA() -> (width: Int, height: Int, data: Data)?
    func copyBottomScreenRGBA() -> (width: Int, height: Int, data: Data)?
    var sampleRate: Int { get }
    func popAudioSamples(into buffer: UnsafeMutablePointer<Int16>, maxFrames: Int) -> Int
    func setKeys(_ mask: UInt32)
    func setTouch(x: Int, y: Int)
    func releaseTouch()
    func saveState(to url: URL) -> Bool
    func loadState(from url: URL) -> Bool
    func flushSave()
}

enum HandheldBackendRegistry {
    static var makeMGBABackend: ((GameSystem) -> HandheldCoreBackend?)?
    /// Receives the shared Core user directory (BIOS and firmware live below it).
    static var makeMelonDSBackend: ((URL) -> HandheldCoreBackend?)?
}

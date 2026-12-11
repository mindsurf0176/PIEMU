import Foundation
import CoreGraphics
#if canImport(UIKit)
import UIKit
#endif

enum GameSystem: String, CaseIterable, Identifiable, Codable {
    case n3ds = "3ds", nds = "nds", gba = "gba", gbc = "gbc", gb = "gb"
    var id: String { rawValue }
    var displayName: String {
        switch self { case .n3ds: return "3DS"; case .nds: return "DS"; case .gba: return "GBA"; case .gbc: return "GBC"; case .gb: return "GB" }
    }
    var fullName: String {
        switch self { case .n3ds: return "Nintendo 3DS"; case .nds: return "Nintendo DS"; case .gba: return "Game Boy Advance"; case .gbc: return "Game Boy Color"; case .gb: return "Game Boy" }
    }
    var isDualScreen: Bool { self == .n3ds || self == .nds }
    var hasTouchScreen: Bool { isDualScreen }
    var hasShoulderButtons: Bool { isDualScreen || self == .gba }
    var hasXYButtons: Bool { isDualScreen }
    var fileExtensions: Set<String> {
        self == .n3ds ? ["3ds", "cci", "cxi", "3dsx", "app", "elf", "axf", "zcci", "zcxi", "z3dsx"] : [rawValue]
    }
    static func from(extension ext: String) -> GameSystem? {
        allCases.first { $0.fileExtensions.contains(ext.lowercased()) }
    }
}

/// Bounded header reads: scanning a large DS ROM never loads its executable payload.
enum HandheldRomProbe {
    struct Info {
        let system: GameSystem
        let title: String
        let gameCode: String
        let iconRGBA: Data?
        var iconCGImage: CGImage? {
            guard let iconRGBA, let provider = CGDataProvider(data: iconRGBA as CFData) else { return nil }
            return CGImage(width: 32, height: 32, bitsPerComponent: 8, bitsPerPixel: 32,
                           bytesPerRow: 128, space: CGColorSpaceCreateDeviceRGB(),
                           bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                           provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
        #if canImport(UIKit)
        var icon: UIImage? { iconCGImage.map { UIImage(cgImage: $0) } }
        #endif
    }

    static func probe(_ url: URL) -> Info? {
        guard let system = GameSystem.from(extension: url.pathExtension), system != .n3ds,
              let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let header = try? file.read(upToCount: 0x150) else { return nil }
        var banner: Data?
        if system == .nds, header.count >= 0x6C {
            let offset = u32(header, 0x68)
            if offset >= 0x150, (try? file.seek(toOffset: UInt64(offset))) != nil {
                banner = try? file.read(upToCount: 0xA40)
            }
        }
        return parse(header: header, extension: url.pathExtension, banner: banner)
    }

    static func parse(header: Data, extension ext: String, banner: Data? = nil) -> Info? {
        guard var system = GameSystem.from(extension: ext), system != .n3ds else { return nil }
        var title = "", code = ""
        var icon: Data?
        switch system {
        case .gba:
            guard header.count >= 0xB0 else { return nil }
            title = text(header, 0xA0..<0xAC); code = text(header, 0xAC..<0xB0)
        case .gb, .gbc:
            guard header.count >= 0x144 else { return nil }
            let flag = header[0x143]
            system = (ext.lowercased() == "gbc" || flag == 0xC0) ? .gbc : .gb
            title = text(header, 0x134..<0x143)
        case .nds:
            guard header.count >= 0x6C else { return nil }
            title = text(header, 0..<12); code = text(header, 12..<16)
            if let banner {
                let version = banner.count >= 2 ? u16(banner, 0) : 0
                // Korean exists from v3; older banners end after Chinese / Spanish.
                for slot in (version >= 3 ? [7, 1, 0] : [1, 0]) {
                    let start = 0x240 + slot * 0x100
                    guard banner.count >= start + 0x100 else { continue }
                    let units = stride(from: start, to: start + 0x100, by: 2).map { u16(banner, $0) }.prefix { $0 != 0 }
                    let localized = String(decoding: units, as: UTF16.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !localized.isEmpty { title = localized; break }
                }
                icon = decodeIcon(banner)
            }
        case .n3ds: return nil
        }
        return Info(system: system, title: title, gameCode: code, iconRGBA: icon)
    }

    private static func text(_ data: Data, _ range: Range<Int>) -> String {
        String(bytes: data[range].prefix { $0 != 0 }, encoding: .ascii)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    private static func u16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
    }
    private static func u32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(u16(data, offset)) | UInt32(u16(data, offset + 2)) << 16
    }
    private static func decodeIcon(_ banner: Data) -> Data? {
        guard banner.count >= 0x240 else { return nil }
        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        for y in 0..<32 { for x in 0..<32 {
            let tile = (y / 8) * 4 + x / 8
            let packed = banner[0x20 + tile * 32 + (y % 8) * 4 + (x % 8) / 2]
            let index = Int((packed >> ((x % 2) * 4)) & 15)
            let color = u16(banner, 0x220 + index * 2)
            let p = (y * 32 + x) * 4
            for c in 0..<3 {
                let value = UInt8((color >> (c * 5)) & 31)
                pixels[p + c] = (value << 3) | (value >> 2)
            }
            pixels[p + 3] = index == 0 ? 0 : 255
        } }
        return Data(pixels)
    }
}

import AVFoundation
import Compression
import CoreGraphics
import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Skin JSON models (.manicskin / .deltaskin)

struct ManicSkinRect: Codable, Equatable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

struct ManicSkinSize: Codable, Equatable {
    var width: CGFloat
    var height: CGFloat

    var cgSize: CGSize { CGSize(width: width, height: height) }
}

struct ManicSkinEdgeInsets: Codable, Equatable {
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0

    init(top: CGFloat = 0, bottom: CGFloat = 0, left: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        top = (try? c.decode(CGFloat.self, forKey: .top)) ?? 0
        bottom = (try? c.decode(CGFloat.self, forKey: .bottom)) ?? 0
        left = (try? c.decode(CGFloat.self, forKey: .left)) ?? 0
        right = (try? c.decode(CGFloat.self, forKey: .right)) ?? 0
    }
}

struct ManicSkinAsset: Codable, Equatable {
    var normal: String?
    var small: String?
    var medium: String?
    var large: String?
    var resizable: String?

    var primaryName: String? {
        resizable ?? normal ?? large ?? medium ?? small
    }
}

struct ManicSkinThumbstick: Codable, Equatable {
    var name: String
    var width: CGFloat?
    var height: CGFloat?
}

enum ManicSkinInputs: Codable, Equatable {
    case buttons([String])
    case mapped([String: String])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let arr = try? container.decode([String].self) {
            self = .buttons(arr)
        } else if let dict = try? container.decode([String: String].self) {
            self = .mapped(dict)
        } else if let single = try? container.decode(String.self) {
            self = .buttons([single])
        } else {
            self = .buttons([])
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .buttons(let arr): try container.encode(arr)
        case .mapped(let dict): try container.encode(dict)
        }
    }
}

struct ManicSkinScreen: Codable, Equatable {
    var inputFrame: ManicSkinRect?
    var outputFrame: ManicSkinRect?
    var isTouchScreen: Bool?
}

struct ManicSkinItem: Codable, Equatable {
    var frame: ManicSkinRect
    var extendedEdges: ManicSkinEdgeInsets?
    var inputs: ManicSkinInputs
    var asset: ManicSkinAsset?
    var thumbstick: ManicSkinThumbstick?
}

struct ManicSkinRepresentation: Codable, Equatable {
    var assets: ManicSkinAsset?
    var items: [ManicSkinItem]
    var mappingSize: ManicSkinSize
    var screens: [ManicSkinScreen]?
    var gameScreenFrame: ManicSkinRect?
    var translucent: Bool?

    private enum CodingKeys: String, CodingKey {
        case assets, items, mappingSize, screens, gameScreenFrame, translucent
    }

    init(assets: ManicSkinAsset?, items: [ManicSkinItem], mappingSize: ManicSkinSize,
         screens: [ManicSkinScreen]?, gameScreenFrame: ManicSkinRect?, translucent: Bool?) {
        self.assets = assets
        self.items = items
        self.mappingSize = mappingSize
        self.screens = screens
        self.gameScreenFrame = gameScreenFrame
        self.translucent = translucent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        assets = try? c.decode(ManicSkinAsset.self, forKey: .assets)
        // Skip malformed individual items instead of failing the whole skin.
        if var arr = try? c.nestedUnkeyedContainer(forKey: .items) {
            var decoded: [ManicSkinItem] = []
            while !arr.isAtEnd {
                if let item = try? arr.decode(ManicSkinItem.self) {
                    decoded.append(item)
                } else {
                    _ = try? arr.decode(AnyCodableDiscard.self)
                }
            }
            items = decoded
        } else {
            items = []
        }
        screens = try? c.decode([ManicSkinScreen].self, forKey: .screens)
        gameScreenFrame = try? c.decode(ManicSkinRect.self, forKey: .gameScreenFrame)
        translucent = try? c.decode(Bool.self, forKey: .translucent)
        if let size = try? c.decode(ManicSkinSize.self, forKey: .mappingSize), size.width > 0, size.height > 0 {
            mappingSize = size
        } else {
            var maxX: CGFloat = 0, maxY: CGFloat = 0
            for item in items {
                maxX = max(maxX, item.frame.x + item.frame.width)
                maxY = max(maxY, item.frame.y + item.frame.height)
            }
            for scr in screens ?? [] {
                if let f = scr.outputFrame {
                    maxX = max(maxX, f.x + f.width)
                    maxY = max(maxY, f.y + f.height)
                }
            }
            if let f = gameScreenFrame {
                maxX = max(maxX, f.x + f.width)
                maxY = max(maxY, f.y + f.height)
            }
            mappingSize = ManicSkinSize(width: max(maxX, 390), height: max(maxY, 844))
        }
    }
}

private struct AnyCodableDiscard: Decodable {
    init(from decoder: Decoder) throws {}
}

private struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { self.intValue = intValue; self.stringValue = "\(intValue)" }
}

struct ManicSkinInfo: Codable, Equatable {
    var identifier: String?
    var name: String?
    var gameTypeIdentifier: String?
    var representations: [String: [String: [String: ManicSkinRepresentation]]]

    private enum CodingKeys: String, CodingKey {
        case identifier, name, gameTypeIdentifier, representations
    }

    init(identifier: String?, name: String?, gameTypeIdentifier: String?,
         representations: [String: [String: [String: ManicSkinRepresentation]]]) {
        self.identifier = identifier
        self.name = name
        self.gameTypeIdentifier = gameTypeIdentifier
        self.representations = representations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        identifier = try? c.decode(String.self, forKey: .identifier)
        name = try? c.decode(String.self, forKey: .name)
        gameTypeIdentifier = try? c.decode(String.self, forKey: .gameTypeIdentifier)
        var parsed: [String: [String: [String: ManicSkinRepresentation]]] = [:]
        if let devContainer = try? c.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: .representations) {
            for devKey in devContainer.allKeys {
                guard let styleContainer = try? devContainer.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: devKey) else { continue }
                var styles: [String: [String: ManicSkinRepresentation]] = [:]
                for styleKey in styleContainer.allKeys {
                    guard let orientContainer = try? styleContainer.nestedContainer(keyedBy: DynamicCodingKey.self, forKey: styleKey) else { continue }
                    var orients: [String: ManicSkinRepresentation] = [:]
                    for orientKey in orientContainer.allKeys {
                        if let rep = try? orientContainer.decode(ManicSkinRepresentation.self, forKey: orientKey) {
                            orients[orientKey.stringValue] = rep
                        }
                    }
                    if !orients.isEmpty { styles[styleKey.stringValue] = orients }
                }
                if !styles.isEmpty { parsed[devKey.stringValue] = styles }
            }
        }
        representations = parsed
    }
}

// MARK: - Flex layout presets

enum FlexScreenPreset: String, CaseIterable, Identifiable {
    case skinDefault
    case sideBySide
    case largeSmall
    case singleTop
    case singleBottom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .skinDefault: return L10n.Skins.defaultLayout
        case .sideBySide: return L10n.Skins.sideBySide
        case .largeSmall: return L10n.Skins.largeSmall
        case .singleTop: return L10n.Skins.singleTop
        case .singleBottom: return L10n.Skins.singleBottom
        }
    }
}

// MARK: - Loaded Skin

struct ManicSkin: Identifiable, Equatable {
    static let standardID = "piemu-classic"
    static let flexID = "piemu-minimal-flex"
    static let noneID = "none"

    let id: String
    let name: String
    let directoryURL: URL
    let isBundled: Bool
    let info: ManicSkinInfo

    var isFlex: Bool {
        id == Self.flexID || (info.identifier?.lowercased().contains("flex") ?? false)
    }

    func representation(for idiom: UIUserInterfaceIdiom, isLandscape: Bool, isEdgeToEdge: Bool) -> ManicSkinRepresentation? {
        let orientKey = isLandscape ? "landscape" : "portrait"
        let altOrientKey = isLandscape ? "portrait" : "landscape"

        func pick(_ device: String, _ styles: [String]) -> ManicSkinRepresentation? {
            guard let devMap = info.representations[device] else { return nil }
            for style in styles {
                if let styleMap = devMap[style] {
                    if let exact = styleMap[orientKey] { return exact }
                    if let fallback = styleMap[altOrientKey] { return fallback }
                }
            }
            for (_, styleMap) in devMap.sorted(by: { $0.key < $1.key }) {
                if let exact = styleMap[orientKey] { return exact }
                if let fallback = styleMap[altOrientKey] { return fallback }
            }
            return nil
        }

        if idiom == .pad {
            let iPhoneFallbackStyles = isEdgeToEdge ? ["duo", "edgeToEdge", "standard"] : ["standard", "edgeToEdge", "duo"]
            return pick("ipad", ["standard", "edgeToEdge"]) ?? pick("iphone", iPhoneFallbackStyles)
        } else {
            let styles = isEdgeToEdge ? ["edgeToEdge", "standard", "duo"] : ["standard", "edgeToEdge", "duo"]
            return pick("iphone", styles) ?? pick("ipad", ["standard"])
        }
    }
}

// MARK: - Layout Computation

enum ManicSkinLayout {
    struct Resolved {
        let skinFrame: CGRect
        let scaleX: CGFloat
        let scaleY: CGFloat
        let topScreenFrame: CGRect?
        let bottomScreenFrame: CGRect?
    }

    private static let topAspect = CGSize(width: 400, height: 240)
    private static let bottomAspect = CGSize(width: 320, height: 240)

    static func resolve(skin: ManicSkin,
                        rep: ManicSkinRepresentation,
                        containerBounds: CGRect,
                        safeArea: UIEdgeInsets,
                        swapScreens: Bool,
                        flexPreset: FlexScreenPreset,
                        flexScale: CGFloat,
                        flexGap: CGFloat,
                        flexOffsetY: CGFloat,
                        buttonsHidden: Bool) -> Resolved {
        let mapping = rep.mappingSize.cgSize
        guard containerBounds.width > 0, containerBounds.height > 0, mapping.width > 0, mapping.height > 0 else {
            return Resolved(skinFrame: containerBounds, scaleX: 1, scaleY: 1, topScreenFrame: nil, bottomScreenFrame: nil)
        }

        let skinFrame = AVMakeRect(aspectRatio: mapping, insideRect: containerBounds).roundedForPixelGrid()
        let sx = skinFrame.width / mapping.width
        let sy = skinFrame.height / mapping.height

        func toContainer(_ r: CGRect) -> CGRect {
            CGRect(x: skinFrame.minX + r.minX * sx,
                   y: skinFrame.minY + r.minY * sy,
                   width: r.width * sx,
                   height: r.height * sy)
        }

        // Identify native top and bottom frames from representation
        var rawTop: CGRect?
        var rawBottom: CGRect?

        let touchItemRect = rep.items.first {
            if case .mapped(let m) = $0.inputs {
                return m.values.contains("touchScreenX") || m.values.contains("touchScreenY")
            }
            return false
        }?.frame.cgRect

        if let screens = rep.screens, !screens.isEmpty {
            var remaining: [CGRect] = []
            for s in screens {
                guard let out = s.outputFrame?.cgRect else { continue }
                if s.isTouchScreen == true || (s.inputFrame?.y ?? -1) >= 120 {
                    if rawBottom == nil { rawBottom = out } else { remaining.append(out) }
                } else if (s.inputFrame?.y ?? -1) == 0 && (s.inputFrame?.height ?? 240) <= 240 {
                    if rawTop == nil { rawTop = out } else { remaining.append(out) }
                } else {
                    remaining.append(out)
                }
            }
            if rawTop == nil, let first = remaining.first {
                rawTop = first
                remaining.removeFirst()
            }
            if rawBottom == nil {
                rawBottom = remaining.first ?? touchItemRect
            }
        } else if let gs = rep.gameScreenFrame?.cgRect {
            rawTop = gs
            rawBottom = touchItemRect
        }

        var topFrame = rawTop.map(toContainer)
        var bottomFrame = rawBottom.map(toContainer)

        if skin.isFlex {
            (topFrame, bottomFrame) = applyFlexAdjustment(
                rep: rep,
                skinFrame: skinFrame,
                containerBounds: containerBounds,
                safeArea: safeArea,
                baseTop: topFrame,
                baseBottom: bottomFrame,
                preset: flexPreset,
                scale: flexScale,
                gap: flexGap,
                offsetY: flexOffsetY,
                buttonsHidden: buttonsHidden
            )
            if swapScreens {
                (topFrame, bottomFrame) = swapPreservingAspect(topFrame, bottomFrame, keepNativeAspect: true)
            }
        } else if swapScreens {
            (topFrame, bottomFrame) = swapPreservingAspect(topFrame, bottomFrame, keepNativeAspect: true)
        }

        return Resolved(
            skinFrame: skinFrame,
            scaleX: sx,
            scaleY: sy,
            topScreenFrame: topFrame?.roundedForPixelGrid(),
            bottomScreenFrame: bottomFrame?.roundedForPixelGrid()
        )
    }

    private static func swapPreservingAspect(_ top: CGRect?, _ bottom: CGRect?, keepNativeAspect: Bool) -> (CGRect?, CGRect?) {
        switch (top, bottom) {
        case let (t?, b?):
            if keepNativeAspect {
                let newTop = AVMakeRect(aspectRatio: topAspect, insideRect: b)
                let newBot = AVMakeRect(aspectRatio: bottomAspect, insideRect: t)
                return (newTop, newBot)
            }
            return (b, t)
        case let (t?, nil):
            return (nil, AVMakeRect(aspectRatio: bottomAspect, insideRect: t))
        case let (nil, b?):
            return (AVMakeRect(aspectRatio: topAspect, insideRect: b), nil)
        case (nil, nil):
            return (nil, nil)
        }
    }

    private static func applyFlexAdjustment(rep: ManicSkinRepresentation,
                                            skinFrame: CGRect,
                                            containerBounds: CGRect,
                                            safeArea: UIEdgeInsets,
                                            baseTop: CGRect?,
                                            baseBottom: CGRect?,
                                            preset: FlexScreenPreset,
                                            scale: CGFloat,
                                            gap: CGFloat,
                                            offsetY: CGFloat,
                                            buttonsHidden: Bool) -> (CGRect?, CGRect?) {
        let s = max(0.55, min(scale, 1.35))
        let safeRect = containerBounds.inset(by: UIEdgeInsets(
            top: max(safeArea.top, 4),
            left: max(safeArea.left, 8),
            bottom: max(safeArea.bottom, 8),
            right: max(safeArea.right, 8)
        ))

        if preset == .skinDefault {
            guard var t = baseTop else { return (baseTop, baseBottom) }
            guard var b = baseBottom else {
                let nw = t.width * s, nh = t.height * s
                return (CGRect(x: t.midX - nw / 2, y: t.midY - nh / 2 + offsetY, width: nw, height: nh), nil)
            }
            let groupMidY = (t.minY + b.maxY) / 2 + offsetY
            let tw = t.width * s, th = t.height * s
            let bw = b.width * s, bh = b.height * s
            let totalH = th + bh + gap
            let startY = max(0, min(containerBounds.height - totalH, groupMidY - totalH / 2))
            t = CGRect(x: t.midX - tw / 2, y: startY, width: tw, height: th)
            b = CGRect(x: b.midX - bw / 2, y: t.maxY + gap, width: bw, height: bh)
            return (t, b)
        }

        // Compute clear area for non-default FLEX presets (above shoulder/action controls if buttons are visible)
        let landscape = containerBounds.width > containerBounds.height
        let available: CGRect = {
            if buttonsHidden { return safeRect }
            let reserveBottom: CGFloat = landscape ? min(containerBounds.height * 0.42, 270) : min(containerBounds.height * 0.42, 340)
            return CGRect(x: safeRect.minX,
                          y: safeRect.minY,
                          width: safeRect.width,
                          height: max(180, safeRect.height - reserveBottom))
        }()

        switch preset {
        case .skinDefault:
            return (baseTop, baseBottom)

        case .singleTop:
            let fit = AVMakeRect(aspectRatio: topAspect, insideRect: available)
            let w = fit.width * s, h = fit.height * s
            let r = CGRect(x: available.midX - w / 2,
                           y: max(available.minY, available.midY - h / 2 + offsetY),
                           width: w, height: h)
            return (r, nil)

        case .singleBottom:
            let fit = AVMakeRect(aspectRatio: bottomAspect, insideRect: available)
            let w = fit.width * s, h = fit.height * s
            let r = CGRect(x: available.midX - w / 2,
                           y: max(available.minY, available.midY - h / 2 + offsetY),
                           width: w, height: h)
            return (nil, r)

        case .sideBySide:
            let topNormW: CGFloat = 5.0 / 3.0
            let botNormW: CGFloat = 4.0 / 3.0
            let unitHeight = min(available.height, max(10, (available.width - gap) / (topNormW + botNormW))) * s
            let tw = unitHeight * topNormW
            let bw = unitHeight * botNormW
            let totalW = tw + gap + bw
            let x0 = available.midX - totalW / 2
            let y0 = max(0, min(available.maxY - unitHeight, available.midY - unitHeight / 2 + offsetY))
            return (
                CGRect(x: x0, y: y0, width: tw, height: unitHeight),
                CGRect(x: x0 + tw + gap, y: y0, width: bw, height: unitHeight)
            )

        case .largeSmall:
            // Large top screen + smaller bottom screen side-by-side (proportion ~ 1.75x)
            let ratio: CGFloat = 1.75
            let topNormW: CGFloat = 5.0 / 3.0
            let botNormW: CGFloat = (4.0 / 3.0) / ratio
            let topH = min(available.height, max(10, (available.width - gap) / (topNormW + botNormW))) * s
            let tw = topH * topNormW
            let bh = topH / ratio
            let bw = bh * (4.0 / 3.0)
            let totalW = tw + gap + bw
            let x0 = available.midX - totalW / 2
            let y0 = max(0, min(available.maxY - topH, available.midY - topH / 2 + offsetY))
            return (
                CGRect(x: x0, y: y0, width: tw, height: topH),
                CGRect(x: x0 + tw + gap, y: y0 + (topH - bh) / 2, width: bw, height: bh)
            )
        }
    }
}

private extension CGRect {
    func roundedForPixelGrid() -> CGRect {
        CGRect(x: minX.rounded(), y: minY.rounded(), width: width.rounded(), height: height.rounded())
    }
}

// MARK: - Image / PDF Rendering & Caching

@MainActor
final class ManicSkinRenderer {
    static let shared = ManicSkinRenderer()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 80
    }

    func image(named name: String, in directory: URL, pointSize: CGSize, scale: CGFloat) -> UIImage? {
        let w = max(1, Int(pointSize.width.rounded()))
        let h = max(1, Int(pointSize.height.rounded()))
        let key = "\(directory.path)|\(name)|\(w)x\(h)@\(Int(scale))" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let fileURL = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }

        let result: UIImage?
        if fileURL.pathExtension.lowercased() == "pdf" {
            result = renderPDF(url: fileURL, size: CGSize(width: CGFloat(w), height: CGFloat(h)), scale: scale)
        } else {
            result = UIImage(contentsOfFile: fileURL.path)
        }
        if let result {
            cache.setObject(result, forKey: key)
        }
        return result
    }

    private func renderPDF(url: URL, size: CGSize, scale: CGFloat) -> UIImage? {
        guard let doc = CGPDFDocument(url as CFURL),
              let page = doc.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox).isEmpty ? page.getBoxRect(.mediaBox) : page.getBoxRect(.cropBox)
        guard box.width > 0, box.height > 0 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let cg = ctx.cgContext
            cg.saveGState()
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: size.width / box.width, y: -size.height / box.height)
            cg.translateBy(x: -box.minX, y: -box.minY)
            cg.drawPDFPage(page)
            cg.restoreGState()
        }
    }
}

// MARK: - Skin Catalog & ZIP Importer

@MainActor
final class ManicSkinCatalog: ObservableObject {
    static let shared = ManicSkinCatalog()

    @Published private(set) var skins: [ManicSkin] = []

    nonisolated static var customSkinsDirectory: URL {
        GameLibrary.documentsDirectory.appendingPathComponent("Skins", isDirectory: true)
    }

    private init() {
        try? FileManager.default.createDirectory(at: Self.customSkinsDirectory, withIntermediateDirectories: true)
        reload()
    }

    func reload() {
        var list: [ManicSkin] = []
        if let bundledRoot = Bundle.main.url(forResource: "Skins", withExtension: nil) {
            let bundledSkins = [
                (ManicSkin.standardID, L10n.Skins.classic),
                (ManicSkin.flexID, L10n.Skins.minimalFlex)
            ]
            for (id, name) in bundledSkins {
                let directory = bundledRoot.appendingPathComponent(id, isDirectory: true)
                if let skin = loadSkin(at: directory, id: id, displayName: name, isBundled: true) {
                    list.append(skin)
                }
            }
        }

        let fm = FileManager.default
        if let entries = try? fm.contentsOfDirectory(at: Self.customSkinsDirectory, includingPropertiesForKeys: [.isDirectoryKey]) {
            for url in entries.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDir else { continue }
                if let custom = loadSkin(at: url, id: "custom:" + url.lastPathComponent, displayName: nil, isBundled: false) {
                    list.append(custom)
                }
            }
        }
        skins = list
    }

    func skin(for id: String) -> ManicSkin? {
        // Keep an existing skin selection when upgrading from earlier builds.
        let resolvedID: String
        switch id {
        case ManicSkin.noneID: return nil
        case "manic-standard": resolvedID = ManicSkin.standardID
        case "manic-flex": resolvedID = ManicSkin.flexID
        default: resolvedID = id
        }
        return skins.first { $0.id == resolvedID }
    }

    func displayName(for id: String) -> String {
        skin(for: id)?.name ?? L10n.Skins.builtIn
    }

    func deleteSkin(_ skin: ManicSkin) {
        guard !skin.isBundled else { return }
        try? FileManager.default.removeItem(at: skin.directoryURL)
        reload()
    }

    enum ImportError: LocalizedError {
        case invalidArchive
        case missingInfoJSON
        case unsupportedCompression

        var errorDescription: String? {
            switch self {
            case .invalidArchive: return L10n.Error.invalidSkinArchive
            case .missingInfoJSON: return L10n.Error.missingSkinManifest
            case .unsupportedCompression: return L10n.Error.unsupportedSkinCompression
            }
        }
    }

    nonisolated private static func extractAndInstall(from url: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("skin-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        var isDir: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            let copied = tempDir.appendingPathComponent("bundle", isDirectory: true)
            try fm.copyItem(at: url, to: copied)
        } else {
            let archiveData = try Data(contentsOf: url)
            let entries = try ZipReader.readEntries(from: archiveData)

            for entry in entries {
                let clean = entry.path.replacingOccurrences(of: "\\", with: "/")
                let parts = clean.split(separator: "/").map(String.init)
                guard !parts.isEmpty,
                      !parts.contains("__MACOSX"),
                      !parts.contains(".."),
                      !parts.contains(".") else { continue }
                let outURL = parts.reduce(tempDir) { $0.appendingPathComponent($1) }
                try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try entry.data.write(to: outURL)
            }
        }

        // Locate info.json (case-insensitive) at root or any nested folder.
        var infoFileURL: URL?
        if let enumerator = fm.enumerator(at: tempDir, includingPropertiesForKeys: [.isRegularFileKey],
                                          options: [.skipsHiddenFiles]) {
            for case let fileURL as URL in enumerator {
                if fileURL.lastPathComponent.lowercased() == "info.json" {
                    infoFileURL = fileURL
                    break
                }
            }
        }
        guard let foundInfo = infoFileURL else {
            throw ImportError.missingInfoJSON
        }
        let rootDir = foundInfo.deletingLastPathComponent()
        // Normalize filename to lowercase info.json if needed
        let canonicalInfo = rootDir.appendingPathComponent("info.json")
        if foundInfo.lastPathComponent != "info.json" {
            try? fm.moveItem(at: foundInfo, to: canonicalInfo)
        }

        let infoData = try Data(contentsOf: canonicalInfo)
        guard let info = try? JSONDecoder().decode(ManicSkinInfo.self, from: infoData),
              !info.representations.isEmpty else {
            throw ImportError.missingInfoJSON
        }

        let baseName = url.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let safeFolder = baseName.isEmpty ? "ImportedSkin" : baseName.replacingOccurrences(of: "/", with: "_")
        var destDir = Self.customSkinsDirectory.appendingPathComponent(safeFolder, isDirectory: true)
        var counter = 2
        while fm.fileExists(atPath: destDir.path) {
            destDir = Self.customSkinsDirectory.appendingPathComponent("\(safeFolder)-\(counter)", isDirectory: true)
            counter += 1
        }

        try fm.createDirectory(at: Self.customSkinsDirectory, withIntermediateDirectories: true)
        try fm.moveItem(at: rootDir, to: destDir)
        return "custom:" + destDir.lastPathComponent
    }

    func importSkin(from url: URL) throws -> ManicSkin {
        let targetID = try Self.extractAndInstall(from: url)
        reload()
        guard let loaded = skin(for: targetID) else {
            throw ImportError.invalidArchive
        }
        return loaded
    }

    func importSkinAsync(from url: URL, removeSourceAfter: Bool = false) async throws -> ManicSkin {
        let targetID = try await Task.detached(priority: .userInitiated) {
            defer { if removeSourceAfter { try? FileManager.default.removeItem(at: url) } }
            return try Self.extractAndInstall(from: url)
        }.value
        reload()
        guard let loaded = skin(for: targetID) else {
            throw ImportError.invalidArchive
        }
        return loaded
    }

    private func loadSkin(at dir: URL, id: String, displayName: String?, isBundled: Bool) -> ManicSkin? {
        let infoURL = dir.appendingPathComponent("info.json")
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? JSONDecoder().decode(ManicSkinInfo.self, from: data) else {
            return nil
        }
        if isBundled {
            guard info.identifier == id,
                  ["portrait", "landscape"].allSatisfy({ orientation in
                      info.representations["iphone"]?["standard"]?[orientation] != nil
                          && info.representations["iphone"]?["edgeToEdge"]?[orientation] != nil
                          && info.representations["ipad"]?["standard"]?[orientation] != nil
                  }) else { return nil }
        }
        let metadataName = info.name.flatMap { $0.isEmpty ? nil : $0 }
        let resolvedName = displayName ?? metadataName ?? dir.lastPathComponent
        return ManicSkin(id: id, name: resolvedName, directoryURL: dir, isBundled: isBundled, info: info)
    }
}

// MARK: - Minimal Pure-Swift ZIP Reader (Stored + Raw Deflate)

private enum ZipReader {
    struct Entry {
        let path: String
        let data: Data
    }

    private static func u16(_ d: Data, _ o: Int) -> Int {
        Int(d[o]) | (Int(d[o + 1]) << 8)
    }

    private static func u32(_ d: Data, _ o: Int) -> Int {
        Int(d[o]) | (Int(d[o + 1]) << 8) | (Int(d[o + 2]) << 16) | (Int(d[o + 3]) << 24)
    }

    static func readEntries(from data: Data) throws -> [Entry] {
        guard data.count >= 22 else { throw ManicSkinCatalog.ImportError.invalidArchive }
        let searchStart = max(0, data.count - 65557)
        var eocdOffset: Int?
        for i in stride(from: data.count - 22, through: searchStart, by: -1) {
            if data[i] == 0x50, data[i + 1] == 0x4B, data[i + 2] == 0x05, data[i + 3] == 0x06 {
                eocdOffset = i
                break
            }
        }
        guard let eocd = eocdOffset else { throw ManicSkinCatalog.ImportError.invalidArchive }
        let entryCount = u16(data, eocd + 10)
        var cursor = u32(data, eocd + 16)
        guard cursor >= 0, cursor <= data.count else { throw ManicSkinCatalog.ImportError.invalidArchive }

        var results: [Entry] = []
        for _ in 0..<entryCount {
            guard cursor + 46 <= data.count,
                  u32(data, cursor) == 0x02014B50 else {
                throw ManicSkinCatalog.ImportError.invalidArchive
            }
            let method = u16(data, cursor + 10)
            let compSize = u32(data, cursor + 20)
            let uncompSize = u32(data, cursor + 24)
            let fnLen = u16(data, cursor + 28)
            let extraLen = u16(data, cursor + 30)
            let commentLen = u16(data, cursor + 32)
            let localOffset = u32(data, cursor + 42)
            guard cursor + 46 + fnLen + extraLen + commentLen <= data.count else {
                throw ManicSkinCatalog.ImportError.invalidArchive
            }
            let nameData = data.subdata(in: (cursor + 46)..<(cursor + 46 + fnLen))
            let path = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            cursor += 46 + fnLen + extraLen + commentLen

            if path.hasSuffix("/") { continue }
            guard localOffset + 30 <= data.count,
                  u32(data, localOffset) == 0x04034B50 else {
                throw ManicSkinCatalog.ImportError.invalidArchive
            }
            let localFnLen = u16(data, localOffset + 26)
            let localExLen = u16(data, localOffset + 28)
            let payloadStart = localOffset + 30 + localFnLen + localExLen
            guard payloadStart + compSize <= data.count else {
                throw ManicSkinCatalog.ImportError.invalidArchive
            }
            let payload = data.subdata(in: payloadStart..<(payloadStart + compSize))

            let decoded: Data
            switch method {
            case 0:
                decoded = payload
            case 8:
                if uncompSize == 0 {
                    decoded = Data()
                } else {
                    var out = [UInt8](repeating: 0, count: uncompSize + 64)
                    let written = payload.withUnsafeBytes { src -> Int in
                        guard let base = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                        return compression_decode_buffer(&out, out.count, base, compSize, nil, COMPRESSION_ZLIB)
                    }
                    guard written == uncompSize else {
                        throw ManicSkinCatalog.ImportError.invalidArchive
                    }
                    decoded = Data(out.prefix(written))
                }
            default:
                throw ManicSkinCatalog.ImportError.unsupportedCompression
            }
            results.append(Entry(path: path, data: decoded))
        }
        return results
    }
}

// MARK: - Reliable UIKit Document Picker for Custom Skins

/// Wraps `UIDocumentPickerViewController` with `asCopy: true` and `.item` content type.
/// Avoids iPadOS SwiftUI `.fileImporter` + `.sheet` presentation conflicts inside `NavigationStack`
/// sheets and ensures `.manicskin`/`.deltaskin`/`.zip` files from iCloud Drive or Files are always selectable.
struct SkinDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first {
                onPick(url)
            } else {
                onCancel()
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}

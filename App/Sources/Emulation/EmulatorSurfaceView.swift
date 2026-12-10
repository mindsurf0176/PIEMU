import AzaharCore
import QuartzCore
import SwiftUI
import UIKit

/// UIView backed by a CAMetalLayer. MoltenVK creates the Vulkan swapchain on this layer.
/// Touches on the emulated bottom screen are forwarded to the core in drawable pixels.
final class EmulatorSurfaceUIView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    private weak var activeTouch: UITouch?
    private var lastReported: (CGSize, Bool) = (.zero, false)
    var suppressHinge = false {
        didSet {
            if suppressHinge {
                knuckles.forEach { $0.isHidden = true }
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .black
        metalLayer.isOpaque = true
        metalLayer.framebufferOnly = true
        metalLayer.pixelFormat = .bgra8Unorm
        for l in [topLayer, bottomLayer] {
            l.magnificationFilter = .linear
            l.backgroundColor = UIColor(white: 0.07, alpha: 1).cgColor // visible screen bounds before the first frame
            l.contentsGravity = .resize
            l.isHidden = true
            layer.addSublayer(l)
        }
        for k in knuckles {
            k.isHidden = true
            k.startPoint = CGPoint(x: 0.5, y: 0); k.endPoint = CGPoint(x: 0.5, y: 1)
            k.colors = [UIColor(hex: 0x9AA6B8).cgColor, UIColor(hex: 0x4F5A6B).cgColor]
            layer.addSublayer(k)
        }
        let link = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    /// Avoids a retain cycle between the view and its display link.
    private final class DisplayLinkProxy: NSObject {
        weak var view: EmulatorSurfaceUIView?
        init(_ v: EmulatorSurfaceUIView) { view = v }
        @objc func tick() { view?.drawSoftwareFrame() }
    }

    override func removeFromSuperview() {
        displayLink?.invalidate()
        displayLink = nil
        super.removeFromSuperview()
    }

    private var lastDiag = Date.distantPast

    fileprivate func drawSoftwareFrame() {
        #if DEBUG
        if Date().timeIntervalSince(lastDiag) > 2 {
            lastDiag = Date()
            var t = AZScreenRect(), b = AZScreenRect(), w: Int32 = 0, h: Int32 = 0
            let ok = az_get_screen_rects(&t, &b)
            let n = az_get_software_frame(0, nil, 0, &w, &h)
            NSLog("BifoldDiag sw=%d running=%d rects=%d top=(%.0f,%.0f %.0fx%.0f en=%d) frame=%llu %dx%d hidden=%d",
                  az_is_software_renderer() ? 1 : 0, az_is_running() ? 1 : 0, ok ? 1 : 0,
                  t.x, t.y, t.width, t.height, t.enabled ? 1 : 0, n, w, h, topLayer.isHidden ? 1 : 0)
        }
        #endif
        updateHinge()
        guard az_is_software_renderer() else {
            if !topLayer.isHidden { topLayer.isHidden = true; bottomLayer.isHidden = true }
            return
        }
        var top = AZScreenRect(), bottom = AZScreenRect()
        guard az_get_screen_rects(&top, &bottom) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = contentScaleFactor
        for (i, (l, r)) in [(topLayer, top), (bottomLayer, bottom)].enumerated() {
            l.isHidden = !r.enabled
            l.frame = CGRect(x: CGFloat(r.x) / scale, y: CGFloat(r.y) / scale,
                             width: CGFloat(r.width) / scale, height: CGFloat(r.height) / scale)
            var w: Int32 = 0, h: Int32 = 0
            let counter = az_get_software_frame(Int32(i), nil, 0, &w, &h)
            guard counter != 0, counter != lastFrame || l.contents == nil, w > 0, h > 0 else { continue }
            let size = Int(w) * Int(h) * 4
            if buffers[i].count != size { buffers[i] = [UInt8](repeating: 0, count: size) }
            buffers[i].withUnsafeMutableBufferPointer { ptr in
                _ = az_get_software_frame(Int32(i), ptr.baseAddress, Int32(size), &w, &h)
            }
            if let image = Self.makeImage(buffers[i], width: Int(w), height: Int(h)) {
                l.contents = image
            }
            if i == 1 { lastFrame = counter }
        }
        CATransaction.commit()
    }

    /// The fold: two hinge knuckles in the black margins beside the bottom screen, at the line
    /// where it meets the top screen (portrait stacked layout). Never drawn over game pixels.
    private let knuckles = [CAGradientLayer(), CAGradientLayer()]
    private var lastHinge: (CGRect, CGRect) = (.zero, .zero)

    private func updateHinge() {
        guard !suppressHinge else {
            knuckles.forEach { $0.isHidden = true }
            return
        }
        var t = AZScreenRect(), b = AZScreenRect()
        guard az_get_screen_rects(&t, &b), t.enabled, b.enabled else {
            knuckles.forEach { $0.isHidden = true }
            return
        }
        let s = contentScaleFactor
        let top = CGRect(x: CGFloat(t.x) / s, y: CGFloat(t.y) / s, width: CGFloat(t.width) / s, height: CGFloat(t.height) / s)
        let bottom = CGRect(x: CGFloat(b.x) / s, y: CGFloat(b.y) / s, width: CGFloat(b.width) / s, height: CGFloat(b.height) / s)
        guard (top, bottom) != lastHinge else { return }
        lastHinge = (top, bottom)
        // Only when the bottom screen sits right under the top one with room on both sides.
        let margin = bottom.minX - top.minX
        let stacked = abs(bottom.minY - top.maxY) < 4 && margin > 24 && abs(top.midX - bottom.midX) < 4
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, k) in knuckles.enumerated() {
            k.isHidden = !stacked
            guard stacked else { continue }
            let w = min(54, margin * 0.55), h: CGFloat = 9
            let cx = i == 0 ? top.minX + margin / 2 : top.maxX - margin / 2
            k.frame = CGRect(x: cx - w / 2, y: bottom.minY + 3, width: w, height: h)
            k.cornerRadius = h / 2
        }
        CATransaction.commit()
    }

    private static func makeImage(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Software renderer output (simulator / compatibility mode), drawn on top of the Metal layer.
    private let topLayer = CALayer()
    private let bottomLayer = CALayer()
    private var displayLink: CADisplayLink?
    private var lastFrame: UInt64 = 0
    private var buffers: [[UInt8]] = [[], []]

    /// Called once the layer has a real size and was handed to the core.
    var onReady: (() -> Void)?
    private var didSignalReady = false

    deinit {
        // The core keeps an unretained pointer to the layer. EmulationScreen stops the session
        // before this view goes away; never leave a dangling pointer behind.
        if !az_is_running() {
            az_set_surface(nil, 0, 0, false)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let screen = window?.windowScene?.screen {
            contentScaleFactor = screen.nativeScale
            metalLayer.contentsScale = screen.nativeScale
        }
        reportSurface(force: true)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        reportSurface(force: false)
    }

    fileprivate var pixelSize: CGSize {
        CGSize(width: (bounds.width * contentScaleFactor).rounded(),
               height: (bounds.height * contentScaleFactor).rounded())
    }

    func reportSurface(force: Bool) {
        guard window != nil, bounds.width > 0, bounds.height > 0 else { return }
        let size = pixelSize
        let portrait = bounds.height > bounds.width
        if !force, lastReported.0 == size, lastReported.1 == portrait { return }
        lastReported = (size, portrait)
        metalLayer.drawableSize = size
        let ptr = Unmanaged.passUnretained(metalLayer).toOpaque()
        az_set_surface(ptr, Int32(size.width), Int32(size.height), portrait)
        if !didSignalReady {
            didSignalReady = true
            onReady?()
        }
    }

    // MARK: Touch screen

    private func pixelPoint(_ touch: UITouch) -> CGPoint {
        let p = touch.location(in: self)
        return CGPoint(x: p.x * contentScaleFactor, y: p.y * contentScaleFactor)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let t = touches.first else { return }
        let p = pixelPoint(t)
        if az_touch_begin(Float(p.x), Float(p.y)) {
            activeTouch = t
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = activeTouch, touches.contains(t) else { return }
        let p = pixelPoint(t)
        az_touch_move(Float(p.x), Float(p.y))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = activeTouch, touches.contains(t) else { return }
        activeTouch = nil
        az_touch_end()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}

/// Hosts the 3DS Metal/software surface alongside either a Manic EMU skin overlay or Bifold's
/// built-in virtual controller. Touches outside overlay buttons pass directly to the bottom screen.
final class EmulatorContainerView: UIView {
    let surface = EmulatorSurfaceUIView()
    let skinOverlay = ManicSkinOverlayView()
    let pad = VirtualControllerView()
    var onQuickActionsChanged: ((Set<ManicSkinOverlayView.ActionKind>) -> Void)?
    private var reportedQuickActions: Set<ManicSkinOverlayView.ActionKind> = []
    private var quickActionReportPending = false

    var activeSkin: ManicSkin? {
        didSet {
            if activeSkin?.id != oldValue?.id { setNeedsLayout() }
        }
    }
    var showButtons: Bool = true {
        didSet {
            if showButtons != oldValue { setNeedsLayout() }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        addSubview(surface)
        addSubview(skinOverlay)
        addSubview(pad)
        skinOverlay.onLayoutChanged = { [weak self] resolved in
            self?.syncCustomLayout(resolved)
            self?.reportQuickActionsAfterLayout()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func reportQuickActionsAfterLayout() {
        guard !quickActionReportPending else { return }
        quickActionReportPending = true
        // UIKit 레이아웃 중 SwiftUI 상태를 직접 갱신하지 않는다.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.quickActionReportPending = false
            let available = self.skinOverlay.visibleQuickActions
            guard available != self.reportedQuickActions else { return }
            self.reportedQuickActions = available
            self.onQuickActionsChanged?(available)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    private var shouldUseSkinMode: Bool {
        guard let skin = activeSkin else { return false }
        // In non-FLEX bezel skins, hiding controls switches to unencumbered full-screen rendering.
        if !skin.isFlex && !showButtons { return false }
        return true
    }

    private func syncCustomLayout(_ resolved: ManicSkinLayout.Resolved?) {
        guard shouldUseSkinMode, let resolved, bounds.width > 0, bounds.height > 0 else {
            az_set_custom_layout(false, 0, 0, 0, 0, 0, 0, 0, 0)
            return
        }
        let scale = max(1, window?.windowScene?.screen.nativeScale ?? surface.contentScaleFactor)
        let maxW = max(1, Int((bounds.width * scale).rounded()))
        let maxH = max(1, Int((bounds.height * scale).rounded()))

        func toPixels(_ rect: CGRect?) -> (UInt16, UInt16, UInt16, UInt16) {
            guard let r = rect, r.width > 1, r.height > 1 else { return (0, 0, 0, 0) }
            let x = max(0, min(maxW, Int((r.minX * scale).rounded())))
            let y = max(0, min(maxH, Int((r.minY * scale).rounded())))
            let w = max(0, min(maxW - x, Int((r.width * scale).rounded())))
            let h = max(0, min(maxH - y, Int((r.height * scale).rounded())))
            return (UInt16(clamping: x), UInt16(clamping: y), UInt16(clamping: w), UInt16(clamping: h))
        }

        let t = toPixels(resolved.topScreenFrame)
        let b = toPixels(resolved.bottomScreenFrame)
        az_set_custom_layout(true, t.0, t.1, t.2, t.3, b.0, b.1, b.2, b.3)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let screen = window?.windowScene?.screen {
            surface.contentScaleFactor = screen.nativeScale
            surface.metalLayer.contentsScale = screen.nativeScale
        }
        if shouldUseSkinMode {
            pad.isHidden = true
            surface.suppressHinge = true
            skinOverlay.isHidden = false
            skinOverlay.frame = bounds
            skinOverlay.layoutIfNeeded()
            syncCustomLayout(skinOverlay.currentResolvedLayout)
            surface.frame = bounds
            pad.portraitControlsTop = nil
            pad.frame = bounds
        } else {
            az_set_custom_layout(false, 0, 0, 0, 0, 0, 0, 0, 0)
            skinOverlay.releaseAll()
            skinOverlay.isHidden = true
            surface.suppressHinge = false
            let portrait = bounds.height > bounds.width
            pad.isHidden = !showButtons
            if portrait && showButtons {
                let controls = min(max(bounds.height * 0.36, 260), 360)
                let surfaceHeight = max(bounds.height - controls - safeAreaInsets.bottom * 0.3, bounds.height * 0.45)
                surface.frame = CGRect(x: 0, y: 0, width: bounds.width, height: surfaceHeight)
                pad.portraitControlsTop = surfaceHeight
            } else {
                surface.frame = bounds
                pad.portraitControlsTop = nil
            }
            pad.frame = bounds
        }
        reportQuickActionsAfterLayout()
    }
}

/// Surface + skin overlay / virtual controller stacked in one UIKit hierarchy so multi-touch works
/// naturally: touches outside buttons fall through to the emulated touch screen.
struct EmulatorSurface: UIViewRepresentable {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var catalog = ManicSkinCatalog.shared
    var showButtons: Bool
    var onAction: (ManicSkinOverlayView.ActionKind) -> Void
    var onQuickActionsChanged: (Set<ManicSkinOverlayView.ActionKind>) -> Void
    var onReady: () -> Void

    func makeUIView(context: Context) -> EmulatorContainerView {
        let container = EmulatorContainerView()
        container.surface.onReady = onReady
        container.skinOverlay.onAction = onAction
        context.coordinator.container = container
        return container
    }

    func updateUIView(_ uiView: EmulatorContainerView, context: Context) {
        let skin = catalog.skin(for: settings.skinID)
        uiView.activeSkin = skin
        uiView.showButtons = showButtons
        uiView.skinOverlay.onAction = onAction
        uiView.onQuickActionsChanged = onQuickActionsChanged

        let bg = UIColor(red: settings.bgRed, green: settings.bgGreen, blue: settings.bgBlue, alpha: 1)
        uiView.backgroundColor = bg
        uiView.surface.backgroundColor = bg

        let skinConfig = ManicSkinOverlayView.Configuration(
            skin: skin,
            swapScreens: settings.swapScreens,
            flexPreset: settings.flexPreset,
            flexScale: CGFloat(settings.flexScale),
            flexGap: CGFloat(settings.flexGap),
            flexOffsetY: CGFloat(settings.flexOffsetY),
            buttonsHidden: !showButtons,
            buttonsOpacity: CGFloat(settings.controllerOpacity),
            skinOpacity: CGFloat(settings.skinOpacity),
            hapticStrength: settings.effectiveHapticStrength,
            stickDeadzone: CGFloat(settings.stickDeadzone)
        )
        uiView.skinOverlay.apply(configuration: skinConfig)

        uiView.pad.alpha = CGFloat(settings.controllerOpacity)
        uiView.pad.hapticsEnabled = settings.effectiveHapticStrength > 0
        uiView.setNeedsLayout()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { weak var container: EmulatorContainerView? }
}

import AzaharCore
import UIKit

/// Renders a Manic EMU `.manicskin` / `.deltaskin` overlay (background bezel PDF, buttons,
/// C-Stick / Circle Pad thumbsticks, and action buttons) and resolves screen coordinates.
final class ManicSkinOverlayView: UIView {
    struct Configuration: Equatable {
        var skin: ManicSkin?
        var swapScreens: Bool = false
        var flexPreset: FlexScreenPreset = .skinDefault
        var flexScale: CGFloat = 1.0
        var flexGap: CGFloat = 0.0
        var flexOffsetY: CGFloat = 0.0
        var buttonsHidden: Bool = false
        var buttonsOpacity: CGFloat = 1.0
        var skinOpacity: CGFloat = 1.0
        var hapticStrength: Int = 2
        var stickDeadzone: CGFloat = 0.08
    }

    enum ActionKind: Hashable {
        case menu
        case flex
        case swapScreens
        case fastForward
        case quickSave
        case quickLoad
    }

    private enum EntryKind {
        case button(AZButton, canSlide: Bool)
        case dpad
        case stick(AZStick, knobSize: CGSize)
        case action(ActionKind)
    }

    private final class EntryView {
        let item: ManicSkinItem
        let kind: EntryKind
        let container: UIView
        let imageView: UIImageView?
        let knobView: UIImageView?
        let highlightView: UIView
        var drawFrame: CGRect = .zero
        var hitFrame: CGRect = .zero
        var isPressed: Bool = false {
            didSet {
                guard isPressed != oldValue else { return }
                updateVisualState()
            }
        }

        init(item: ManicSkinItem, kind: EntryKind, imageView: UIImageView?, knobView: UIImageView?) {
            self.item = item
            self.kind = kind
            self.container = UIView()
            self.container.isUserInteractionEnabled = false
            self.imageView = imageView
            self.knobView = knobView
            self.highlightView = UIView()
            self.highlightView.isUserInteractionEnabled = false
            self.highlightView.backgroundColor = UIColor.white.withAlphaComponent(0.24)
            self.highlightView.isHidden = true

            if let imageView {
                imageView.isUserInteractionEnabled = false
                imageView.contentMode = .scaleToFill
                container.addSubview(imageView)
            }
            if imageView == nil && knobView == nil {
                container.addSubview(highlightView)
            }
            if let knobView {
                knobView.isUserInteractionEnabled = false
                knobView.contentMode = .scaleToFill
                container.addSubview(knobView)
            }
        }

        private func updateVisualState() {
            switch kind {
            case .stick:
                knobView?.alpha = isPressed ? 0.85 : 1.0
            case .button, .dpad, .action:
                if let iv = imageView {
                    iv.alpha = isPressed ? 0.65 : 1.0
                    iv.transform = isPressed ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
                } else {
                    highlightView.isHidden = !isPressed
                }
            }
        }
    }

    var onAction: ((ActionKind) -> Void)?
    var onLayoutChanged: ((ManicSkinLayout.Resolved?) -> Void)?

    private var config = Configuration()
    private let backgroundView: UIImageView = {
        let v = UIImageView()
        v.contentMode = .scaleToFill
        v.isUserInteractionEnabled = false
        return v
    }()
    private let controlsContainer: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()

    private var activeRepresentation: ManicSkinRepresentation?
    private var lastLayoutKey: String = ""
    private var resolvedLayout: ManicSkinLayout.Resolved?
    private var entries: [EntryView] = []

    private var touchEntry: [ObjectIdentifier: Int] = [:]
    private var touchPoint: [ObjectIdentifier: CGPoint] = [:]
    private var pressedButtons = Set<UInt32>()

    private var softHaptic = UIImpactFeedbackGenerator(style: .soft)
    private var mediumHaptic = UIImpactFeedbackGenerator(style: .medium)
    private var heavyHaptic = UIImpactFeedbackGenerator(style: .heavy)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        addSubview(backgroundView)
        addSubview(controlsContainer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var currentResolvedLayout: ManicSkinLayout.Resolved? { resolvedLayout }

    var visibleQuickActions: Set<ActionKind> {
        guard !isHidden, !controlsContainer.isHidden, controlsContainer.alpha > 0.01 else { return [] }
        return Set(entries.compactMap { entry -> ActionKind? in
            guard entry.drawFrame.intersects(bounds), entry.hitFrame.intersects(bounds),
                  case .action(let action) = entry.kind else { return nil }
            return action == .quickSave || action == .quickLoad ? action : nil
        })
    }

    var hasVisibleMenuButton: Bool {
        guard !isHidden, !controlsContainer.isHidden else { return false }
        return entries.contains {
            if case .action(.menu) = $0.kind { return true }
            return false
        }
    }

    func apply(configuration: Configuration) {
        let skinChanged = config.skin?.id != configuration.skin?.id
            || config.skin?.directoryURL != configuration.skin?.directoryURL
        let layoutAffectingChanged = skinChanged
            || config.swapScreens != configuration.swapScreens
            || config.flexPreset != configuration.flexPreset
            || config.flexScale != configuration.flexScale
            || config.flexGap != configuration.flexGap
            || config.flexOffsetY != configuration.flexOffsetY
            || config.buttonsHidden != configuration.buttonsHidden
        config = configuration

        if skinChanged {
            releaseAll()
            lastLayoutKey = ""
        }
        if configuration.buttonsHidden {
            releaseAll()
        }
        applyOpacity()
        if layoutAffectingChanged {
            setNeedsLayout()
        }
    }

    func releaseAll() {
        touchEntry.removeAll()
        touchPoint.removeAll()
        for raw in pressedButtons {
            az_button(AZButton(rawValue: raw), false)
        }
        pressedButtons.removeAll()
        az_stick(AZ_STICK_CIRCLE_PAD, 0, 0)
        az_stick(AZ_STICK_C_STICK, 0, 0)
        for e in entries {
            e.isPressed = false
            if case .stick = e.kind {
                e.knobView?.center = CGPoint(x: e.drawFrame.width / 2, y: e.drawFrame.height / 2)
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        controlsContainer.frame = bounds
        guard bounds.width > 0, bounds.height > 0, let skin = config.skin else {
            resolvedLayout = nil
            backgroundView.image = nil
            clearEntries()
            onLayoutChanged?(nil)
            return
        }

        let isLandscape = bounds.width > bounds.height
        let idiom = traitCollection.userInterfaceIdiom
        let isEdgeToEdge = safeAreaInsets.bottom > 0 || safeAreaInsets.left > 0
        guard let rep = skin.representation(for: idiom, isLandscape: isLandscape, isEdgeToEdge: isEdgeToEdge) else {
            resolvedLayout = nil
            backgroundView.image = nil
            clearEntries()
            onLayoutChanged?(nil)
            return
        }

        let resolved = ManicSkinLayout.resolve(
            skin: skin,
            rep: rep,
            containerBounds: bounds,
            safeArea: safeAreaInsets,
            swapScreens: config.swapScreens,
            flexPreset: config.flexPreset,
            flexScale: config.flexScale,
            flexGap: config.flexGap,
            flexOffsetY: config.flexOffsetY,
            buttonsHidden: config.buttonsHidden
        )
        resolvedLayout = resolved

        let scale = max(1, window?.windowScene?.screen.nativeScale ?? UIScreen.main.scale)
        let layoutKey = "\(skin.id)|\(Int(bounds.width))x\(Int(bounds.height))|\(isLandscape)|\(isEdgeToEdge)|\(Int(scale))"
        if layoutKey != lastLayoutKey || activeRepresentation != rep {
            lastLayoutKey = layoutKey
            activeRepresentation = rep
            rebuildViews(skin: skin, rep: rep, resolved: resolved, scale: scale)
        } else {
            positionViews(skin: skin, rep: rep, resolved: resolved, scale: scale)
        }

        applyOpacity()
        onLayoutChanged?(resolved)
    }

    private func applyOpacity() {
        let hideControls = config.buttonsHidden
        controlsContainer.isHidden = hideControls
        let isFlexOrTranslucent = (config.skin?.isFlex == true) || (activeRepresentation?.translucent == true)
        backgroundView.isHidden = hideControls && (config.skin?.isFlex == true)
        backgroundView.alpha = isFlexOrTranslucent ? config.buttonsOpacity : config.skinOpacity
        controlsContainer.alpha = config.buttonsOpacity
    }

    private func clearEntries() {
        releaseAll()
        entries.forEach { $0.container.removeFromSuperview() }
        entries.removeAll()
    }

    private func rebuildViews(skin: ManicSkin, rep: ManicSkinRepresentation, resolved: ManicSkinLayout.Resolved, scale: CGFloat) {
        clearEntries()

        if let bgName = rep.assets?.primaryName {
            backgroundView.frame = resolved.skinFrame
            backgroundView.image = ManicSkinRenderer.shared.image(
                named: bgName, in: skin.directoryURL, pointSize: resolved.skinFrame.size, scale: scale
            )
        } else {
            backgroundView.image = nil
        }

        for item in rep.items {
            guard let kind = classify(item: item) else { continue }
            var assetIV: UIImageView?
            if item.asset?.primaryName != nil {
                assetIV = UIImageView()
            }
            var knobIV: UIImageView?
            if case .stick = kind {
                knobIV = UIImageView()
            }
            let entry = EntryView(item: item, kind: kind, imageView: assetIV, knobView: knobIV)
            controlsContainer.addSubview(entry.container)
            entries.append(entry)
        }

        positionViews(skin: skin, rep: rep, resolved: resolved, scale: scale)
    }

    private func positionViews(skin: ManicSkin, rep: ManicSkinRepresentation, resolved: ManicSkinLayout.Resolved, scale: CGFloat) {
        backgroundView.frame = resolved.skinFrame
        let sx = resolved.scaleX, sy = resolved.scaleY

        for entry in entries {
            let f = entry.item.frame.cgRect
            let drawFrame = CGRect(
                x: (resolved.skinFrame.minX + f.minX * sx).rounded(),
                y: (resolved.skinFrame.minY + f.minY * sy).rounded(),
                width: max(4, (f.width * sx).rounded()),
                height: max(4, (f.height * sy).rounded())
            )
            let edges = entry.item.extendedEdges ?? ManicSkinEdgeInsets()
            let hitFrame = CGRect(
                x: drawFrame.minX - edges.left * sx,
                y: drawFrame.minY - edges.top * sy,
                width: drawFrame.width + (edges.left + edges.right) * sx,
                height: drawFrame.height + (edges.top + edges.bottom) * sy
            )
            entry.drawFrame = drawFrame
            entry.hitFrame = hitFrame
            entry.container.frame = drawFrame

            if let iv = entry.imageView, let assetName = entry.item.asset?.primaryName {
                iv.frame = CGRect(origin: .zero, size: drawFrame.size)
                iv.image = ManicSkinRenderer.shared.image(
                    named: assetName, in: skin.directoryURL, pointSize: drawFrame.size, scale: scale
                )
            }
            if entry.imageView == nil && entry.knobView == nil {
                entry.highlightView.frame = CGRect(origin: .zero, size: drawFrame.size)
                entry.highlightView.layer.cornerRadius = min(drawFrame.width, drawFrame.height) * 0.28
            }
            if case .stick(_, let thumbSize) = entry.kind,
               let kv = entry.knobView,
               let stickName = entry.item.thumbstick?.name {
                let w = max(6, (thumbSize.width * sx).rounded())
                let h = max(6, (thumbSize.height * sy).rounded())
                kv.bounds = CGRect(origin: .zero, size: CGSize(width: w, height: h))
                kv.center = CGPoint(x: drawFrame.width / 2, y: drawFrame.height / 2)
                kv.image = ManicSkinRenderer.shared.image(
                    named: stickName, in: skin.directoryURL, pointSize: CGSize(width: w, height: h), scale: scale
                )
            }
        }
    }

    private func classify(item: ManicSkinItem) -> EntryKind? {
        switch item.inputs {
        case .mapped(let dict):
            let vals = Set(dict.values)
            if vals.contains("touchScreenX") || vals.contains("touchScreenY") {
                return nil
            }
            if vals.contains("leftThumbstickUp") || vals.contains("leftThumbstickRight") {
                let w = item.thumbstick?.width ?? item.frame.width
                let h = item.thumbstick?.height ?? item.frame.height
                return .stick(AZ_STICK_CIRCLE_PAD, knobSize: CGSize(width: w, height: h))
            }
            if vals.contains("rightThumbstickUp") || vals.contains("rightThumbstickRight") {
                let w = item.thumbstick?.width ?? item.frame.width
                let h = item.thumbstick?.height ?? item.frame.height
                return .stick(AZ_STICK_C_STICK, knobSize: CGSize(width: w, height: h))
            }
            if vals.contains("up") || vals.contains("down") || vals.contains("left") || vals.contains("right") {
                return .dpad
            }
            return nil
        case .buttons(let list):
            guard let first = list.first?.lowercased() else { return nil }
            switch first {
            case "a": return .button(AZ_BUTTON_A, canSlide: true)
            case "b": return .button(AZ_BUTTON_B, canSlide: true)
            case "x": return .button(AZ_BUTTON_X, canSlide: true)
            case "y": return .button(AZ_BUTTON_Y, canSlide: true)
            case "l", "l1": return .button(AZ_BUTTON_L, canSlide: false)
            case "r", "r1": return .button(AZ_BUTTON_R, canSlide: false)
            case "zl", "l2": return .button(AZ_BUTTON_ZL, canSlide: false)
            case "zr", "r2": return .button(AZ_BUTTON_ZR, canSlide: false)
            case "start": return .button(AZ_BUTTON_START, canSlide: false)
            case "select": return .button(AZ_BUTTON_SELECT, canSlide: false)
            case "home": return .button(AZ_BUTTON_HOME, canSlide: false)
            case "menu": return .action(.menu)
            case "flex": return .action(.flex)
            case "reversescreens", "swapscreens", "screen_swap": return .action(.swapScreens)
            case "fastforward", "togglefastforward": return .action(.fastForward)
            case "quicksave": return .action(.quickSave)
            case "quickload": return .action(.quickLoad)
            default: return nil
            }
        }
    }

    // MARK: - Hit testing & Multi-touch

    private func entryIndex(at point: CGPoint) -> Int? {
        // Iterate reversed so top-most controls win if extended hit rects touch
        for i in entries.indices.reversed() {
            if entries[i].hitFrame.contains(point) {
                return i
            }
        }
        return nil
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        !isHidden && !controlsContainer.isHidden && alpha > 0.01 && entryIndex(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            guard let idx = entryIndex(at: p) else { continue }
            touchEntry[ObjectIdentifier(t)] = idx
            touchPoint[ObjectIdentifier(t)] = p
        }
        updateInputs(triggerActionsFor: [])
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            guard let idx = touchEntry[id] else { continue }
            let p = t.location(in: self)
            touchPoint[id] = p
            if case .button(_, true) = entries[idx].kind,
               let newIdx = entryIndex(at: p),
               case .button(_, true) = entries[newIdx].kind {
                touchEntry[id] = newIdx
            }
        }
        updateInputs(triggerActionsFor: [])
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        var triggered: [ActionKind] = []
        for t in touches {
            let id = ObjectIdentifier(t)
            if let idx = touchEntry[id],
               case .action(let act) = entries[idx].kind,
               entries[idx].hitFrame.contains(t.location(in: self)) {
                triggered.append(act)
            }
            touchEntry.removeValue(forKey: id)
            touchPoint.removeValue(forKey: id)
        }
        updateInputs(triggerActionsFor: triggered)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let id = ObjectIdentifier(t)
            touchEntry.removeValue(forKey: id)
            touchPoint.removeValue(forKey: id)
        }
        updateInputs(triggerActionsFor: [])
    }

    private func updateInputs(triggerActionsFor actions: [ActionKind]) {
        var buttons = Set<UInt32>()
        var circleStick = CGPoint.zero
        var cStick = CGPoint.zero
        var circleActive = false
        var cStickActive = false

        for e in entries { e.isPressed = false }

        for (id, idx) in touchEntry {
            guard entries.indices.contains(idx), let p = touchPoint[id] else { continue }
            let e = entries[idx]
            switch e.kind {
            case .button(let b, _):
                buttons.insert(b.rawValue)
                e.isPressed = true

            case .action:
                e.isPressed = e.hitFrame.contains(p)

            case .dpad:
                let dx = p.x - e.drawFrame.midX
                let dy = p.y - e.drawFrame.midY
                let dead = min(e.drawFrame.width, e.drawFrame.height) * 0.12
                if hypot(dx, dy) > dead {
                    let twoPi = CGFloat.pi * 2
                    let angle = atan2(-dy, dx)
                    let norm = (angle + twoPi).truncatingRemainder(dividingBy: twoPi)
                    let sector = Int((norm + CGFloat.pi / 8) / (CGFloat.pi / 4)) % 8
                    let map: [[AZButton]] = [
                        [AZ_BUTTON_RIGHT], [AZ_BUTTON_RIGHT, AZ_BUTTON_UP], [AZ_BUTTON_UP],
                        [AZ_BUTTON_UP, AZ_BUTTON_LEFT], [AZ_BUTTON_LEFT],
                        [AZ_BUTTON_LEFT, AZ_BUTTON_DOWN], [AZ_BUTTON_DOWN],
                        [AZ_BUTTON_DOWN, AZ_BUTTON_RIGHT]
                    ]
                    map[sector].forEach { buttons.insert($0.rawValue) }
                    e.isPressed = true
                }

            case .stick(let stick, _):
                let radius = max(8, min(e.drawFrame.width, e.drawFrame.height) / 2)
                var dx = (p.x - e.drawFrame.midX) / radius
                var dy = (p.y - e.drawFrame.midY) / radius
                var len = hypot(dx, dy)
                if len > 1 {
                    dx /= len; dy /= len; len = 1
                }
                let maxTravel = radius * 0.55
                e.knobView?.center = CGPoint(
                    x: e.drawFrame.width / 2 + dx * maxTravel,
                    y: e.drawFrame.height / 2 + dy * maxTravel
                )
                e.isPressed = true
                let deadzone = config.stickDeadzone
                let outPoint: CGPoint
                if len <= deadzone {
                    outPoint = .zero
                } else {
                    let rescaled = (len - deadzone) / max(0.01, 1 - deadzone)
                    outPoint = CGPoint(x: (dx / len) * rescaled, y: (-dy / len) * rescaled)
                }
                if stick == AZ_STICK_CIRCLE_PAD {
                    circleStick = outPoint
                    circleActive = true
                } else {
                    cStick = outPoint
                    cStickActive = true
                }
            }
        }

        if !circleActive {
            for e in entries {
                if case .stick(AZ_STICK_CIRCLE_PAD, _) = e.kind {
                    e.knobView?.center = CGPoint(x: e.drawFrame.width / 2, y: e.drawFrame.height / 2)
                }
            }
        }
        if !cStickActive {
            for e in entries {
                if case .stick(AZ_STICK_C_STICK, _) = e.kind {
                    e.knobView?.center = CGPoint(x: e.drawFrame.width / 2, y: e.drawFrame.height / 2)
                }
            }
        }

        let newlyPressed = buttons.subtracting(pressedButtons)
        for raw in buttons.symmetricDifference(pressedButtons) {
            az_button(AZButton(rawValue: raw), buttons.contains(raw))
        }
        if !newlyPressed.isEmpty { fireHaptic() }
        pressedButtons = buttons

        az_stick(AZ_STICK_CIRCLE_PAD, Float(circleStick.x), Float(circleStick.y))
        az_stick(AZ_STICK_C_STICK, Float(cStick.x), Float(cStick.y))

        for act in actions {
            fireHaptic()
            onAction?(act)
        }
    }

    private func fireHaptic() {
        switch config.hapticStrength {
        case 1: softHaptic.impactOccurred(intensity: 0.45)
        case 2: mediumHaptic.impactOccurred(intensity: 0.65)
        case 3: heavyHaptic.impactOccurred(intensity: 0.95)
        default: break
        }
    }
}

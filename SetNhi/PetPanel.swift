import AppKit

/// Transparent window that carries the robot, its speech bubble and effects.
class PetPanel: NSPanel {
    let touch = TouchView(frame: .zero)
    static let cellPoints: CGFloat = 120
    /// Height of the ground line inside a cell, as a fraction from the bottom.
    static let groundFraction: CGFloat = 0.20
    private let stage = CALayer()               // the character alone, so that it can be hidden behind a window
    private let body = CALayer()
    private let ghost = CALayer()               // the last picture, fading out when the animation changes
    private var ghostUntil = 0.0
    private let bubble = SpeechBubble()
    private var fxLayers: [CALayer] = []
    private var shown: SpriteCell?
    private var spriteScale: CGFloat = 1
    /// Ground line inside the window; the room below holds dust and a flipped bubble.
    private let groundY: CGFloat = 84
    var ground: CGFloat { groundY }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 440, height: 300),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let view = touch
        view.wantsLayer = true
        contentView = view
        for layer in [body, ghost] {
            layer.minificationFilter = .linear
            layer.anchorPoint = CGPoint(x: 0.5, y: Self.groundFraction)
            stage.addSublayer(layer)
        }
        ghost.zPosition = 0.1
        ghost.opacity = 0
        view.layer?.addSublayer(stage)
        bubble.layer.zPosition = 10
        view.layer?.addSublayer(bubble.layer)
        setScale(1)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // He may walk partly off-screen; do not let AppKit push the window back.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func setScale(_ scale: CGFloat) {
        shown = nil                             // the sheets come in a new size
        spriteScale = scale
        let cell = Self.cellPoints * scale
        setContentSize(NSSize(width: max(440, cell * 2.6), height: groundY + cell + 90))
        withoutAnimation {
            stage.frame = CGRect(origin: .zero, size: frame.size)
            for layer in [body, ghost] {
                layer.bounds = CGRect(x: 0, y: 0, width: cell, height: cell)
                layer.position = CGPoint(x: frame.width / 2, y: groundY)
            }
        }
    }

    /// Draws one tick of the simulation.
    func render(_ brain: Drawable) {
        // Snap to device pixels to keep the sprite crisp.
        let px = backingScaleFactor
        let feet = CGPoint(x: brain.position.x, y: brain.position.y + brain.lift)
        let origin = NSPoint(x: ((feet.x - frame.width / 2) * px).rounded() / px, y: ((feet.y - groundY) * px).rounded() / px)
        withoutAnimation {
            if origin != frame.origin { setFrameOrigin(origin) }
            showSprite(brain)
            draw(curtain: brain.curtain)
            showFX(brain.fx)
            placeBubble(feet: feet)
        }
        // On its way off a text field it does not hide what is there.
        let alpha: CGFloat = Self.isCamouflaged ? 0 : brain.isDodging ? 0.3 : 1
        if alphaValue != alpha { alphaValue = alpha }
    }

    /// Nobody can be seen, because the user is taking a screenshot.
    static var isCamouflaged = false {
        didSet {
            guard isCamouflaged != oldValue else { return }
            for window in NSApp.windows where window is PetPanel || window is GhostPanel || window is BallPanel { window.alphaValue = isCamouflaged ? 0 : 1 }
        }
    }

    /// Text fields on the screen, which a bubble must not cover.
    static var fields: [CGRect] = []

    /// Beginning of the names of this character's sheets.
    var sheetPrefix: String { "" }

    private func showSprite(_ brain: Drawable) {
        let cell = brain.cell, y = brain.squash, x = brain.turn / y.squareRoot()
        let ready = shown?.sheet == cell.sheet || SheetStore.shared.sheet(sheetPrefix + cell.sheet) != nil
        let mirrored = ready ? cell.mirrored : shown?.mirrored ?? cell.mirrored
        let before = body.transform
        body.transform = CATransform3DScale(CATransform3DMakeRotation(brain.lean, 0, 0, 1), mirrored ? -x : x, y, 1)
        if shown == cell || !ready { return }
        if shown?.sheet != cell.sheet || body.contents == nil {
            // Not decoded yet: the last picture stays for a frame or two.
            guard let image = SheetStore.shared.sheet(sheetPrefix + cell.sheet) else { return }
            if shown != nil, brain.turn == 1 { fade(from: before) }
            body.contents = image
        }
        let w = 1 / CGFloat(cell.frames), h = 1 / CGFloat(cell.rows)
        body.contentsRect = CGRect(x: CGFloat(cell.frame) * w, y: 1 - CGFloat(cell.row + 1) * h, width: w, height: h)
        shown = cell
    }

    /// Softens the change to another animation: the old picture stays on top for a moment.
    private func fade(from transform: CATransform3D) {
        ghost.contents = body.contents
        ghost.contentsRect = body.contentsRect
        ghost.transform = transform
        let out = CABasicAnimation(keyPath: "opacity")
        out.fromValue = 1
        out.toValue = 0
        out.duration = 0.09
        ghost.add(out, forKey: "fade")
        ghostUntil = CACurrentMediaTime() + 0.15
    }

    /// Hides what is below a height on the screen.
    private func draw(curtain: CGFloat?) {
        if ghostUntil > 0, CACurrentMediaTime() > ghostUntil { ghostUntil = 0; ghost.contents = nil }
        guard let curtain else { if stage.mask != nil { stage.mask = nil }; return }
        let mask = stage.mask ?? CALayer()
        mask.backgroundColor = .black
        let y = min(max(curtain - frame.minY, 0), frame.height)
        mask.frame = CGRect(x: 0, y: y, width: frame.width, height: frame.height - y)
        if stage.mask == nil { stage.mask = mask }
    }

    private func showFX(_ fx: FX) {
        while fxLayers.count < fx.particles.count {
            let layer = CALayer()
            layer.minificationFilter = .linear
            contentView?.layer?.addSublayer(layer)
            fxLayers.append(layer)
        }
        for (i, layer) in fxLayers.enumerated() {
            guard i < fx.particles.count else { layer.isHidden = true; continue }
            let p = fx.particles[i]
            layer.isHidden = false
            Stills.show(p.kind, in: layer)
            layer.bounds = CGRect(x: 0, y: 0, width: p.drawSize, height: p.drawSize)
            layer.position = CGPoint(x: p.drawX - frame.minX, y: p.position.y - frame.minY)
            layer.opacity = Float(p.opacity)
            layer.transform = CATransform3DMakeRotation(p.angle, 0, 0, 1)
            layer.zPosition = p.kind == .dust && !p.front ? -1 : 1
        }
    }

    /// Clicks pass through to whatever is below, except while the cursor is on the robot.
    func letThrough(_ passThrough: Bool) {
        if ignoresMouseEvents != passThrough { ignoresMouseEvents = passThrough }
    }

    // MARK: Speech

    func hush() { bubble.hide() }

    func say(_ text: String) {
        bubble.show(text, contentsScale: backingScaleFactor)
        withoutAnimation { placeBubble(feet: CGPoint(x: frame.midX, y: frame.minY + groundY)) }
    }

    /// Above the head, or below the feet when there is no room; always inside the screen horizontally.
    private func placeBubble(feet: CGPoint) {
        guard bubble.isVisible else { return }
        let tip = 86 * spriteScale
        let area = (NSScreen.screens.first { $0.frame.contains(feet) } ?? screen)?.visibleFrame
        var shift: CGFloat = 0, below = false
        if let area {
            let half = bubble.size.width / 2 + 6
            shift = max(0, area.minX + half - feet.x) - max(0, feet.x + half - area.maxX)
            below = feet.y + tip + bubble.size.height + 4 > area.maxY
        }
        if !Self.fields.isEmpty {
            func covers(_ below: Bool) -> Bool {
                let r = CGRect(x: feet.x + shift - bubble.size.width / 2, y: below ? feet.y - 12 - bubble.size.height : feet.y + tip, width: bubble.size.width, height: bubble.size.height)
                return Self.fields.contains { $0.intersects(r) }
            }
            // With no room on either side the words wait until there is some.
            if covers(below) { if covers(!below) { return bubble.wait() }; below.toggle() }
        }
        bubble.place(tip: CGPoint(x: frame.width / 2, y: groundY + (below ? -12 : tip)), shift: shift, below: below)
        bubble.pop()
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}

/// Turns mouse events on the robot into picking up, dropping, poking and opening the control panel.
final class TouchView: NSView {
    var onPickUp: () -> Void = {}
    var onLetGo: () -> Void = {}
    var onPoke: () -> Void = {}
    var onMenu: () -> Void = {}
    /// Files dropped on the robot. Setting it makes the view accept them.
    var onDrop: (([URL]) -> Void)? { didSet { if onDrop == nil { unregisterDraggedTypes() } else { registerForDraggedTypes([.fileURL]) } } }
    private(set) var isPressed = false
    private var pressedAt = CGPoint.zero
    private var isDragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { onMenu(); return }
        isPressed = true
        isDragging = false
        pressedAt = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        guard isPressed, !isDragging, hypot(p.x - pressedAt.x, p.y - pressedAt.y) > 4 else { return }
        isDragging = true
        onPickUp()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { onDrop == nil ? [] : .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { onDrop == nil ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard let onDrop, !files.isEmpty else { return false }
        onDrop(files)
        return true
    }

    override func mouseUp(with event: NSEvent) { finish() }
    override func rightMouseUp(with event: NSEvent) { onMenu() }

    /// Also called when the button turns out to be up although no mouse-up arrived.
    func finish() {
        guard isPressed else { return }
        isPressed = false
        if isDragging { isDragging = false; onLetGo() } else { onPoke() }
    }
}

/// Comic-style bubble in the same navy-outline-and-pale-rim look as the sprites.
final class SpeechBubble {
    let layer = CALayer()                       // origin = tip of the tail
    private let shape = CAShapeLayer()
    private let text = CATextLayer()
    private var expiry: Timer?
    private(set) var isVisible = false
    private var isWaiting = true                // has words, but no place to show them yet
    private(set) var size = CGSize.zero         // including the tail
    private var layout: (shift: CGFloat, below: Bool)?

    private static let tail: CGFloat = 9
    private static let font: NSFont = {
        let base = NSFont.systemFont(ofSize: 13, weight: .bold)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 13) } ?? base
    }()

    init() {
        shape.fillColor = NSColor(red: 0.95, green: 0.985, blue: 1, alpha: 1).cgColor
        shape.strokeColor = NSColor(red: 0.05, green: 0.08, blue: 0.24, alpha: 1).cgColor
        shape.lineWidth = 2
        shape.lineJoin = .round
        shape.shadowColor = NSColor(red: 0.02, green: 0.05, blue: 0.2, alpha: 1).cgColor
        shape.shadowOpacity = 0.28
        shape.shadowRadius = 4
        shape.shadowOffset = CGSize(width: 0, height: -2)
        text.foregroundColor = NSColor(red: 0.06, green: 0.10, blue: 0.28, alpha: 1).cgColor
        text.alignmentMode = .center
        text.isWrapped = true
        text.font = Self.font
        text.fontSize = Self.font.pointSize
        layer.addSublayer(shape)
        layer.addSublayer(text)
        layer.opacity = 0
    }

    func show(_ string: String, contentsScale: CGFloat) {
        let bounds = (string as NSString).boundingRect(with: NSSize(width: 190, height: 60), options: [.usesLineFragmentOrigin],
                                                       attributes: [.font: Self.font])
        size = CGSize(width: max(46, ceil(bounds.width) + 28), height: ceil(bounds.height) + 14 + Self.tail)
        text.contentsScale = contentsScale
        text.string = string
        layout = nil
        isVisible = true
        isWaiting = true
        expiry?.invalidate()
        let timer = Timer(timeInterval: 1.6 + 0.045 * Double(string.count), repeats: false) { [weak self] _ in self?.hide() }
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }

    func place(tip: CGPoint, shift: CGFloat, below: Bool) {
        layer.position = tip
        if let layout, layout == (shift, below) { return }
        layout = (shift, below)
        let tail = Self.tail, r: CGFloat = 13
        let body = CGRect(x: -size.width / 2 + shift, y: below ? -size.height : tail, width: size.width, height: size.height - tail)
        // Keep the tail on the straight part of the edge.
        let limit = size.width / 2 - r - 7
        let foot = shift + min(max(-shift, -limit), limit)
        let path = CGMutablePath()
        let near = below ? body.maxY : body.minY, far = below ? body.minY : body.maxY
        path.move(to: CGPoint(x: foot - 7, y: near))
        path.addLine(to: CGPoint(x: foot - 1, y: 0))
        path.addLine(to: CGPoint(x: foot + 7, y: near))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: near), tangent2End: CGPoint(x: body.maxX, y: far), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: far), tangent2End: CGPoint(x: body.minX, y: far), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: far), tangent2End: CGPoint(x: body.minX, y: near), radius: r)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: near), tangent2End: CGPoint(x: foot, y: near), radius: r)
        path.closeSubpath()
        shape.path = path
        shape.shadowPath = path
        text.frame = body.insetBy(dx: 8, dy: 7).offsetBy(dx: 0, dy: 0.5)
    }

    func wait() {
        isWaiting = true
        layer.opacity = 0
    }

    /// Shows the words that have waited for their place, and does nothing while they are out.
    func pop() {
        guard isWaiting else { return }
        isWaiting = false
        layer.opacity = 1
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = 0.2
        spring.toValue = 1
        spring.stiffness = 420
        spring.damping = 17
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "pop")
    }

    func hide() {
        isVisible = false
        layer.opacity = 0
    }
}

import AppKit

/// Window of the corgi or the cat: also shows what it carries, lightning while it is being shocked, and how a fight stands.
final class AnimalPanel: PetPanel {
    private let species: Species
    private let prop = CALayer()
    private let lightning = Lightning(arcs: 4)
    private let ring: Ring
    private let pips = Pips()

    init(species: Species) {
        self.species = species
        ring = Ring(color: species == .cat ? NSColor(red: 1, green: 0.62, blue: 0.85, alpha: 1) : NSColor(red: 0.62, green: 0.92, blue: 1, alpha: 1))
        super.init()
        prop.minificationFilter = .linear
        prop.isHidden = true
        contentView?.layer?.addSublayer(prop)
        if let layer = contentView?.layer { lightning.add(to: layer); ring.add(to: layer); pips.add(to: layer) }
    }

    override var sheetPrefix: String { species.prefix }

    func render(_ brain: PetBrain, now: Double) {
        super.render(brain)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        show(brain.prop)
        let middle = CGPoint(x: frame.width / 2, y: ground + 34 * brain.scale)
        lightning.update(charge: brain.trick == .zapped || brain.isMorphing ? 1 : brain.isHero ? 0.25 : 0, scale: brain.scale * 0.85, middle: middle, now: now)
        pips.show(brain.hearts, at: CGPoint(x: frame.width / 2, y: ground - 5), scale: brain.scale)
        CATransaction.commit()
        ring.update(count: brain.flashes, at: middle, scale: brain.scale * 1.15)
    }

    private func show(_ item: Prop?) {
        prop.isHidden = item == nil
        guard let item else { return }
        Stills.show(item.kind, in: prop)
        prop.bounds = CGRect(x: 0, y: 0, width: item.size, height: item.size)
        prop.position = CGPoint(x: item.position.x - frame.minX, y: item.position.y - frame.minY)
        prop.transform = CATransform3DMakeRotation(item.angle, 0, 0, 1)
        prop.zPosition = item.behind ? -0.5 : 0.5
    }

    /// Clicks pass through, except while the cursor is on an animal that can be picked up.
    func updateTouch(_ brain: PetBrain, mouse: CGPoint, buttons: Int) {
        letThrough(!(touch.isPressed || (brain.roams && !brain.isCarrying && buttons == 0 && brain.isTouching(mouse))))
    }
}

/// Small window for the ball and its shadow.
final class BallPanel: NSPanel {
    let touch = TouchView(frame: .zero)
    private let image = CALayer()
    private let shadow = CAShapeLayer()
    private let floor: CGFloat = 40

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 160, height: 300), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        touch.wantsLayer = true
        contentView = touch
        shadow.fillColor = NSColor(red: 0.12, green: 0.08, blue: 0.10, alpha: 1).cgColor
        Stills.show(.ball, in: image)
        image.minificationFilter = .linear
        touch.layer?.addSublayer(shadow)
        touch.layer?.addSublayer(image)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func render(_ ball: Ball, mouse: CGPoint, buttons: Int) {
        let passThrough = !(touch.isPressed || (buttons == 0 && ball.isTouching(mouse)))
        if ignoresMouseEvents != passThrough { ignoresMouseEvents = passThrough }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let px = backingScaleFactor, lift = min(ball.height, 220)
        let origin = NSPoint(x: ((ball.position.x - frame.width / 2) * px).rounded() / px, y: ((ball.position.y + ball.height - lift - floor) * px).rounded() / px)
        if origin != frame.origin { setFrameOrigin(origin) }
        touch.layer?.isHidden = ball.inMouth
        // The icon has a rim around the ball itself.
        let r = ball.radius, side = r * 3.6, fade = max(0.25, 1 - lift / 200)
        image.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        image.position = CGPoint(x: frame.width / 2, y: floor + lift + r)
        image.transform = CATransform3DMakeRotation(ball.angle, 0, 0, 1)
        shadow.opacity = Float(0.26 * fade)
        shadow.path = CGPath(ellipseIn: CGRect(x: -r * 1.05 * fade, y: -r * 0.4 * fade, width: r * 2.1 * fade, height: r * 0.8 * fade), transform: nil)
        shadow.position = CGPoint(x: frame.width / 2, y: floor + 1)
    }
}

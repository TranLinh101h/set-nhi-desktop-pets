import AppKit

/// A transparent window that never takes a click.
class GhostPanel: NSPanel {
    let host = CALayer()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        contentView = view
        view.layer?.addSublayer(host)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func place(_ next: CGRect) {
        if frame.size != next.size { setFrame(next, display: false) } else if frame.origin != next.origin { setFrameOrigin(next.origin) }
    }
}

/// Window of one toy: the cup, the laser dot, a lucky envelope.
final class ToyPanel: GhostPanel {
    private let icon = CALayer()

    override init() {
        super.init()
        icon.minificationFilter = .linear
        host.addSublayer(icon)
    }

    func render(_ toy: Toy) {
        let px = backingScaleFactor, side = (max(24, toy.size) * 1.5).rounded(.up)
        place(CGRect(x: ((toy.position.x - side / 2) * px).rounded() / px, y: ((toy.position.y - side / 2) * px).rounded() / px, width: side, height: side))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        Stills.show(toy.kind, in: icon)
        icon.bounds = CGRect(x: 0, y: 0, width: toy.size, height: toy.size)
        icon.position = CGPoint(x: side / 2, y: side / 2)
        icon.transform = CATransform3DMakeRotation(toy.angle, 0, 0, 1)
        icon.opacity = Float(toy.opacity)
        CATransaction.commit()
    }
}

/// The rope of a tug of war, with a red mark that shows who is winning, or one for skipping.
final class RopePanel: GhostPanel {
    private let outline = CAShapeLayer(), rope = CAShapeLayer(), mark = CAShapeLayer()

    override init() {
        super.init()
        for (layer, color) in [(outline, NSColor(red: 0.36, green: 0.19, blue: 0.12, alpha: 1)), (rope, NSColor(red: 0.93, green: 0.76, blue: 0.48, alpha: 1)), (mark, NSColor(red: 0.95, green: 0.28, blue: 0.28, alpha: 1))] {
            layer.fillColor = nil
            layer.strokeColor = color.cgColor
            layer.lineCap = .round
            host.addSublayer(layer)
        }
    }

    func render(_ item: Rope, scale: CGFloat) {
        let low = min(item.from.y, item.to.y) + min(0, item.bow), high = max(item.from.y, item.to.y) + max(0, item.bow)
        let box = CGRect(x: min(item.from.x, item.to.x), y: low, width: abs(item.to.x - item.from.x), height: high - low).insetBy(dx: -24, dy: -24).integral
        place(box)
        let a = CGPoint(x: item.from.x - box.minX, y: item.from.y - box.minY), b = CGPoint(x: item.to.x - box.minX, y: item.to.y - box.minY), thick = max(2.5, 5 * scale)
        let path = CGMutablePath(), knot = CGMutablePath()
        path.move(to: a)
        if item.bow == 0 { path.addLine(to: b) } else {
            // The control points lie further out than the curve gets.
            let y = item.bow * 4 / 3
            path.addCurve(to: b, control1: CGPoint(x: a.x + (b.x - a.x) * 0.22, y: a.y + y), control2: CGPoint(x: a.x + (b.x - a.x) * 0.78, y: b.y + y))
        }
        if let at = item.knot {
            let k = CGPoint(x: a.x + (b.x - a.x) * at, y: a.y + (b.y - a.y) * at)
            knot.move(to: CGPoint(x: k.x, y: k.y + thick))
            knot.addLine(to: CGPoint(x: k.x, y: k.y - thick * 1.8))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.path = path
        outline.lineWidth = thick + 3
        rope.path = path
        rope.lineWidth = thick
        rope.lineDashPattern = [NSNumber(value: Double(thick * 1.6)), NSNumber(value: Double(thick * 1.1))]
        mark.path = knot
        mark.lineWidth = thick * 1.2
        CATransaction.commit()
    }
}

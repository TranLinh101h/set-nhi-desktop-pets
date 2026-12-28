import AppKit
import ImageIO

/// Jagged arcs hugging an ellipse around a body, now and then behind it.
final class Lightning {
    private struct Arc { let glow = CAShapeLayer(), core = CAShapeLayer(); var until = 0.0 }
    private var arcs: [Arc]

    init(arcs count: Int) {
        arcs = (0..<count).map { _ in Arc() }
        for arc in arcs {
            for (layer, color) in [(arc.glow, NSColor(red: 0.20, green: 0.62, blue: 1, alpha: 0.42)), (arc.core, NSColor(red: 0.80, green: 0.97, blue: 1, alpha: 1))] {
                layer.fillColor = nil
                layer.strokeColor = color.cgColor
                layer.lineJoin = .round
                layer.lineCap = .round
                layer.isHidden = true
            }
        }
    }

    func add(to host: CALayer) { arcs.forEach { host.addSublayer($0.glow); host.addSublayer($0.core) } }

    /// Charge 0 = none, 1 = wild.
    func update(charge: CGFloat, scale: CGFloat, middle: CGPoint, now: Double) {
        for i in arcs.indices where now >= arcs[i].until || charge == 0 { strike(i, charge: charge, scale: scale, middle: middle, now: now) }
    }

    private func strike(_ i: Int, charge: CGFloat, scale: CGFloat, middle: CGPoint, now: Double) {
        arcs[i].until = now + .random(in: 0.07...0.17)
        let shows = charge > 0 && CGFloat.random(in: 0...1) < 0.25 + charge * 0.75 && CGFloat(i) < 1.5 + charge * 4
        let arc = arcs[i]
        arc.glow.isHidden = !shows
        arc.core.isHidden = !shows
        guard shows else { return }
        let path = CGMutablePath(), steps = 7
        let start = CGFloat.random(in: 0...(2 * .pi)), sweep = CGFloat.random(in: 0.7...(1.3 + charge)) * (Bool.random() ? 1 : -1)
        let rx = 39 * scale, ry = 46 * scale, jag = (3.5 + 5 * charge) * scale
        var points: [CGPoint] = []
        for k in 0...steps {
            let a = start + sweep * CGFloat(k) / CGFloat(steps), r = CGFloat.random(in: -jag...jag)
            points.append(CGPoint(x: middle.x + cos(a) * (rx + r), y: middle.y + sin(a) * (ry + r)))
        }
        path.addLines(between: points)
        // A small fork.
        let fork = points[Int.random(in: 2...4)], out = atan2(fork.y - middle.y, fork.x - middle.x) + .random(in: -0.7...0.7)
        path.move(to: fork)
        path.addLine(to: CGPoint(x: fork.x + cos(out) * 7 * scale, y: fork.y + sin(out) * 7 * scale))
        path.addLine(to: CGPoint(x: fork.x + cos(out + 0.5) * 14 * scale, y: fork.y + sin(out + 0.5) * 14 * scale))
        let depth: CGFloat = i % 3 == 0 ? -0.8 : 0.8, thick = max(0.6, min(scale, 1.3))
        for (layer, width) in [(arc.glow, CGFloat(6)), (arc.core, CGFloat(1.8))] {
            layer.path = path
            layer.lineWidth = width * thick
            layer.zPosition = depth
        }
    }
}

/// A ring of light that spreads and fades.
final class Ring {
    private let layer = CAShapeLayer()
    private var seen = 0

    init(color: NSColor) {
        layer.fillColor = nil
        layer.strokeColor = color.cgColor
        layer.lineWidth = 5
        layer.opacity = 0
        layer.zPosition = 2
    }

    func add(to host: CALayer) { host.addSublayer(layer) }

    /// Plays whenever the counter has moved on.
    func update(count: Int, at middle: CGPoint, scale: CGFloat) {
        if count > seen { play(at: middle, scale: scale) }
        seen = count
    }

    func play(at middle: CGPoint, scale: CGFloat, delay: Double = 0) {
        let r = 30 * scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        layer.position = middle
        CATransaction.commit()
        let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity")
        grow.fromValue = 0.3
        grow.toValue = 2.3
        fade.fromValue = 0.95
        fade.toValue = 0
        let both = CAAnimationGroup()
        both.animations = [grow, fade]
        both.duration = 0.55
        both.beginTime = CACurrentMediaTime() + delay
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(both, forKey: "ripple")
    }
}

/// A row of dots below a fighter, one for every hit it can still take.
final class Pips {
    private var dots: [CALayer] = []
    private weak var host: CALayer?
    private var shown: (hearts: Hearts?, scale: CGFloat, at: CGPoint)?

    func add(to host: CALayer) { self.host = host }

    func show(_ hearts: Hearts?, at middle: CGPoint, scale: CGFloat) {
        if let shown, shown.hearts == hearts, shown.scale == scale, shown.at == middle { return }
        shown = (hearts, scale, middle)
        let count = hearts?.of ?? 0
        while dots.count < count {
            let dot = CALayer()
            dot.borderColor = NSColor(red: 0.05, green: 0.08, blue: 0.24, alpha: 1).cgColor
            dot.borderWidth = 1.5
            dot.zPosition = 3
            host?.addSublayer(dot)
            dots.append(dot)
        }
        let side = max(6, 8 * scale)
        for (i, dot) in dots.enumerated() {
            dot.isHidden = i >= count
            guard let hearts, i < count else { continue }
            dot.cornerRadius = side / 2
            dot.frame = CGRect(x: middle.x + (CGFloat(i) - CGFloat(count - 1) / 2) * (side + 3) - side / 2, y: middle.y - side, width: side, height: side)
            dot.backgroundColor = (i < hearts.left ? NSColor(red: 1, green: 0.38, blue: 0.40, alpha: 1) : NSColor(white: 1, alpha: 0.7)).cgColor
        }
    }
}

/// The robot's window: lightning around him, and a flash when he transforms.
final class RobotPanel: PetPanel {
    private let lightning = Lightning(arcs: 5)
    private let ring = Ring(color: NSColor(red: 0.62, green: 0.92, blue: 1, alpha: 1))
    private let pips = Pips()
    private var flashed = false

    override init() {
        super.init()
        if let layer = contentView?.layer { lightning.add(to: layer); ring.add(to: layer); pips.add(to: layer) }
    }

    func render(_ brain: RobotBrain, now: Double) {
        super.render(brain)
        let middle = CGPoint(x: frame.width / 2, y: ground + 40 * brain.scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lightning.update(charge: brain.charge < 0.03 ? 0 : brain.charge, scale: brain.scale, middle: middle, now: now)
        pips.show(brain.hearts, at: CGPoint(x: frame.width / 2, y: ground - 5), scale: brain.scale)
        CATransaction.commit()
        if brain.isTransforming, !flashed { ring.play(at: middle, scale: brain.scale, delay: 0.2) }
        flashed = brain.isTransforming
        // The next form is known a moment before it shows.
        if let next = brain.upcoming { for anim in ["idle", "act", "move"] { SheetStore.shared.prepare("bot_\(next.rawValue)_\(anim)") } }
    }

    func updateTouch(_ brain: RobotBrain, mouse: CGPoint, buttons: Int) {
        letThrough(!(touch.isPressed || ((buttons == 0 || brain.isCarrying) && brain.isTouching(mouse))))
    }
}

/// The bug's window, with a pip for every hit it can still take.
final class FoePanel: PetPanel {
    private let pips = Pips()

    override init() {
        super.init()
        if let layer = contentView?.layer { pips.add(to: layer) }
    }

    func render(_ foe: Foe, scale: CGFloat) {
        super.render(foe)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pips.show(foe.isAlive && foe.turn >= 1 ? Hearts(left: foe.hits, of: 3) : nil, at: CGPoint(x: frame.width / 2, y: ground - 5), scale: scale)
        CATransaction.commit()
    }

    func updateTouch(_ foe: Foe, mouse: CGPoint, buttons: Int) { letThrough(!(touch.isPressed || (buttons == 0 && foe.isTouching(mouse)))) }
}

/// Window of a rogue office machine: rings when it makes a noise.
final class RoguePanel: PetPanel {
    private let pips = Pips()
    private let ring = Ring(color: NSColor(red: 1, green: 0.50, blue: 0.30, alpha: 1))

    override init() {
        super.init()
        if let layer = contentView?.layer { pips.add(to: layer); ring.add(to: layer) }
    }

    func render(_ rogue: Rogue) {
        super.render(rogue)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pips.show(rogue.isAlive ? Hearts(left: rogue.hits, of: rogue.kind.strength) : nil, at: CGPoint(x: frame.width / 2, y: ground - 5), scale: rogue.scale)
        CATransaction.commit()
        ring.update(count: rogue.flashes, at: CGPoint(x: frame.width / 2, y: ground + 50 * rogue.scale * rogue.size), scale: rogue.scale * 2)
    }

    func updateTouch(_ rogue: Rogue, mouse: CGPoint, buttons: Int) { letThrough(!(touch.isPressed || (buttons == 0 && rogue.isTouching(mouse)))) }
}

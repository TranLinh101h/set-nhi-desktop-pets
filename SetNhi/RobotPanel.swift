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

/// The robot's window: lightning around him, and a flash when he transforms.
final class RobotPanel: PetPanel {
    private let lightning = Lightning(arcs: 5)
    private let flash = CAShapeLayer()
    private var flashed = false

    override init() {
        super.init()
        if let layer = contentView?.layer { lightning.add(to: layer) }
        flash.fillColor = nil
        flash.strokeColor = NSColor(red: 0.62, green: 0.92, blue: 1, alpha: 1).cgColor
        flash.lineWidth = 5
        flash.opacity = 0
        flash.zPosition = 2
        contentView?.layer?.addSublayer(flash)
    }

    func render(_ brain: RobotBrain, now: Double) {
        super.render(brain)
        let middle = CGPoint(x: frame.width / 2, y: ground + 40 * brain.scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lightning.update(charge: brain.charge < 0.03 ? 0 : brain.charge, scale: brain.scale, middle: middle, now: now)
        CATransaction.commit()
        if brain.isTransforming, !flashed { ripple(at: middle, scale: brain.scale) }
        flashed = brain.isTransforming
    }

    private func ripple(at middle: CGPoint, scale: CGFloat) {
        let r = 30 * scale
        flash.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        flash.position = middle
        let grow = CABasicAnimation(keyPath: "transform.scale"), fade = CABasicAnimation(keyPath: "opacity")
        grow.fromValue = 0.3
        grow.toValue = 2.3
        fade.fromValue = 0.95
        fade.toValue = 0
        let both = CAAnimationGroup()
        both.animations = [grow, fade]
        both.duration = 0.55
        both.beginTime = CACurrentMediaTime() + 0.2
        both.timingFunction = CAMediaTimingFunction(name: .easeOut)
        flash.add(both, forKey: "ripple")
    }

    func updateTouch(_ brain: RobotBrain, mouse: CGPoint, buttons: Int) {
        letThrough(!(touch.isPressed || ((buttons == 0 || brain.isCarrying) && brain.isTouching(mouse))))
    }
}

/// The bug's window, with a pip for every hit it can still take.
final class FoePanel: PetPanel {
    private let pips = (0..<3).map { _ in CALayer() }

    override init() {
        super.init()
        for pip in pips {
            pip.borderColor = NSColor(red: 0.05, green: 0.08, blue: 0.24, alpha: 1).cgColor
            pip.borderWidth = 1.5
            contentView?.layer?.addSublayer(pip)
        }
    }

    func render(_ foe: Foe, scale: CGFloat) {
        super.render(foe)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let side = max(6, 8 * scale)
        for (i, pip) in pips.enumerated() {
            pip.isHidden = !foe.isAlive || foe.turn < 1
            pip.cornerRadius = side / 2
            pip.frame = CGRect(x: frame.width / 2 + (CGFloat(i) - 1) * (side + 3) - side / 2, y: ground - side - 5, width: side, height: side)
            pip.backgroundColor = (i < foe.hits ? NSColor(red: 1, green: 0.38, blue: 0.40, alpha: 1) : NSColor(white: 1, alpha: 0.7)).cgColor
        }
        CATransaction.commit()
    }

    func updateTouch(_ foe: Foe, mouse: CGPoint, buttons: Int) { letThrough(!(touch.isPressed || (buttons == 0 && foe.isTouching(mouse)))) }
}

/// Sheets of the robot, loaded when a form is first needed.
final class RobotSprites {
    static let shared = RobotSprites()
    private let cache = NSCache<NSString, CGImage>()
    static let cellPoints: CGFloat = 120
    /// Height of the ground line inside a cell, as a fraction from the bottom.
    static let groundFraction: CGFloat = 0.20
    private(set) lazy var fx: CGImage? = Self.load("fx")
    private init() { cache.totalCostLimit = 45 * 1024 * 1024 }

    func sheet(_ name: String) -> CGImage? {
        if let image = cache.object(forKey: name as NSString) { return image }
        guard let image = Self.load(name) else { return nil }
        cache.setObject(image, forKey: name as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    private static func load(_ name: String) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            NSLog("SetNhi: missing sprite sheet \(name).png")
            return nil
        }
        return image
    }

    func still(_ form: RobotForm, anim: RobotAnim = .idle, frame: Int = 0) -> CGImage? {
        guard let sheet = sheet("bot_\(form.rawValue)_\(anim.rawValue)") else { return nil }
        let w = sheet.width / anim.frames(form)
        return sheet.cropping(to: CGRect(x: frame % anim.frames(form) * w, y: 0, width: w, height: sheet.height / anim.rows))
    }
}

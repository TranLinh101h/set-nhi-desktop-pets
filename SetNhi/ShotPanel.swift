import AppKit

/// Click-through window over the whole screen for lightning shots and the explosions they cause.
/// Everything runs as Core Animation, and the window goes away when it is quiet.
final class ShotPanel: NSPanel {
    private let root = NSView()
    let canvas = CALayer()
    private var hideTimer: Timer?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        root.wantsLayer = true
        contentView = root
        root.layer?.addSublayer(canvas)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func fire(from: CGPoint, to: CGPoint, big: Bool, lineHeight: CGFloat) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(to) }) ?? NSScreen.main else { return }
        if frame != screen.frame { setFrame(screen.frame, display: false) }
        if !isVisible { orderFrontRegardless() }
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 1.6, repeats: false) { [weak self] _ in self?.orderOut(nil) }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
        draw(from: CGPoint(x: from.x - frame.minX, y: from.y - frame.minY), to: CGPoint(x: to.x - frame.minX, y: to.y - frame.minY), big: big, size: max(0.65, min(lineHeight / 20, 1.5)) * (big ? 1.7 : 1)) // fits the text that is hit
    }

    func draw(from a: CGPoint, to b: CGPoint, big: Bool, size: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        beam(from: a, to: b, size: size)
        ring(at: b, size: size)
        // Holding the key down must not flood the screen.
        guard (canvas.sublayers?.count ?? 0) < 110 else { return }
        for _ in 0..<(big ? 9 : 5) { spark(at: b, size: size) }
        for _ in 0..<(big ? 8 : 3) { letter(at: b, size: size) }
        if big { bang(at: b, size: size) }
    }

    private func add(_ layer: CALayer, lasting: Double, delay: Double = 0, _ animations: [CAAnimation]) {
        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = lasting
        group.beginTime = CACurrentMediaTime() + delay
        group.fillMode = .forwards
        layer.opacity = 0                       // unseen until its delay is over
        group.isRemovedOnCompletion = false
        canvas.addSublayer(layer)
        layer.add(group, forKey: "life")
        DispatchQueue.main.asyncAfter(deadline: .now() + lasting + delay + 0.03) { layer.removeFromSuperlayer() }
    }

    private func change(_ key: String, _ from: Any, _ to: Any, _ curve: CAMediaTimingFunctionName = .easeOut) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.timingFunction = CAMediaTimingFunction(name: curve)
        return animation
    }

    private func beam(from a: CGPoint, to b: CGPoint, size: CGFloat) {
        let length = hypot(b.x - a.x, b.y - a.y), steps = max(3, min(26, Int(length / 34)))
        let nx = -(b.y - a.y) / max(length, 1), ny = (b.x - a.x) / max(length, 1)
        let path = CGMutablePath()
        path.move(to: a)
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps), off = i == steps ? 0 : CGFloat.random(in: -9...9) * size
            path.addLine(to: CGPoint(x: a.x + (b.x - a.x) * t + nx * off, y: a.y + (b.y - a.y) * t + ny * off))
        }
        for (width, color) in [(CGFloat(9), NSColor(red: 0.20, green: 0.62, blue: 1, alpha: 0.45)), (CGFloat(2.6), NSColor(red: 0.85, green: 0.98, blue: 1, alpha: 1))] {
            let line = CAShapeLayer()
            line.path = path
            line.fillColor = nil
            line.strokeColor = color.cgColor
            line.lineWidth = width * size
            line.lineCap = .round
            line.lineJoin = .round
            add(line, lasting: 0.20, [change("strokeEnd", 0.25, 1), change("strokeStart", 0, 0.75, .easeIn), change("opacity", 1, 0, .easeIn)])
        }
    }

    private func ring(at p: CGPoint, size: CGFloat) {
        for (radius, delay, color) in [(CGFloat(15), 0.06, NSColor(red: 0.55, green: 0.92, blue: 1, alpha: 1)), (CGFloat(9), 0.05, NSColor(red: 1, green: 0.86, blue: 0.40, alpha: 1))] {
            let ring = CAShapeLayer(), r = radius * size
            ring.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
            ring.position = p
            ring.fillColor = radius < 10 ? color.cgColor : nil
            ring.strokeColor = color.cgColor
            ring.lineWidth = 3
            add(ring, lasting: 0.28, delay: delay, [change("transform.scale", 0.2, 1.6), change("opacity", 1, 0, .easeIn)])
        }
    }

    /// A path thrown outwards that falls again.
    private func flight(from p: CGPoint, reach: CGFloat, drop: CGFloat) -> CAKeyframeAnimation {
        let angle = CGFloat.random(in: 0.12 * .pi ... 0.88 * .pi), v = CGFloat.random(in: 0.5...1) * reach
        let arc = CAKeyframeAnimation(keyPath: "position")
        arc.values = (0...8).map { i -> NSValue in
            let t = CGFloat(i) / 8
            return NSValue(point: CGPoint(x: p.x + cos(angle) * v * t, y: p.y + sin(angle) * v * t - drop * t * t))
        }
        return arc
    }

    private func spark(at p: CGPoint, size: CGFloat) {
        let spark = CALayer(), side = CGFloat.random(in: 3...6) * size
        spark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        spark.cornerRadius = side / 2
        spark.position = p
        spark.backgroundColor = (Bool.random() ? NSColor(red: 1, green: 0.82, blue: 0.30, alpha: 1) : NSColor(red: 0.45, green: 0.90, blue: 1, alpha: 1)).cgColor
        add(spark, lasting: .random(in: 0.3...0.5), delay: 0.05, [flight(from: p, reach: 62 * size, drop: 34 * size), change("opacity", 1, 0, .easeIn)])
    }

    /// Made-up characters: the text that was deleted is never read.
    private func letter(at p: CGPoint, size: CGFloat) {
        let text = CATextLayer(), side = CGFloat.random(in: 11...16) * size
        text.string = String("abcdeghknmuxyz?!#;{}".randomElement()!)
        text.font = NSFont.monospacedSystemFont(ofSize: side, weight: .heavy)
        text.fontSize = side
        text.alignmentMode = .center
        text.contentsScale = backingScaleFactor
        text.foregroundColor = NSColor(red: 0.10, green: 0.18, blue: 0.50, alpha: 1).cgColor
        text.shadowColor = NSColor.white.cgColor
        text.shadowOpacity = 1
        text.shadowRadius = 1.5
        text.shadowOffset = .zero
        text.bounds = CGRect(x: 0, y: 0, width: side * 1.4, height: side * 1.4)
        text.position = p
        add(text, lasting: .random(in: 0.55...0.85), delay: 0.05, [flight(from: p, reach: 84 * size, drop: 92 * size), change("transform.rotation.z", 0, CGFloat.random(in: -7...7), .linear), change("opacity", 1, 0, .easeIn)])
    }

    private func bang(at p: CGPoint, size: CGFloat) {
        let icon = CALayer(), w = 1 / CGFloat(FXKind.allCases.count)
        icon.contents = RobotSprites.shared.fx
        icon.contentsRect = CGRect(x: CGFloat(FXKind.bang.rawValue) * w, y: 0, width: w, height: 1)
        icon.bounds = CGRect(x: 0, y: 0, width: 54 * size, height: 54 * size)
        icon.position = p
        add(icon, lasting: 0.34, delay: 0.05, [change("transform.scale", 0.3, 1.25), change("opacity", 1, 0, .easeIn)])
    }
}

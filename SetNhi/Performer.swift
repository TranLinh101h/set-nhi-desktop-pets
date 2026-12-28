import Foundation

/// What a director can ask of anyone on the desktop, pet or robot. Only works inside a scene.
protocol Performer: AnyObject {
    var position: CGPoint { get }
    var lift: CGFloat { get }
    var scale: CGFloat { get }
    var fx: FX { get }
    var inScene: Bool { get }
    var isMoving: Bool { get }
    var playground: CGRect? { get }
    /// Shown as pips below the character during a fight.
    var hearts: Hearts? { get set }

    func head(to point: CGPoint, speed: CGFloat)
    func wait(facingRight: Bool)
    func celebrate(facingRight: Bool)
    /// Pushes it away; it slides to a stop but stays in the scene.
    func shove(_ impulse: CGVector)
    func jolt(_ impulse: CGFloat)
    func speak(_ lines: [String])
    func hush()
}

struct Hearts: Equatable { var left: Int; var of: Int }

extension Performer {
    /// A measure for distances and speeds, which shrink less than the characters do.
    var yard: CGFloat { max(scale, 0.7) }

    func distance(to p: CGPoint) -> CGFloat { hypot(p.x - position.x, p.y - position.y) }

    func inside(_ p: CGPoint) -> CGPoint {
        guard let r = playground else { return p }
        return CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY))
    }

    /// Icons flying apart from a point.
    func burst(_ kinds: [FXKind], count: Int, at point: CGPoint? = nil, speed: CGFloat = 170, size: CGFloat = 20, gravity: CGFloat = 220) {
        let middle = point ?? CGPoint(x: position.x, y: position.y + lift + 38 * scale)
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * 2 * CGFloat.pi + .random(in: -0.3...0.3), v = speed * .random(in: 0.6...1.2) * scale
            fx.emit(kinds[i % kinds.count], at: middle, velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v), gravity: gravity * scale,
                    life: .random(in: 0.45...0.85), size: size * scale * .random(in: 0.8...1.2), grow: 0.8, spin: .random(in: -4...4), front: true)
        }
    }

    func pop(_ kind: FXKind, above height: CGFloat = 92, size: CGFloat = 26, life: Double = 0.9) {
        fx.emit(kind, at: CGPoint(x: position.x, y: position.y + lift + height * scale), velocity: CGVector(dx: 0, dy: 12 * scale), life: life, size: size * scale, grow: 1.1, front: true)
    }
}

extension PetBrain: Performer {
    func head(to point: CGPoint, speed: CGFloat) { go(to: point, speed: speed) }
    func wait(facingRight: Bool) { act(isHero ? .heroIdle : .idle, facingRight: facingRight) }
    func celebrate(facingRight: Bool) { act(isHero ? .heroWin : .dance, facingRight: facingRight) }
    func speak(_ lines: [String]) { onSay(lines.randomElement()!) }
    func hush() { onHush() }
}

extension RobotBrain: Performer {
    func head(to point: CGPoint, speed: CGFloat) { run(to: point, speed: speed) }
    func wait(facingRight: Bool) { pose(.idle, facingLeft: !facingRight, lift: 0) }
    func celebrate(facingRight: Bool) { pose(form == .spark ? .dance : .act, facingLeft: !facingRight) }
    func hush() { onHush() }
}

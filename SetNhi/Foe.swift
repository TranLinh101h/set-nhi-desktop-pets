import Foundation

/// What a window needs to know to draw someone.
protocol Drawable {
    var position: CGPoint { get }
    var lift: CGFloat { get }
    var squash: CGFloat { get }
    var lean: CGFloat { get }
    var turn: CGFloat { get }
    var cell: SpriteCell { get }
    var fx: FX { get }
    /// Everything below this height is hidden, as if it stood behind a window.
    var curtain: CGFloat? { get }
    /// On its way off a text field.
    var isDodging: Bool { get }
}

extension Drawable { var curtain: CGFloat? { nil }; var isDodging: Bool { false } }

/// One cell of a sprite sheet.
struct SpriteCell: Equatable { var sheet: String; var frames: Int; var rows: Int; var row: Int; var frame: Int; var mirrored: Bool }

/// A glitchy bug that wanders in for Sét Nhí to fight. RobotBrain does the fighting.
final class Foe: Drawable {
    enum Mood { case roaming, hurt, dying, fleeing, gone }

    private(set) var position: CGPoint
    private(set) var lift: CGFloat = 0
    private(set) var squash: CGFloat = 1
    private(set) var lean: CGFloat = 0
    private(set) var turn: CGFloat = 0          // grows from nothing when it appears
    private(set) var hits = 3
    private(set) var mood = Mood.roaming
    let kind: Int
    let fx = FX()
    var onSay: (String) -> Void = { _ in }

    static let kinds = 3
    private let scale: CGFloat
    private var area: CGRect
    private var time = 0.0                      // in the current mood
    private var clock = 0.0
    private var goal: CGPoint
    private var pause = 0.0
    private var velocity = CGVector.zero
    private var facesLeft = false
    private var nextTaunt = 1.0

    init(area: CGRect, scale: CGFloat, kind: Int = .random(in: 0..<Foe.kinds), awayFrom robot: CGPoint) {
        self.area = area
        self.scale = scale
        self.kind = kind
        position = CGPoint(x: robot.x < area.midX ? area.maxX : area.minX, y: min(max(robot.y + .random(in: -80...80), area.minY), area.maxY))
        goal = position
    }

    var isAlive: Bool { mood == .roaming || mood == .hurt }

    /// The room has changed, because the user types somewhere.
    func move(into areas: [CGRect]) {
        guard let next = areas.map({ Clearing.feet(in: $0, scale: scale) }).min(by: { Clearing.gap($0, position) < Clearing.gap($1, position) }) else { return }
        area = next
        goal = Clearing.clamp(goal, to: area)
    }
    private var unit: CGFloat { max(scale, 0.6) }

    var cell: SpriteCell {
        SpriteCell(sheet: "bot_foe\(kind)_\(mood == .hurt || mood == .dying ? "hit" : "move")", frames: 8, rows: 1, row: 0, frame: Int(clock) % 8, mirrored: facesLeft)
    }

    func isTouching(_ point: CGPoint) -> Bool {
        let x = (point.x - position.x) / max(38 * scale, 18), y = (point.y - position.y - lift - 22 * scale) / max(32 * scale, 18)
        return isAlive && x * x + y * y < 1
    }

    /// Struck by the robot, or by a click.
    func strike(from side: CGFloat) {
        guard isAlive else { return }
        hits -= 1
        time = 0
        facesLeft = side > 0
        velocity = CGVector(dx: -side * (hits == 0 ? 520 : 380) * unit, dy: 0)
        mood = hits == 0 ? .dying : .hurt
        burst(hits == 0 ? 10 : 5)
        fx.emit(.bang, at: CGPoint(x: position.x, y: position.y + 34 * scale), life: 0.45, size: 46 * unit, grow: 1.3)
        if hits > 0, Bool.random() { onSay(["Ui da!", "Đau nha!", "Mới commit mà!"].randomElement()!) }
    }

    func flee() {
        guard isAlive else { return }
        mood = .fleeing
        time = 0
        onSay("Lêu lêu, mai bug tiếp!")
    }

    func tick(dt: Double, threat: CGPoint) {
        let step = CGFloat(dt)
        time += dt
        clock += dt * (mood == .roaming ? 11 : 14)
        fx.tick(dt: dt)
        position = Clearing.slide(position, into: area, by: 1_300 * unit * step)
        switch mood {
        case .roaming:
            turn = min(1, turn + step * 4)
            lift = 0
            wander(dt: dt, threat: threat)
        case .hurt, .dying:
            position.x = min(max(position.x + velocity.dx * step, area.minX), area.maxX)
            velocity.dx *= exp(-step * 4)
            let length = mood == .hurt ? 0.6 : 0.9
            lift = max(0, sin(CGFloat(min(time / length, 1)) * CGFloat.pi)) * (mood == .hurt ? 26 : 60) * scale
            lean = mood == .dying ? CGFloat(time) * 9 : 0
            if mood == .dying { turn = max(0, 1 - CGFloat(max(0, time - 0.45) / 0.45)) }
            if time >= length {
                if mood == .hurt { mood = .roaming; goal = position; pause = 0.3 }
                else if time > 1.5 { mood = .gone }     // the last sparks may fade first
            }
        case .fleeing:
            turn = max(0, 1 - CGFloat(time / 0.5))
            if time > 0.6 { mood = .gone }
        case .gone: break
        }
    }

    private func wander(dt: Double, threat: CGPoint) {
        nextTaunt -= dt
        if nextTaunt <= 0 {
            nextTaunt = .random(in: 7...12)
            onSay(["Không phải bug, là tính năng!", "Trên máy tôi vẫn chạy mà", "Bắt được thì bắt!", "Lỗi 404: sợ hãi", "Quên dấu chấm phẩy rồi kìa"].randomElement()!)
        }
        pause -= dt
        guard pause <= 0 else { return }
        let dx = goal.x - position.x, dy = goal.y - position.y, d = hypot(dx, dy)
        if d < 6 {
            // Prefers spots away from the robot.
            let options = (0..<4).map { _ in CGPoint(x: .random(in: area.minX...area.maxX), y: min(max(position.y + .random(in: -140...140), area.minY), area.maxY)) }
            goal = options.max { hypot($0.x - threat.x, $0.y - threat.y) < hypot($1.x - threat.x, $1.y - threat.y) }!
            pause = .random(in: 0.2...1.1)
            return
        }
        let near = hypot(threat.x - position.x, threat.y - position.y) < 170 * unit
        let v = min((near ? 125 : 80) * unit * CGFloat(dt), d)
        position.x += dx / d * v
        position.y += dy / d * v
        if abs(dx) > 3 { facesLeft = dx < 0 }
    }

    private func burst(_ count: Int) {
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * .pi + .random(in: -0.3...0.3), v = Double.random(in: 90...210) * unit
            fx.emit(i % 2 == 0 ? .star : .bolt, at: CGPoint(x: position.x, y: position.y + 30 * scale), velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v + 40),
                    gravity: 260 * unit, life: .random(in: 0.5...0.9), size: .random(in: 12...19) * unit, spin: .random(in: -5...5))
        }
    }
}

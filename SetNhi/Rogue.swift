import Foundation

/// An office machine gone wild. Battle decides when it attacks; how it moves, suffers and leaves is in here.
final class Rogue: Drawable {
    enum Kind: Int, CaseIterable, Codable {
        case printer, vacuum, clock

        var title: String {
            switch self {
            case .printer: return "Kẹt Giấy"
            case .vacuum: return "Hút Bụi"
            case .clock: return "Deadline"
            }
        }
        var isBoss: Bool { self == .clock }
        var strength: Int { isBoss ? 8 : 4 }

        var greeting: [String] {
            switch self {
            case .printer: return ["In! In hết! In cả đám tụi bây!", "Hết mực nhưng chưa hết giận!", "Giấy đâu? Đưa giấy đây!"]
            case .vacuum: return ["Lông chó! Lông mèo! HÚT HẾT!", "Sàn này là của ta, vù vù!", "Đứng yên cho ta hút!"]
            case .clock: return ["RENG RENG! TA LÀ DEADLINE!", "Tới hạn rồi! Nộp mạng đây!", "Ngày mai? Không có ngày mai!"]
            }
        }
        var attack: [String] {
            switch self {
            case .printer: return ["Bắn giấy!", "In hai mặt nè!", "Bản nháp số 47!"]
            case .vacuum: return ["Vùuuuuu!", "Hút!", "Vô bụng ta đi!"]
            case .clock: return ["RENG RENG RENG!", "HẠN CHÓT!", "Còn 5 phút thôi!"]
            }
        }
        var beaten: [String] {
            switch self {
            case .printer: return ["Hết... giấy...", "Lỗi 0x... tạm biệt..."]
            case .vacuum: return ["Đầy bụi rồi... tắt máy...", "Xì... hết điện..."]
            case .clock: return ["Được... cho gia hạn...", "Dời lịch... sang tuần sau..."]
            }
        }
        var farewell: [String] { self == .clock ? ["Trễ hạn! Mai ta quay lại!"] : ["Hết ca rồi, ta về!", "Chạy thôi, sếp gọi!"] }
    }

    enum Mood { case roaming, winding, attacking, stuck, hurt, dying, fleeing, gone }

    private(set) var position: CGPoint
    private(set) var lift: CGFloat = 0
    private(set) var squash: CGFloat = 1
    private(set) var lean: CGFloat = 0
    private(set) var turn: CGFloat = 0
    private(set) var hits: Int
    private(set) var mood = Mood.roaming
    private(set) var flashes = 0
    private(set) var facesLeft = false
    let kind: Kind
    let fx = FX()
    var onSay: (String) -> Void = { _ in }

    /// Its size compared with the others.
    var size: CGFloat { kind.isBoss ? 1.4 : 1.12 }
    /// Turns round and round with somebody sitting on it.
    var isSpinning = false
    /// Where it wants to be; without one it wanders about.
    var goal: CGPoint?

    let scale: CGFloat
    private var area: CGRect
    private var time = 0.0                      // in the current mood
    private var clock = 0.0
    private var pause = 0.8
    private var push = CGVector.zero
    private var stuckFor = 0.0

    init(kind: Kind, area: CGRect, scale: CGFloat, awayFrom others: CGPoint) {
        self.kind = kind
        self.area = area
        self.scale = scale
        hits = kind.strength
        facesLeft = others.x < area.midX
        position = CGPoint(x: others.x < area.midX ? area.maxX : area.minX, y: min(max(others.y, area.minY), area.midY))
    }

    private var unit: CGFloat { max(scale, 0.7) }
    var isAlive: Bool { hits > 0 && mood != .fleeing && mood != .gone && mood != .dying }
    var isStuck: Bool { mood == .stuck }
    var mouth: CGPoint { CGPoint(x: position.x + (facesLeft ? -34 : 34) * scale * size, y: position.y + 24 * scale * size) }

    var cell: SpriteCell {
        let act = mood == .attacking, bad = [.hurt, .dying, .stuck].contains(mood), count = act ? 12 : 8
        return SpriteCell(sheet: "bot_rogue\(kind.rawValue)_\(act ? "act" : bad ? "hit" : "move")", frames: count, rows: 1, row: 0, frame: Int(clock) % count, mirrored: facesLeft)
    }

    /// The room has changed, because the user types somewhere.
    func move(into areas: [CGRect]) {
        guard let next = areas.map({ Clearing.feet(in: $0, scale: scale * size) }).min(by: { Clearing.gap($0, position) < Clearing.gap($1, position) }) else { return }
        area = next
        goal = goal.map { Clearing.clamp($0, to: area) }
    }

    static func sheets(_ kind: Kind) -> [String] { ["move", "act", "hit"].map { "bot_rogue\(kind.rawValue)_\($0)" } }

    func isTouching(_ p: CGPoint) -> Bool {
        let x = (p.x - position.x) / max(44 * scale * size, 20), y = (p.y - position.y - lift - 30 * scale * size) / max(40 * scale * size, 20)
        return isAlive && x * x + y * y < 1
    }

    private func enter(_ next: Mood) { mood = next; time = 0; clock = 0 }

    func speak(_ lines: [String]) { onSay(lines.randomElement()!) }
    func face(_ p: CGPoint) { if abs(p.x - position.x) > 4 { facesLeft = p.x < position.x } }
    func flash() { flashes += 1 }

    /// Shows what is coming, so that everybody can get ready.
    func wind() {
        guard isAlive else { return }
        enter(.winding)
        fx.emit(.bang, at: CGPoint(x: position.x, y: position.y + 84 * scale * size), life: 0.5, size: 28 * unit, grow: 1.2, front: true)
    }
    func attack() { if isAlive { enter(.attacking) } }
    func calm() { if isAlive { enter(.roaming); pause = 0.3 } }
    func getStuck(for seconds: Double) { if isAlive { enter(.stuck); stuckFor = seconds } }

    /// `side`: where the blow comes from, -1 = left.
    func strike(from side: CGFloat, damage: Int = 1) {
        guard isAlive else { return }
        let wasStuck = mood == .stuck ? stuckFor - time : 0
        hits = max(0, hits - damage)
        facesLeft = side < 0
        push = CGVector(dx: -side * (kind.isBoss ? 200 : 300) * unit, dy: 0)
        fx.emit(.bang, at: CGPoint(x: position.x, y: position.y + 40 * scale * size), life: 0.4, size: (damage > 1 ? 74 : 54) * unit, grow: 1.3, front: true)
        scatter(damage > 1 ? 9 : 5)
        if hits == 0 { isSpinning = false; enter(.dying); speak(kind.beaten) } else if wasStuck > 0.6 { stuckFor = wasStuck; time = 0 } else { enter(.hurt) }
    }

    func flee() {
        guard isAlive else { return }
        isSpinning = false
        enter(.fleeing)
        speak(kind.farewell)
    }

    func tick(dt: Double) {
        let step = CGFloat(dt)
        time += dt
        clock += dt * (mood == .attacking ? 14 : mood == .fleeing ? 18 : 11)
        fx.tick(dt: dt)
        if mood != .fleeing { position = Clearing.slide(position, into: area, by: 1_300 * unit * step) }
        if push != .zero {
            position.x += push.dx * step
            let drag = exp(-step * 5)
            push = abs(push.dx) < 15 ? .zero : CGVector(dx: push.dx * drag, dy: 0)
            position.x = min(max(position.x, area.minX), area.maxX)
        }
        squash += (1 - squash) * min(1, step * 9)
        switch mood {
        case .roaming:
            turn = isSpinning ? cos(CGFloat(time) * 13) : min(1, turn + step * 4)
            lean += (0 - lean) * min(1, step * 8)
            roam(step)
        case .winding:
            turn = 1
            position.x += (Int(time * 40) % 2 == 0 ? 1 : -1) * 60 * scale * step
            squash = 1 - 0.10 * CGFloat(min(time / 0.5, 1))
        case .attacking:
            turn = 1
            squash = 1 + 0.05 * sin(CGFloat(time) * 22)
        case .stuck:
            turn = isSpinning ? cos(CGFloat(time) * 13) : 1
            lean = 0.14 * sin(CGFloat(time) * 9)
            if Int(time * 6) != Int((time - dt) * 6) { fx.emit(.stink, at: CGPoint(x: position.x + .random(in: -20...20) * scale, y: position.y + 60 * scale * size), velocity: CGVector(dx: 0, dy: 34 * scale), life: 0.9, size: 20 * unit, grow: 1.6, sway: 4) }
            if time > stuckFor { isSpinning = false; enter(.roaming) }
        case .hurt:
            turn = 1
            lift = max(0, sin(CGFloat(min(time / 0.4, 1)) * CGFloat.pi)) * 20 * scale
            if time > 0.45 { lift = 0; enter(.roaming); pause = 0.2 }
        case .dying:
            lift = sin(CGFloat(min(time / 1.1, 1)) * CGFloat.pi) * 80 * scale
            lean = CGFloat(time) * 8 * (facesLeft ? 1 : -1)
            turn = max(0, 1 - CGFloat(max(0, time - 0.6) / 0.5))
            if Int(time * 9) != Int((time - dt) * 9), time < 1 { scatter(3) }
            if time > 1.9 { enter(.gone) }
        case .fleeing:
            let away: CGFloat = position.x < area.midX ? -1 : 1
            facesLeft = away < 0
            position.x += away * 520 * unit * step
            if time > 0.45 { turn = max(0, 1 - CGFloat((time - 0.45) / 0.35)) }
            if time > 0.9 { enter(.gone) }
        case .gone: break
        }
    }

    private func roam(_ step: CGFloat) {
        if goal == nil {
            pause -= Double(step)
            guard pause <= 0 else { return }
            goal = CGPoint(x: .random(in: area.minX + area.width * 0.25...area.maxX - area.width * 0.25), y: min(max(position.y + .random(in: -60...60), area.minY), area.midY))
        }
        guard let goal else { return }
        let dx = goal.x - position.x, dy = goal.y - position.y, d = hypot(dx, dy), v = (kind == .vacuum ? 150 : 105) * unit * step
        if d <= max(v, 3) { self.goal = nil; pause = .random(in: 0.5...1.4); return }
        position.x += dx / d * v
        position.y += dy / d * v
        if !isSpinning, abs(dx) > 8 { facesLeft = dx < 0 }
    }

    private func scatter(_ count: Int) {
        let parts: [FXKind] = kind == .printer ? [.paper, .star, .bolt] : kind == .vacuum ? [.dust, .star, .bolt] : [.star, .bolt, .bang]
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * 2 * CGFloat.pi + .random(in: -0.3...0.3), v = CGFloat.random(in: 110...240) * unit
            fx.emit(parts[i % parts.count], at: CGPoint(x: position.x, y: position.y + lift + 34 * scale * size), velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v + 50), gravity: 300 * unit,
                    life: .random(in: 0.5...0.95), size: .random(in: 13...22) * unit, spin: .random(in: -5...5), front: true)
        }
    }
}

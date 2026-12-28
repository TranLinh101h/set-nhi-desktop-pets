import Foundation

/// A bouncy ball the user can throw and the pets play with. Position is the point on the floor below it.
final class Ball {
    private(set) var position: CGPoint
    private(set) var height: CGFloat = 0
    private(set) var angle: CGFloat = 0
    private(set) var isHeld = false             // by the mouse
    /// In a pet's mouth, which draws it then.
    var inMouth = false
    /// Freshly thrown, so worth chasing.
    var isLive = false
    private(set) var idleTime = 0.0
    var scale: CGFloat = 1
    var areas: [CGRect] = []

    private(set) var velocity = CGVector.zero
    private var rise: CGFloat = 0
    private var hand = CGPoint.zero

    init(position: CGPoint) { self.position = position }

    var radius: CGFloat { 15 * max(scale, 0.6) }
    var speed: CGFloat { hypot(velocity.dx, velocity.dy) }
    var isMoving: Bool { isHeld || speed > 8 || height > 0.5 || abs(rise) > 1 }

    func isTouching(_ p: CGPoint) -> Bool {
        !inMouth && hypot(p.x - position.x, p.y - position.y - height - radius) < max(radius * 1.4, 18)
    }

    func toss(_ impulse: CGVector, up: CGFloat) {
        velocity = impulse
        rise = up
        height = max(height, 1)
        isLive = true
        idleTime = 0
    }

    /// A paw hit; does not count as a new throw by the user.
    func hit(_ impulse: CGVector, up: CGFloat) {
        let live = isLive
        toss(impulse, up: up)
        isLive = live
    }

    func pickUp() { isHeld = true; isLive = false; height = 0; rise = 0; velocity = .zero; idleTime = 0 }

    func letGo() {
        guard isHeld else { return }
        isHeld = false
        let limit = min(1, 2_400 / max(speed, 1))
        toss(CGVector(dx: velocity.dx * limit, dy: velocity.dy * limit), up: min(speed * 0.25, 420) + 60)
    }

    func put(at point: CGPoint) {
        position = point
        height = 12 * scale
        rise = 0
        velocity = .zero
        inMouth = false
        idleTime = 0
    }

    func tick(dt: Double, cursor: CGPoint) {
        let step = CGFloat(dt)
        guard step > 0, !inMouth else { hand = cursor; return }
        if isHeld {
            let blend = CGFloat(1 - exp(-dt * 16))
            velocity.dx += ((cursor.x - hand.x) / step - velocity.dx) * blend
            velocity.dy += ((cursor.y - hand.y) / step - velocity.dy) * blend
            angle -= (cursor.x - hand.x) / radius * 0.4
            position = CGPoint(x: cursor.x, y: cursor.y - radius)
            hand = cursor
            return
        }
        hand = cursor
        idleTime = isMoving ? 0 : idleTime + dt
        if height > 0 || rise > 0 {
            rise -= 1_500 * scale * step
            height += rise * step
            if height <= 0 {
                height = 0
                rise = rise < -90 * scale ? -rise * 0.56 : 0
            }
        } else {
            let drag = CGFloat(exp(-dt * 1.25))
            velocity.dx *= drag
            velocity.dy *= drag
            if speed < 14 { velocity = .zero }
        }
        position.x += velocity.dx * step
        position.y += velocity.dy * step
        angle -= velocity.dx * step / radius
        guard let area = areas.min(by: { gap($0) < gap($1) })?.insetBy(dx: radius, dy: radius) else { return }
        if position.x < area.minX { position.x = area.minX; velocity.dx = abs(velocity.dx) * 0.75 }
        if position.x > area.maxX { position.x = area.maxX; velocity.dx = -abs(velocity.dx) * 0.75 }
        if position.y < area.minY { position.y = area.minY; velocity.dy = abs(velocity.dy) * 0.75 }
        if position.y > area.maxY { position.y = area.maxY; velocity.dy = -abs(velocity.dy) * 0.75 }
    }

    private func gap(_ r: CGRect) -> CGFloat {
        hypot(max(r.minX - position.x, 0, position.x - r.maxX), max(r.minY - position.y, 0, position.y - r.maxY))
    }
}

/// Makes the pets play with the ball: the corgi fetches it, the cat bats it around.
final class Playtime {
    let ball: Ball
    private var players: [Player]
    private var time = 0.0
    private var liveFor = 0.0
    private var boredomCheck = 6.0

    private final class Player {
        let brain: PetBrain
        var phase = Phase.watching
        var time = 0.0
        var hits = 0
        init(_ brain: PetBrain) { self.brain = brain }
    }
    private enum Phase { case watching, noticing, chasing, carrying, batting, satisfied }

    init(ball: Ball, pets: [PetBrain]) {
        self.ball = ball
        players = pets.map(Player.init)
    }

    var isPlaying: Bool { players.contains { [.chasing, .carrying, .batting].contains($0.phase) } }

    /// Before the pets are needed for something else, or the ball is put away.
    func stop() {
        for p in players {
            if p.phase == .carrying { drop(p) }
            if [.chasing, .carrying, .batting].contains(p.phase) { p.brain.leaveScene() }
            p.phase = .watching
        }
        ball.isLive = false
    }

    /// Call before ticking the pets.
    func tick(dt: Double, cursor: CGPoint) {
        time += dt
        ball.tick(dt: dt, cursor: cursor)
        liveFor = ball.isLive ? liveFor + dt : 0
        if liveFor > 22 { stop() }              // nobody could reach it
        getBored(dt: dt)
        for player in players {
            player.time += dt
            update(player, cursor: cursor)
        }
    }

    /// A ball that just lies there is tempting for someone with nothing to do.
    private func getBored(dt: Double) {
        guard !ball.isLive, !ball.isHeld, !ball.inMouth, ball.idleTime > 5 else { return }
        boredomCheck -= dt
        guard boredomCheck <= 0 else { return }
        boredomCheck = .random(in: 9...16)
        guard let p = players.filter({ $0.brain.canFetch && $0.brain.mind.needs.fun < 0.65 }).randomElement() else { return }
        p.brain.mind.think("Thèm chơi bóng")
        ball.isLive = true
        for q in players where q !== p { q.phase = .satisfied }
        p.phase = .noticing
        p.time = 0
    }

    private func enter(_ p: Player, _ phase: Phase) { p.phase = phase; p.time = 0 }

    private func update(_ p: Player, cursor: CGPoint) {
        let brain = p.brain, scale = brain.scale, unit = max(scale, 0.7)
        let away = hypot(ball.position.x - brain.position.x, ball.position.y - brain.position.y)
        if [.chasing, .carrying, .batting].contains(p.phase), !brain.inScene {
            // The user stepped in.
            if p.phase == .carrying { drop(p) }
            enter(p, .satisfied)
            return
        }
        switch p.phase {
        case .watching:
            if ball.isLive, !ball.inMouth, !ball.isHeld, brain.canFetch { enter(p, .noticing) }
        case .noticing:
            guard ball.isLive, !ball.inMouth, brain.canFetch else { return enter(p, .watching) }
            guard p.time > (brain.mind.species == .cat ? 0.45 : 0.15) else { return }
            brain.enterScene()
            brain.mind.think("Đuổi theo bóng")
            if Int.random(in: 0..<2) == 0 { brain.onSay(brain.lines.fetch.randomElement()!) }
            p.hits = 0
            enter(p, .chasing)
        case .chasing:
            if ball.inMouth || ball.isHeld || !ball.isLive {
                brain.leaveScene()
                return enter(p, ball.isHeld ? .watching : .satisfied)
            }
            let ahead = CGPoint(x: ball.position.x + ball.velocity.dx * 0.18, y: ball.position.y + ball.velocity.dy * 0.18)
            brain.go(to: inside(ahead, brain), speed: (away > 90 * scale ? 760 : 420) * unit, gap: 20 * scale)
            guard away < 46 * scale + ball.radius, ball.height < 60 * scale else { return }
            if brain.mind.species == .cat { bat(p) } else {
                ball.inMouth = true
                brain.mouthful = .ball
                brain.jolt(4)
                brain.mind.think("Mang bóng về cho sếp")
                enter(p, .carrying)
            }
        case .carrying:
            let side: CGFloat = brain.position.x < cursor.x ? -1 : 1
            brain.go(to: inside(CGPoint(x: cursor.x + side * 80 * scale, y: cursor.y - 40 * scale), brain), speed: 520 * unit, gap: 12 * scale)
            // The first ticks only turn it around.
            guard p.time > 0.25, !brain.isMoving || p.time > 7 else { return }
            drop(p)
            ball.isLive = false
            brain.mind.hadFun(0.18)
            brain.leaveScene()
            brain.perform(.love, silent: true)
            brain.onSay(brain.lines.brought.randomElement()!)
            brain.mind.think("Chờ sếp ném nữa")
            enter(p, .satisfied)
        case .batting:
            guard p.time > 0.42 else { return }
            if p.hits >= 4 || Int.random(in: 0..<5) == 0 {
                ball.isLive = false
                brain.mind.hadFun(0.16)
                brain.leaveScene()
                brain.mind.think("Vờn bóng chán rồi")
                enter(p, .satisfied)
            } else {
                enter(p, .chasing)
            }
        case .satisfied:
            // Ready for the next throw.
            if !ball.isLive || ball.isHeld { enter(p, .watching) }
        }
    }

    private func bat(_ p: Player) {
        let brain = p.brain, scale = brain.scale
        p.hits += 1
        let right = ball.position.x >= brain.position.x
        brain.act(p.hits % 2 == 0 ? .pawL : .pawR, facingRight: right)
        brain.jolt(3)
        brain.fx.emit(.star, at: CGPoint(x: ball.position.x, y: ball.position.y + ball.radius), life: 0.35, size: 20 * scale, grow: 1.4)
        ball.hit(CGVector(dx: (right ? 1 : -1) * .random(in: 260...560) * scale, dy: .random(in: -220...220) * scale), up: .random(in: 140...320) * scale)
        if p.hits == 1 || Int.random(in: 0..<3) == 0 { brain.onSay(brain.lines.batted.randomElement()!) }
        enter(p, .batting)
    }

    private func drop(_ p: Player) {
        let from = p.brain.prop?.position ?? p.brain.position
        p.brain.mouthful = nil
        ball.put(at: inside(CGPoint(x: from.x, y: p.brain.position.y + 4 * p.brain.scale), p.brain))
    }

    private func inside(_ point: CGPoint, _ brain: PetBrain) -> CGPoint {
        guard let area = brain.playground else { return point }
        return CGPoint(x: min(max(point.x, area.minX), area.maxX), y: min(max(point.y, area.minY), area.maxY))
    }
}

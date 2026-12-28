import Foundation

/// Directs the corgi and the cat when they meet: chasing, boxing, a cartoon brawl, or making up.
/// Pure logic like PetBrain. Any interference by the user (picking one up, a trick, a file drag) ends the scene.
final class Duo {
    enum Game: CaseIterable {
        case chase, box, brawl, hug, ambush, race, cuddle

        var title: String {
            switch self {
            case .chase: return "Rượt nhau"
            case .box: return "Đấm nhau"
            case .brawl: return "Vật lộn"
            case .hug: return "Làm hoà"
            case .ambush: return "Rình hù"
            case .race: return "Chạy đua"
            case .cuddle: return "Ngủ chung"
            }
        }
    }

    enum Phase { case approach, stare, run, fight, sneak, ready, rest }

    let dog: PetBrain, cat: PetBrain
    private(set) var game: Game?
    private(set) var phase = Phase.approach
    private(set) var catIsChasing = false

    private var time = 0.0                      // in the current phase
    /// How well they get along, 0...1. Decides whether they rather fight or cuddle.
    var bond = 0.5
    /// Looks for occasions by itself. Off while a Director plans the day.
    var isAutomatic = true
    private var pause = Double.random(in: 5...9)
    private var inviteAt = 0.0
    private var lastGame: Game?
    private var fxClock = 0.0
    private var spot = CGPoint.zero             // middle of the fight
    private var waypoint = CGPoint.zero
    private var hasSwapped = false
    private var sinceSwap = 0.0
    private var step = 0

    init(dog: PetBrain, cat: PetBrain) {
        self.dog = dog
        self.cat = cat
    }

    private var scale: CGFloat { dog.scale }
    private var speedScale: CGFloat { max(scale, 0.7) }
    private var distance: CGFloat { hypot(dog.position.x - cat.position.x, dog.position.y - cat.position.y) }
    private var chaser: PetBrain { catIsChasing ? cat : dog }
    private var runner: PetBrain { catIsChasing ? dog : cat }
    /// The corgi keeps whichever side it is already on.
    private var dogIsLeft = true

    // MARK: Tick

    /// Call before ticking the two brains.
    func tick(dt: Double) {
        guard let game else { return meet(dt: dt) }
        guard dog.inScene, cat.inScene else { return interrupted() }
        time += dt
        fxClock += dt
        switch phase {
        case .approach:
            // The brains need a tick to set off after being sent to their marks.
            step += 1
            if time > 6 || (step > 2 && !dog.isMoving && !cat.isMoving) { arrive(game) }
        case .stare:
            if time > 1.25 { begin(game) }
        case .run: chase(dt: dt)
        case .fight:
            switch game {
            case .box: box()
            case .hug: hug()
            case .race: race()
            default: brawl(dt: dt)
            }
        case .sneak: sneak()
        case .ready: getReady()
        case .rest: cuddle()
        }
    }

    /// How much they feel like a game right now.
    func appeal(_ game: Game) -> Double {
        let a = dog.mind.needs, b = cat.mind.needs
        let energy = min(a.energy, b.energy)
        switch game {
        case .chase: return energy < 0.3 ? 0 : 1
        case .box: return energy < 0.25 ? 0 : 0.55 + 0.5 * (1 - bond)
        case .brawl: return energy < 0.25 ? 0 : 0.5 + 0.6 * (1 - bond)
        case .hug: return 0.5 + 0.4 * bond + (bond < 0.25 ? 0.5 : 0)
        case .ambush: return energy < 0.3 ? 0 : 0.8
        case .race: return energy < 0.35 ? 0 : 0.95
        case .cuddle: return max(a.energy, b.energy) > (dog.mind.isNight ? 0.9 : 0.72) ? 0 : 0.7 + 1.2 * bond
        }
    }

    private func meet(dt: Double) {
        guard isAutomatic else { return }
        pause -= dt
        guard pause <= 0, dog.canPlay, cat.canPlay else { return }
        if distance < 250 * speedScale {
            let best = Game.allCases.map { ($0, appeal($0) * .random(in: 0.3...1) * ($0 == lastGame ? 0.2 : 1)) }.max { $0.1 < $1.1 }!
            play(best.0)
            return
        }
        // Nobody came by for a while: one goes looking for the other.
        inviteAt -= dt
        let lonely = min(dog.mind.needs.fun, cat.mind.needs.fun)
        if pause < -4 - 25 * lonely, inviteAt <= 0 {
            inviteAt = 5
            // The one that misses company more goes looking.
            let seeker = dog.mind.needs.fun <= cat.mind.needs.fun ? dog : cat, other = seeker === dog ? cat : dog
            seeker.mind.think(seeker === dog ? "Đi tìm mèo chơi" : "Đi kiếm con chó")
            seeker.go(to: other.position, speed: 320 * speedScale, gap: 90 * scale)
        }
    }

    /// Starts a game right away, wherever they are.
    func play(_ next: Game) {
        guard dog.roams, cat.roams, !dog.isQuiet, !cat.isQuiet, !dog.isHeld, !cat.isHeld, !dog.isCarrying else { return }
        dog.enterScene()
        cat.enterScene()
        game = next
        lastGame = next
        dogIsLeft = dog.position.x <= cat.position.x
        catIsChasing = Bool.random()
        hasSwapped = false
        sinceSwap = 0
        dog.mind.think("Đang chơi: \(next.title.lowercased())")
        cat.mind.think("Đang chơi: \(next.title.lowercased())")
        if next == .ambush { return startSneaking() }
        gather(gap: next == .hug ? 34 : next == .cuddle ? 36 : next == .race ? 40 : 62, speed: next == .cuddle ? 200 : 420)
        enter(.approach)
    }

    private func enter(_ next: Phase) {
        phase = next
        time = 0
        fxClock = 0
        step = 0
    }

    /// Sends both to their marks on either side of the point between them.
    private func gather(gap: CGFloat, speed: CGFloat) {
        spot = CGPoint(x: (dog.position.x + cat.position.x) / 2, y: (dog.position.y + cat.position.y) / 2)
        if let area = dog.playground {
            let edge = min(gap * scale, area.width / 2)
            spot.x = min(max(spot.x, area.minX + edge), area.maxX - edge)
            spot.y = min(max(spot.y, area.minY), area.maxY)
        }
        let far = max(speed * speedScale, distance / 1.6)
        dog.go(to: mark(dog, gap), speed: far)
        cat.go(to: mark(cat, gap), speed: far)
    }

    private func mark(_ pet: PetBrain, _ gap: CGFloat) -> CGPoint {
        CGPoint(x: spot.x + ((pet === dog) == dogIsLeft ? -gap : gap) * scale, y: spot.y)
    }

    private func pose(_ anim: Anim, gap: CGFloat) {
        dog.act(anim, facingRight: dogIsLeft, at: mark(dog, gap))
        cat.act(anim, facingRight: !dogIsLeft, at: mark(cat, gap))
    }

    private func arrive(_ game: Game) {
        if game == .hug {
            pose(.love, gap: 34)
            say(cat, ["Thôi, cho ông miếng cá nè.", "Ông ngố nhưng tui thích.", "Meo... huề nha?"])
            enter(.fight)
            return
        }
        if game == .cuddle {
            pose(.yawn, gap: 36)
            say(dog, ["Nằm sát vô cho ấm.", "Ngủ chung nha mèo."])
            enter(.rest)
            return
        }
        if game == .race { return lineUp() }
        pose(.angry, gap: 62)
        dog.jolt(4)
        cat.jolt(4)
        let first = Bool.random() ? dog : cat
        say(first, first === dog
            ? ["Gâu! Nhìn gì mà nhìn?", "Ê mèo, pate của tui đâu?", "Grrr... chỗ này của em!", "Cái mặt ngố kia!"]
            : ["Khèèè! Đồ mông to!", "Nhìn cái gì, đồ chân ngắn?", "Méo! Lãnh thổ của tui!", "Chó gì mà lùn tịt vậy?"])
        first.fx.emit(.bang, at: CGPoint(x: spot.x, y: spot.y + 58 * scale), life: 0.6, size: 30 * scale, grow: 1.3)
        enter(.stare)
    }

    private func begin(_ game: Game) {
        switch game {
        case .chase:
            say(runner, runner === dog ? ["Á! Mèo điên!", "Cứu em sếp ơiii!"] : ["Méooo! Chó dí!", "Chạy là thượng sách!"])
            pickWaypoint()
            chaser.go(to: runner.position, speed: 560 * speedScale, gap: 40 * scale)
            enter(.run)
        case .box:
            pose(.box, gap: 44)
            enter(.fight)
        default: startBrawl()
        }
    }

    // MARK: Chase

    private func chase(dt: Double) {
        sinceSwap += dt
        let toGo = hypot(waypoint.x - runner.position.x, waypoint.y - runner.position.y)
        if toGo < 110 * speedScale || (!runner.isMoving && time > 0.4) { pickWaypoint() }
        chaser.go(to: runner.position, speed: (time > 6 ? 900 : 620) * speedScale, gap: 40 * scale)

        if !hasSwapped, time > 3, distance < 260 * speedScale {
            // The runner has had enough and turns around.
            hasSwapped = true
            sinceSwap = 0
            catIsChasing.toggle()
            say(chaser, chaser === dog ? ["Khoan, em là chó mà!", "Giờ tới lượt em dí!"] : ["Ủa, sao tui phải chạy?", "Quay xe! Đứng lại!"])
            chaser.jolt(6)
            pickWaypoint()
            return
        }
        guard (hasSwapped && sinceSwap > 1.2 && distance < 58 * scale) || time > 11 else { return }
        if distance < 90 * scale, Bool.random() {
            startBrawl()
        } else {
            let tired = runner, winner = chaser
            finish()
            tired.perform(.tumble, silent: true)
            winner.perform(.dance, silent: true)
            say(winner, winner === dog ? ["Bắt được mèo rồi!", "Chân ngắn mà lẹ nha!"] : ["Tui thắng! Có thưởng cá không?", "Chó gì chạy chậm rì."])
        }
    }

    /// Somewhere far from the chaser that is not straight through it.
    private func pickWaypoint() {
        guard let area = runner.playground else { return }
        let from = runner.position, enemy = chaser.position
        var best = -CGFloat.infinity
        for _ in 0..<10 {
            let p = CGPoint(x: .random(in: area.minX...area.maxX), y: .random(in: area.minY...area.maxY))
            let run = hypot(p.x - from.x, p.y - from.y), away = hypot(p.x - enemy.x, p.y - enemy.y)
            let score = min(run, 600) + away - (run < 220 ? 500 : 0)
            if score > best { best = score; waypoint = p }
        }
        runner.go(to: waypoint, speed: 640 * speedScale)
    }

    // MARK: Fights

    private func box() {
        let push = sin(CGFloat(time) * 9) * 5
        spot.x += CGFloat.random(in: -0.6...0.6) * scale
        pose(.box, gap: 44 + push * 0.4)
        if fxClock > 0.17 {
            fxClock = 0
            step += 1
            let hit = CGPoint(x: spot.x + .random(in: -16...16) * scale, y: spot.y + .random(in: 34...66) * scale)
            (step % 2 == 0 ? dog : cat).fx.emit(step % 3 == 0 ? .star : .bang, at: hit, velocity: CGVector(dx: 0, dy: 30 * scale), life: 0.35, size: .random(in: 18...30) * scale, grow: 1.4, front: true)
            (step % 2 == 0 ? cat : dog).jolt(-2.5)
        }
        if step == 5 { step += 1; say(cat, ["Bốp bốp bốp!", "Quyền mèo cào!", "Đỡ nè!"]) }
        guard time > 3 else { return }
        let dogWins = Bool.random(), winner = dogWins ? dog : cat, loser = dogWins ? cat : dog
        let direction: CGFloat = (loser === dog) == dogIsLeft ? -1 : 1
        finish()
        loser.fx.emit(.bang, at: CGPoint(x: spot.x, y: spot.y + 50 * scale), life: 0.4, size: 70 * scale, grow: 1.4, front: true)
        bond -= 0.03
        loser.launch(CGVector(dx: direction * 1_150 * speedScale, dy: .random(in: -150...350)))
        winner.perform(.dance, silent: true)
        say(winner, dogWins ? ["Vô địch hạng chân ngắn!", "Còn ai nữa không?"] : ["Mèo thắng! Meo!", "Tui nhắm mắt cũng thắng."])
    }

    private func startBrawl() {
        spot = CGPoint(x: (dog.position.x + cat.position.x) / 2, y: (dog.position.y + cat.position.y) / 2)
        dogIsLeft = dog.position.x <= cat.position.x
        say(dog, ["Gâu gâu gâu!", "Buông cái tai em ra!", "Cắn cái đuôi nè!"])
        if game != .brawl { game = .brawl }
        enter(.fight)
    }

    /// The classic dust ball with paws and heads popping out of it.
    private func brawl(dt: Double) {
        let t = CGFloat(time)
        if let area = dog.playground {
            spot.x = min(max(spot.x + sin(t * 3.1) * 70 * scale * CGFloat(dt), area.minX), area.maxX)
        }
        let looks: [Anim] = [.tumble, .box, .held, .shock]
        let beat = Int(time / 0.22), swing = (dogIsLeft ? -1 : 1) * cos(t * 13) * 26 * scale
        dog.act(looks[beat % 4], facingRight: beat % 2 == 0, at: CGPoint(x: spot.x + swing, y: spot.y + sin(t * 17) * 12 * scale))
        cat.act(looks[(beat + 2) % 4], facingRight: beat % 2 == 1, at: CGPoint(x: spot.x - swing, y: spot.y - sin(t * 17) * 12 * scale))
        if fxClock > 0.03 {
            fxClock = 0
            step += 1
            for pet in [dog, cat] {
                let a = CGFloat.random(in: 0...(2 * .pi)), r = CGFloat.random(in: 12...46) * scale
                pet.fx.emit(.dust, at: CGPoint(x: spot.x + cos(a) * r * 1.3, y: spot.y + 30 * scale + sin(a) * r * 0.8),
                            velocity: CGVector(dx: cos(a) * 40 * scale, dy: sin(a) * 30 * scale), life: 0.45, size: .random(in: 58...92) * scale, grow: 1.2, spin: .random(in: -2...2), front: true)
            }
            if step % 6 == 0 {
                let a = CGFloat.random(in: 0.2...2.9)
                dog.fx.emit([.star, .bang, .swirl, .sparkle].randomElement()!, at: CGPoint(x: spot.x + cos(a) * 40 * scale, y: spot.y + 40 * scale),
                            velocity: CGVector(dx: cos(a) * 190 * scale, dy: sin(a) * 190 * scale), gravity: 300 * scale, life: 0.7, size: .random(in: 18...28) * scale, spin: 5, front: true)
            }
        }
        if step == 40 { step += 1; say(cat, ["Méoooo! Lông tui!", "Khèèè! Buông ra!", "Cắn nhầm đuôi tui rồi!"]) }
        guard time > 2.9 else { return }
        let side: CGFloat = dogIsLeft ? -1 : 1
        bond -= 0.04
        finish()
        dog.launch(CGVector(dx: side * 950 * speedScale, dy: .random(in: -200...300)))
        cat.launch(CGVector(dx: -side * 950 * speedScale, dy: .random(in: -200...300)))
        say(Bool.random() ? dog : cat, ["Hoà! Mai đánh tiếp.", "Ai thắng vậy?", "Nghỉ giải lao."])
    }

    private func hug() {
        pose(.love, gap: 34)
        if fxClock > 0.2 {
            fxClock = 0
            step += 1
            dog.fx.emit(.heart, at: CGPoint(x: spot.x + .random(in: -40...40) * scale, y: spot.y + 60 * scale), velocity: CGVector(dx: 0, dy: 46 * scale),
                        life: 1.3, size: .random(in: 14...26) * scale, sway: 6 * scale)
        }
        if step == 8 { step += 1; say(dog, ["Huề! Mà pate vẫn của em.", "Ông mèo thơm ghê.", "Bạn thân từ nay nha."]) }
        if time > 3.2 { bond += 0.05; finish() }
    }

    // MARK: Ambush

    /// The cat creeps up on the corgi, which has no idea.
    private func startSneaking() {
        let side: CGFloat = cat.position.x < dog.position.x ? -1 : 1
        dogIsLeft = side > 0
        dog.act([.lounge, .groom, .dig].randomElement()!, facingRight: side < 0, at: dog.position)
        say(cat, ["Suỵt...", "Nó chưa thấy tui...", "Hí hí..."])
        // From far away it first trots closer.
        enter(.sneak)
    }

    private func sneak() {
        let gap = distance, side: CGFloat = cat.position.x < dog.position.x ? -1 : 1
        if step == 0 {
            let far = gap > 330 * speedScale
            cat.go(to: CGPoint(x: dog.position.x + side * 74 * scale, y: dog.position.y), speed: (far ? 420 : 105) * speedScale, gait: far ? .normal : .crawl)
            guard (time > 0.3 && !cat.isMoving) || gap < 82 * scale || time > 14 else { return }
            step = 1
            time = 0
            cat.act(.crawl, facingRight: side < 0)
            return
        }
        if step == 1 {
            // Wiggles before the jump.
            guard time > 0.7 else { return }
            step = 2
            time = 0
            fxClock = 0
            spot = CGPoint(x: cat.position.x, y: cat.position.y)
            say(cat, ["HÙ!", "MÉOOO! HÙ!", "Bắt được rồi!"])
            cat.jolt(-5)
            return
        }
        let p = CGFloat(min(time / 0.34, 1))
        if step == 2 {
            let end = dog.position.x + side * 34 * scale
            cat.act(.box, facingRight: side < 0, at: CGPoint(x: spot.x + (end - spot.x) * p, y: spot.y + (dog.position.y - spot.y) * p + 40 * scale * 4 * p * (1 - p)))
            guard p >= 1 else { return }
            step = 3
            time = 0
            dog.act(.shock, facingRight: side > 0, at: dog.position)
            dog.jolt(-7)
            for i in 0..<5 {
                dog.fx.emit(.drop, at: CGPoint(x: dog.position.x, y: dog.position.y + 60 * scale), velocity: CGVector(dx: CGFloat(i - 2) * 70 * scale, dy: 130 * scale), gravity: 320 * scale, life: 0.7, size: 14 * scale)
            }
            return
        }
        guard time > 0.8 else { return }
        bond -= 0.03
        if Int.random(in: 0..<3) == 0 {
            say(dog, ["Hết hồn! Đứng tim em!", "Chơi kỳ quá nha!"])
            finish()
            cat.perform(.roll, silent: true)
        } else {
            // Revenge.
            game = .chase
            catIsChasing = false
            hasSwapped = true
            sinceSwap = 0
            say(dog, ["Đứng lại đó!", "Mày tới số rồi mèo!"])
            pickWaypoint()
            enter(.run)
        }
    }

    // MARK: Race

    private func lineUp() {
        guard let area = dog.playground else { return finish() }
        // Towards the side with more room, one lane each.
        let right = spot.x < area.midX
        let y = min(max(spot.y, area.minY + 30 * scale), area.maxY)
        dog.act(.crawl, facingRight: right, at: CGPoint(x: dog.position.x, y: dog.position.y))
        cat.act(.crawl, facingRight: right, at: CGPoint(x: cat.position.x, y: cat.position.y))
        waypoint = CGPoint(x: right ? area.maxX : area.minX, y: y)
        say(dog, ["Một... hai...", "Vào chỗ... sẵn sàng...", "Ai thua giặt đồ!"])
        enter(.ready)
    }

    private func getReady() {
        guard time > 1.5 else { return }
        say(cat, ["CHẠY!", "Ba! Méo!"])
        // Neither knows who is faster today.
        let edge = CGFloat.random(in: -70...70)
        dog.go(to: CGPoint(x: waypoint.x, y: max(waypoint.y - 30 * scale, dog.playground?.minY ?? waypoint.y)), speed: (640 + edge) * speedScale)
        cat.go(to: CGPoint(x: waypoint.x, y: waypoint.y), speed: (640 - edge) * speedScale)
        enter(.fight)
    }

    private func race() {
        guard time > 0.4 else { return }
        let dogDone = !dog.isMoving, catDone = !cat.isMoving
        guard dogDone || catDone || time > 9 else { return }
        let winner = dogDone && catDone ? (Bool.random() ? dog : cat) : dogDone ? dog : cat, loser = winner === dog ? cat : dog
        bond += 0.01
        finish()
        winner.perform(.dance, silent: true)
        loser.perform(.roll, silent: true)
        say(winner, winner === dog ? ["Chân ngắn vô địch!", "Về nhất! Pate đâu?"] : ["Tui còn chưa chạy hết sức.", "Nhất! Cá đâu?"])
    }

    // MARK: Cuddle

    private func cuddle() {
        if step == 0 {
            guard time > 1.5 else { return }
            step = 1
            time = 0
            pose(.sleep, gap: 36)
            return
        }
        // Breathing, dreaming, now and then a heart.
        if fxClock > 1.6 {
            fxClock = 0
            step += 1
            let sleeper = step % 2 == 0 ? dog : cat
            sleeper.fx.emit(step % 5 == 0 ? .heart : .zzz, at: CGPoint(x: sleeper.position.x + 14 * scale, y: sleeper.position.y + 46 * scale), velocity: CGVector(dx: 8 * scale, dy: 24 * scale),
                            life: 2, size: 18 * scale, grow: 1.4, sway: 5 * scale)
        }
        let rested = min(dog.mind.needs.energy, cat.mind.needs.energy) > 0.75
        guard time > 45 || (rested && time > 14) else { return }
        bond += 0.05
        finish()
        for pet in [dog, cat] { pet.perform(.stretch, silent: true) }
        say(cat, ["Ông ngáy to quá.", "Ấm ghê. Mai ngủ tiếp."])
    }

    // MARK: Ending

    func stop() { if game != nil { finish() } }

    private func finish() {
        game = nil
        bond = min(max(bond + (0.5 - bond) * 0.08, 0), 1)
        pause = .random(in: 12...26)
        inviteAt = 0
        dog.leaveScene()
        cat.leaveScene()
    }

    /// One of them was taken away by the user.
    private func interrupted() {
        let left = dog.inScene ? dog : cat.inScene ? cat : nil
        finish()
        if let left { say(left, left === dog ? ["Ơ, đang chơi mà!", "Trả mèo cho em!"] : ["Ủa, con chó đâu rồi?", "Tui thắng vì nó bỏ cuộc."]) }
    }

    /// Only one of them talks at a time, so the bubbles never cover each other.
    private func say(_ pet: PetBrain, _ lines: [String]) {
        (pet === dog ? cat : dog).onHush()
        pet.onSay(lines.randomElement()!)
    }
}

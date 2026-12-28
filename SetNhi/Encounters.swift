import Foundation

/// What happens between Sét Nhí and the pets: whoever he brushes past gets a shock, and they play
/// games of their own. Pure logic like Duo; anything the user does to one of them ends the scene.
final class Encounters {
    enum Game: CaseIterable {
        case pat, chase, ride, levitate, concert, pounce

        var title: String {
            switch self {
            case .pat: return "Vuốt ve"
            case .chase: return "Đuổi robot"
            case .ride: return "Cưỡi corgi"
            case .levitate: return "Phép bay"
            case .concert: return "Trống hội"
            case .pounce: return "Vồ robot"
            }
        }

        /// Who can take part.
        func suits(_ species: Species) -> Bool { self == .ride ? species == .corgi : self == .pounce ? species == .cat : true }

        fileprivate var form: RobotForm { self == .levitate ? .mage : self == .concert ? .drums : .spark }
    }

    let robot: RobotBrain
    var pets: [PetBrain] { didSet { if game != nil { finish() } } }
    /// Off while the robot is hidden.
    var isOn = true { didSet { if !isOn, game != nil { finish() } } }
    private(set) var game: Game?
    private(set) var shocks = 0
    /// Looks for occasions by itself. Off while a Director plans the day.
    var isAutomatic = true
    /// How well each pet gets along with him, 0...1.
    var bonds: [Species: Double] = [:]
    /// A shock for a pet that is fully charged. True when it turned into something bigger.
    var onFull: (PetBrain) -> Bool = { _ in false }

    private var cast: [PetBrain] = []           // the pets in the scene
    private var step = 0
    private var time = 0.0                      // in the current step
    private var total = 0.0
    private var beat = 0.0
    private var pause = Double.random(in: 25...45)
    private var lastGame: Game?
    private var waypoint = CGPoint.zero
    private var laps = 0
    private var from = CGPoint.zero
    private var tingling: [ObjectIdentifier: Double] = [:]
    private var now = 0.0
    private var spokeAt = -10.0
    private var reply: [String]?

    init(robot: RobotBrain, pets: [PetBrain]) {
        self.robot = robot
        self.pets = pets
    }

    /// The robot sits on the corgi, so he is drawn in front of it.
    var isRiding: Bool { game == .ride && step == 2 }
    private var pet: PetBrain { cast[0] }
    private var scale: CGFloat { robot.scale }
    private var unit: CGFloat { max(scale, 0.7) }
    private func distance(_ p: PetBrain) -> CGFloat { hypot(p.position.x - robot.position.x, p.position.y - robot.position.y) }

    func available() -> [Game] { Game.allCases.filter { game in pets.contains { game.suits($0.mind.species) } } }

    // MARK: Tick

    /// Call before ticking the brains.
    func tick(dt: Double) {
        now += dt
        guard isOn else { return }
        brushPast()
        defer { speakUp() }
        guard let game else { return meet(dt: dt) }
        time += dt
        total += dt
        beat += dt
        if robot.isNeeded { return finish() }
        // A shock takes the pet out of the scene by itself.
        guard robot.inScene, cast.allSatisfy(\.inScene) else { return interrupted() }
        if step == 0 { return approach(game) }
        switch game {
        case .pat: pat()
        case .chase: chase()
        case .ride: ride()
        case .levitate: levitate()
        case .concert: concert()
        case .pounce: pounce()
        }
    }

    /// Call after ticking the brains: keeps the rider in the saddle.
    func settle() {
        guard isRiding, robot.inScene, !cast.isEmpty else { return }
        let bounce = pet.isMoving ? abs(sin(total * 13)) * 5 : 0
        robot.pose(.idle, facingLeft: pet.direction > 8, at: pet.position, lift: (31 + bounce) * scale)
    }

    /// Static electricity: walking, flying or being carried past a pet shocks it. Nobody's game is spoiled that way.
    private func brushPast() {
        for pet in pets where !cast.contains(where: { $0 === pet }) || game == nil {
            let id = ObjectIdentifier(pet)
            guard now >= tingling[id] ?? 0, robot.isLive, !pet.inScene,
                  abs(pet.position.x - robot.position.x) < 52 * scale, abs(pet.position.y - robot.position.y) < 34 * scale else { continue }
            guard shock(pet) else { continue }
            say(pet, pet.mind.species == .cat
                ? ["MÉOOO! Dựng hết lông rồi!", "Khèè! Đồ ổ điện biết đi!", "Tê râu tui rồi!"]
                : ["Á tê tê tê!", "Gâu gâu... giật giật!", "Ai cắm điện vào mông em vậy?"])
            if Int.random(in: 0..<2) == 0 { answer(["Ối, xin lỗi nha!", "Tĩnh điện đó, né ra!", "Quên dán băng keo rồi!"]) }
        }
    }

    @discardableResult
    private func shock(_ pet: PetBrain) -> Bool {
        if pet.mind.isCharged, onFull(pet) {
            shocks += 1
            tingling[ObjectIdentifier(pet)] = now + 40
            return true
        }
        guard pet.zap() else { return false }
        bond(pet, -0.015)
        shocks += 1
        tingling[ObjectIdentifier(pet)] = now + 20
        robot.discharge()
        return true
    }

    func bond(_ pet: PetBrain, _ step: Double) {
        let before = bonds[pet.mind.species] ?? 0.5
        bonds[pet.mind.species] = min(max(before + step, 0), 1)
    }

    /// How much sense a game makes between these two today.
    func appeal(_ game: Game) -> Double {
        guard let pet = pets.first(where: { game.suits($0.mind.species) && $0.canPlay }) else { return 0 }
        let friends = bonds[pet.mind.species] ?? 0.5, t = pet.mind.traits, n = pet.mind.needs
        switch game {
        case .pat: return 0.4 + 0.5 * t.clingy + 0.3 * friends
        case .chase: return n.energy < 0.3 ? 0 : 0.4 + 0.6 * t.playful
        case .ride: return n.energy < 0.35 ? 0 : 0.4 + 0.6 * friends
        case .levitate: return 0.7
        case .concert: return 0.8
        case .pounce: return n.energy < 0.3 ? 0 : 0.4 + 0.5 * t.playful + 0.3 * (1 - friends)
        }
    }

    private func meet(dt: Double) {
        guard isAutomatic else { return }
        pause -= dt
        guard pause <= 0, robot.canPlay else { return }
        let free = pets.filter(\.canPlay)
        let options = Game.allCases.filter { game in game != lastGame && free.contains { game.suits($0.mind.species) } }
        guard let next = options.randomElement() else { return }
        play(next)
    }

    // MARK: Starting

    /// Starts a game right away, wherever they are.
    func play(_ next: Game) {
        guard isOn, !robot.isHeld, !robot.isNeeded else { return }
        if game != nil { finish() }
        let able = pets.filter { next.suits($0.mind.species) && $0.roams && !$0.isQuiet && !$0.isHeld && !$0.isCarrying && $0.trick != .zapped && $0.trick != .fall }
        guard !able.isEmpty else { return }
        cast = next == .concert ? able : [able.min { distance($0) < distance($1) }!]
        game = next
        lastGame = next
        total = 0
        robot.enterScene(as: next.form)
        for pet in cast {
            pet.enterScene()
            pet.mind.think("Chơi với robot: \(next.title.lowercased())")
        }
        switch next {
        case .pat: robot.isInsulated = true; answer(["Tắt điện rồi, lại đây xoa đầu nào!", "Lại đây, không giật đâu!"])
        case .chase: say(pet, pet.mind.species == .cat ? ["Cái đèn nhấp nháy kia, đứng lại!", "Tia sáng! Bắt lấy!"] : ["Đồ chơi biết chạy kìa!", "Cho em gặm cái mào vàng đi!"])
        case .ride: robot.isInsulated = true; answer(["Cho quá giang miếng!", "Ngựa chiến của ta đâu?"])
        case .levitate: answer(["Úm ba la, bay lên!", "Đứng yên nha, phép mới học!"])
        case .concert: robot.isInsulated = true; answer(["Tập hợp! Mở hội thôi!", "Trống đâu? Quẩy đâu?"])
        case .pounce: say(pet, ["Suỵt... con mồi phát sáng...", "Hí hí, nó không thấy tui..."])
        }
        enter(0)
    }

    private func enter(_ next: Int) { step = next; time = 0; beat = 0 }

    /// Everyone goes to their marks.
    private func approach(_ game: Game) {
        if robot.isTransforming { time = 0; return }
        if game == .chase { pickWaypoint(); return enter(1) }
        if game == .pounce { return sneakUp() }
        if game == .concert {
            for (i, p) in cast.enumerated() { p.go(to: inside(CGPoint(x: robot.position.x + (i == 0 ? -92 : 92) * scale, y: robot.position.y - 6 * scale)), speed: 420 * unit) }
            guard time > 0.3, cast.allSatisfy({ !$0.isMoving }) || time > 6 else { return }
            return enter(1)
        }
        let gap: CGFloat = (game == .levitate ? 118 : game == .ride ? 40 : 50) * scale
        let side: CGFloat = robot.position.x < pet.position.x ? -1 : 1
        var mark = CGPoint(x: pet.position.x + side * gap, y: pet.position.y)
        if inside(mark).x != mark.x { mark.x = pet.position.x - side * gap }
        if hypot(mark.x - robot.position.x, mark.y - robot.position.y) < 6 || time > 7 {
            robot.stand()
            from = robot.position
            return enter(1)
        }
        robot.run(to: inside(mark), speed: 340 * unit)
    }

    private func inside(_ p: CGPoint) -> CGPoint {
        guard let r = robot.playground else { return p }
        return CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY))
    }

    private var robotIsLeft: Bool { robot.position.x < pet.position.x }

    private func every(_ interval: Double, _ action: () -> Void) { if beat >= interval { beat = 0; action() } }

    // MARK: Games

    /// Strokes the pet with the power off, if he remembers to keep it off.
    private func pat() {
        robot.pose(.idle, facingLeft: !robotIsLeft)
        pet.act(.love, facingRight: !robotIsLeft)
        every(0.24) {
            pet.fx.emit(.heart, at: CGPoint(x: pet.position.x + .random(in: -26...26) * scale, y: pet.position.y + 62 * scale), velocity: CGVector(dx: 0, dy: 44 * scale), life: 1.2, size: .random(in: 14...23) * scale, sway: 5 * scale)
        }
        guard time > 3 else { return }
        pet.mind.hadFun(0.1)
        let friend = pet
        if Int.random(in: 0..<5) < 2 {
            finish()
            shock(friend)
            answer(["Ối, còn sót tí điện!", "Lỡ tay bật công tắc!"])
        } else {
            say(friend, friend.mind.species == .cat ? ["Tay sắt mà êm ghê.", "Grừ... grừ... thêm tí."] : ["Tay sắt mà ấm ghê!", "Robot tốt! Gâu!"])
            finish()
        }
    }

    /// The pet takes him for a glowing toy. Catching him is not a good idea.
    private func chase() {
        if hypot(waypoint.x - robot.position.x, waypoint.y - robot.position.y) < 90 * unit || !robot.isMoving { pickWaypoint() }
        pet.go(to: robot.position, speed: (time > 4.5 ? 780 : 470) * unit, gap: 30 * scale)
        let hunter = pet
        if time > 2.5, distance(hunter) < 48 * scale {
            finish()
            shock(hunter)
            answer(["Đã bảo đừng cắn mà!", "Ai biểu gặm dây điện!"])
            say(hunter, hunter.mind.species == .cat ? ["Méo... mồi này có gai!"] : ["Đồ chơi này cắn lại em!"])
        } else if time > 11 {
            finish()
            hunter.perform(.tumble, silent: true)
            answer(["Chạy sao lại dòng điện!", "Nhanh như chớp!"])
        }
    }

    private func pickWaypoint() {
        guard let r = robot.playground else { return }
        var best = -CGFloat.infinity
        for _ in 0..<10 {
            let p = CGPoint(x: .random(in: r.minX...r.maxX), y: .random(in: r.minY...r.maxY))
            let run = hypot(p.x - robot.position.x, p.y - robot.position.y), away = hypot(p.x - pet.position.x, p.y - pet.position.y)
            let score = min(run, 600) + away - (run < 200 ? 500 : 0)
            if score > best { best = score; waypoint = p }
        }
        robot.run(to: waypoint, speed: 520 * unit)
    }

    /// Hops on the corgi for a gallop, until it has had enough.
    private func ride() {
        if step == 1 {
            let p = CGFloat(min(time / 0.35, 1))
            pet.act(.idle, facingRight: robotIsLeft)
            robot.pose(.idle, facingLeft: !robotIsLeft, at: CGPoint(x: from.x + (pet.position.x - from.x) * p, y: from.y + (pet.position.y - from.y) * p),
                       lift: (31 * p + 60 * p * (1 - p)) * scale)
            guard p >= 1 else { return }
            pet.jolt(-7)
            laps = 0
            waypoint = pet.position
            say(pet, ["Ơ, nặng quá nha!", "Lên xe! Giá mở cửa một cục xương!", "Gâu! Bám chắc!"])
            return enter(2)
        }
        guard step == 2, let r = pet.playground else { return finish() }
        if !pet.isMoving || hypot(waypoint.x - pet.position.x, waypoint.y - pet.position.y) < 70 * unit {
            laps += 1
            let left = pet.position.x > r.midX
            waypoint = CGPoint(x: left ? .random(in: r.minX...r.minX + r.width * 0.3) : .random(in: r.maxX - r.width * 0.3...r.maxX), y: .random(in: r.minY...r.minY + r.height * 0.6))
            pet.go(to: waypoint, speed: 520 * unit)
        }
        guard (laps > 3 && time > 4) || time > 8 else { return }
        let horse = pet, side: CGFloat = horse.direction > 8 ? 1 : -1
        horse.mind.hadFun(0.12)
        finish()
        tingling[ObjectIdentifier(horse)] = now + 4 // no shock while he tumbles off
        robot.launch(CGVector(dx: side * 620 * unit, dy: 180 * unit))
        horse.jolt(6)
        horse.perform(.dance, silent: true)
        say(horse, ["Hết giờ thuê rồi, xuống!", "Tới bến! Trả xương đây!"])
    }

    /// Lifts the pet with magic and, more or less gently, puts it back.
    private func levitate() {
        robot.pose(.act, facingLeft: !robotIsLeft)
        let up = CGFloat(min(time / 1.2, 1)), eased = up * up * (3 - 2 * up)
        pet.act(.held, facingRight: !robotIsLeft)
        pet.sceneLift = (92 * eased + 7 * sin(CGFloat(time) * 3) * eased) * scale
        every(0.12) {
            let a = CGFloat(total) * 5
            pet.fx.emit(Bool.random() ? .sparkle : .star, at: CGPoint(x: pet.position.x + cos(a) * 40 * scale, y: pet.position.y + pet.lift + (34 + sin(a) * 16) * scale), life: 0.6, size: 15 * scale, grow: 0.6, spin: 3)
        }
        if step == 1, time > 1.4 {
            step = 2                            // time keeps running, so the height does not jump
            say(pet, pet.mind.species == .cat ? ["Méo?! Đất đâu rồi?", "Thả tui xuống! Từ từ thôi!"] : ["Em bay! Em biết bay!", "Mẹ ơi, trên này thấy pate!"])
        }
        guard time > 4.6 else { return }
        let flyer = pet
        flyer.mind.hadFun(0.1)
        finish()                                // falls from here
        answer(["Úi, hết pin phép!", "Hạ cánh... hơi gắt."])
    }

    /// Drums, and everybody dances.
    private func concert() {
        robot.pose(.act, facingLeft: false)
        for (i, p) in cast.enumerated() { p.act(i == 0 && Int(time / 2.4) % 2 == 1 ? .howl : .dance, facingRight: p.position.x < robot.position.x) }
        every(0.2) {
            let player = cast.randomElement()!
            player.fx.emit([.note, .note, .star].randomElement()!, at: CGPoint(x: player.position.x + .random(in: -44...44) * scale, y: player.position.y + 66 * scale), velocity: CGVector(dx: .random(in: -20...20) * scale, dy: 50 * scale), life: 1.2, size: 20 * scale, sway: 6 * scale)
        }
        if step == 1, time > 2 { step = 2; say(cast.randomElement()!, ["Quẩy lên anh em ơi!", "Gâu gâu méo méo!", "Nhạc này bao cháy!"]) }
        guard time > 7 else { return }
        cast.forEach { $0.mind.hadFun(0.12) }
        finish()
        answer(["Cảm ơn khán giả!", "Hẹn gặp lại đêm mai!"])
    }

    /// The cat stalks him and lands on several thousand volts.
    private func sneakUp() {
        robot.stand()
        let side: CGFloat = pet.position.x < robot.position.x ? -1 : 1
        let far = distance(pet) > 320 * unit
        pet.go(to: inside(CGPoint(x: robot.position.x + side * 88 * scale, y: robot.position.y)), speed: (far ? 420 : 110) * unit, gait: far ? .normal : .crawl)
        guard (time > 0.3 && !pet.isMoving) || time > 12 else { return }
        pet.act(.crawl, facingRight: side < 0)
        from = pet.position
        enter(1)
    }

    private func pounce() {
        let side: CGFloat = from.x < robot.position.x ? -1 : 1, hunter = pet
        guard time > 0.8 else { return }        // wiggles first
        if step == 1 { step = 2; say(hunter, ["MÉOOO!", "HÙ!"]) }
        let p = CGFloat(min((time - 0.8) / 0.34, 1)), end = robot.position.x + side * 20 * scale
        hunter.sceneLift = 150 * scale * p * (1 - p)
        hunter.act(.box, facingRight: side < 0, at: CGPoint(x: from.x + (end - from.x) * p, y: from.y + (robot.position.y - from.y) * p))
        guard p >= 1 else { return }
        finish()
        shock(hunter)
        say(hunter, ["Méo méo méo... tê!", "Tui bỏ nghề săn!"])
        robot.change(to: .turtle)
        answer(["Giáp rùa! Ai đó?", "Bật giáp! Ủa, mèo hả?"])
    }

    // MARK: Ending

    func stop() { if game != nil { finish() } }

    private func finish() {
        let players = cast
        if total > 3 { players.forEach { bond($0, 0.02) } }
        game = nil
        cast = []
        step = 0
        pause = .random(in: 40...80)
        robot.leaveScene()
        players.forEach { $0.leaveScene() }
    }

    private func interrupted() {
        let left = cast.first(where: \.inScene)
        finish()
        if let left { say(left, left.mind.species == .cat ? ["Ủa, cục pin đâu rồi?"] : ["Ơ, robot đâu? Đang vui mà!"]) }
    }

    /// The pets comment on a bug that shows up, and on its end.
    func bugAppeared() {
        for pet in pets where pet.canPlay {
            if pet.mind.species == .cat { pet.perform(.playDead, silent: true); say(pet, ["Tui không thấy gì hết nha.", "Bug hả? Tui đang chết."]) }
            else { pet.perform(.howl, silent: true); say(pet, ["Gâu! Có bug kìa!", "Cố lên robot ơi!"]) }
        }
    }

    func bugBeaten() { for pet in pets where pet.canPlay { pet.perform(.dance, silent: true) } }

    /// Only one of them talks at a time, so the bubbles never cover each other.
    private func say(_ pet: PetBrain, _ lines: [String]) {
        robot.onHush()
        pets.forEach { if $0 !== pet { $0.onHush() } }
        spokeAt = now
        pet.onSay(lines.randomElement()!)
    }

    /// The robot's words; they wait until the pet has finished.
    private func answer(_ lines: [String]) { reply = lines }

    private func speakUp() {
        guard let lines = reply, now >= spokeAt + 1.7 else { return }
        reply = nil
        // Whatever is more important has the word.
        guard robot.announcing == nil, !robot.isHeld else { return }
        pets.forEach { $0.onHush() }
        spokeAt = now
        robot.speak(lines)
    }
}

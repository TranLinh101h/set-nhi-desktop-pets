import Foundation

/// The big fights: a superhero pet spars with Sét Nhí, or everybody takes on a rogue office machine.
/// Pure logic like Duo. Somebody carried off by the user is out; without fighters the fight ends.
final class Battle {
    enum Kind: Equatable { case spar, rogue(Rogue.Kind) }
    enum Phase { case ready, fight, cheer, after }

    let robot: RobotBrain
    var pets: [PetBrain] { didSet { if kind != nil { stop() } } }
    /// Off while the robot is hidden; the pets can fight without him.
    var hasRobot = true { didSet { if !hasRobot, kind == .spar { stop() } } }
    private(set) var kind: Kind?
    private(set) var phase = Phase.ready
    private(set) var rogue: Rogue?
    /// Hits each side of a sparring match has landed.
    private(set) var score = (pet: 0, robot: 0)
    var onRogue: (Rogue) -> Void = { _ in }
    /// Who won, once it is decided.
    var onEnd: (Kind, Bool) -> Void = { _, _ in }

    static let goal = 4                         // hits that win a sparring match
    static let limit = 60.0                     // seconds a superhero lasts

    private var cast: [Performer] = []
    private var time = 0.0                      // in the current phase
    private var total = 0.0
    private var step = 0
    private var blow: Blow?
    private var rest = 0.0                      // until the next blow
    private var turns = 0                       // blows in a row by the heroes
    private var nextUp = 0
    private var help: (pet: Double, robot: Double) = (0, 0)
    private var won = false
    private var lastByPet = Bool.random()
    private var raid: Raid?
    private var shots = 0
    private var hasRidden = false               // the cat on the vacuum cleaner
    private var tower: (step: Int, time: Double)?
    private var hasStacked = false
    private var now = 0.0
    private var spokeAt = -10.0

    /// One attack by a hero.
    private struct Blow {
        enum Outcome { case hit, miss, block }
        var attacker: Performer
        var isSpecial: Bool
        var outcome: Outcome
        var step = 0, time = 0.0
        var hasLanded = false
        var dashes = 0
    }

    /// One attack by the machine.
    private struct Raid { var target: Performer; var hits: Bool; var step = 0; var time = 0.0; var beat = 0.0 }

    init(robot: RobotBrain, pets: [PetBrain]) {
        self.robot = robot
        self.pets = pets
    }

    var isOn: Bool { kind != nil }
    /// Everybody stacked up for the final blow; the robot and the cat are drawn in front of the corgi.
    var isTower: Bool { (tower?.step ?? 0) >= 2 }
    var fighters: [PetBrain] { cast.compactMap { $0 as? PetBrain } }
    private var hero: PetBrain? { fighters.first }

    // MARK: Starting

    private func isReady(_ pet: PetBrain) -> Bool {
        pet.roams && !pet.isQuiet && !pet.isHeld && !pet.isCarrying && ![.zapped, .fall, .leap, .thrown].contains(pet.trick)
    }
    private var robotIsReady: Bool { hasRobot && !robot.isHeld && !robot.isUrgent && robot.foe == nil && !robot.isThrownAway }

    func canSpar(_ pet: PetBrain) -> Bool { kind == nil && robotIsReady && isReady(pet) }
    var canFightRogue: Bool { kind == nil && pets.contains(where: isReady) && robot.foe == nil }

    /// A friendly match between a pet and the robot.
    @discardableResult
    func spar(_ pet: PetBrain) -> Bool {
        guard canSpar(pet) else { return false }
        begin(.spar, [pet, robot])
        robot.enterScene(as: Self.fighters.randomElement()!)
        pet.enterScene()
        pet.mind.think("Biến hình!")
        pet.transform(hero: true)
        return true
    }

    /// Shows off alone when there is nobody to fight.
    @discardableResult
    func pose(_ pet: PetBrain) -> Bool {
        guard kind == nil, isReady(pet) else { return false }
        begin(.spar, [pet])
        pet.enterScene()
        pet.transform(hero: true)
        return true
    }

    /// Lets a machine in; everyone who is free fights it.
    @discardableResult
    func release(_ which: Rogue.Kind) -> Bool {
        guard canFightRogue, let home = pets.first?.playground else { return false }
        let able = pets.filter(isReady)
        begin(.rogue(which), able)
        let middle = CGPoint(x: able.map(\.position.x).reduce(0, +) / CGFloat(able.count), y: able.map(\.position.y).reduce(0, +) / CGFloat(able.count))
        let foe = Rogue(kind: which, area: home, scale: able[0].scale, awayFrom: middle)
        rogue = foe
        for pet in able {
            pet.enterScene()
            pet.mind.think("Có người máy phá!")
            pet.act(pet.mind.species == .cat ? .angry : .shock, facingRight: foe.position.x > pet.position.x)
        }
        if robotIsReady {
            cast.append(robot)
            robot.enterScene(as: Self.fighters.randomElement()!)
        }
        onRogue(foe)
        foe.speak(which.greeting)
        spokeAt = now
        return true
    }

    private static let fighters: [RobotForm] = [.sword, .shield, .hammer, .spear, .ninja, .bow, .cannon, .mage, .ice, .fire, .drill]

    private func begin(_ next: Kind, _ who: [Performer]) {
        kind = next
        cast = who
        rogue = nil
        score = (0, 0)
        help = (0, 0)
        total = 0
        blow = nil
        raid = nil
        tower = nil
        hasStacked = false
        hasRidden = false
        shots = 0
        turns = 0
        won = false
        rest = 0.4
        lastByPet = Bool.random()
        enter(.ready)
    }

    private func enter(_ next: Phase) { phase = next; time = 0; step = 0 }

    /// Ends it at once, e.g. because the user needs quiet.
    func stop() {
        guard kind != nil else { return }
        rogue?.flee()
        finish()
    }

    /// The user clicked on somebody during a fight, which cheers them on.
    func cheer(for who: Performer) -> Bool {
        guard kind != nil, phase == .fight, cast.contains(where: { $0 === who }) else { return false }
        if who === robot { help.robot = min(0.45, help.robot + 0.22) } else { help.pet = min(0.45, help.pet + 0.22) }
        who.burst([.sparkle, .star], count: 6, speed: 150, size: 17)
        who.jolt(4)
        return true
    }

    // MARK: Tick

    /// Call before ticking the brains.
    func tick(dt: Double) {
        now += dt
        rogue?.tick(dt: dt)
        if rogue?.mood == .gone { rogue = nil }
        guard let kind else { return }
        time += dt
        total += dt
        // Whoever was taken away, or has something more important to do, is out.
        if robot.inScene, robot.isUrgent, cast.contains(where: { $0 === robot }) { robot.leaveScene() }
        let before = cast.count
        cast.removeAll { !$0.inScene }
        if cast.count < before { blow = nil; raid = nil; tower = nil; rogue?.isSpinning = false }
        switch kind {
        case .spar:
            guard cast.count == before else { return interrupted() }
            spar(dt: dt)
        case .rogue:
            guard hero != nil else { stop(); return }
            hunt(dt: dt)
        }
        if total > Self.limit + 14 { stop() }   // never happens, but nobody may stay a superhero for ever
    }

    /// Call after ticking the brains: keeps riders where they belong.
    func settle() {
        if isTower, let dog = fighters.first(where: { $0.mind.species == .corgi }) {
            let bounce = abs(sin(CGFloat(total) * 13)) * 4, left = dog.direction > 8
            if robot.inScene { robot.pose(.idle, facingLeft: left, at: dog.position, lift: (31 + bounce) * dog.scale) }
            if let cat = fighters.first(where: { $0.mind.species == .cat }) {
                cat.act(.heroIdle, facingRight: !left, at: dog.position)
                cat.sceneLift = (robot.inScene ? 88 : 36) * dog.scale + bounce * dog.scale
            }
        }
        if let rogue, rogue.isSpinning, let cat = fighters.first(where: { $0.mind.species == .cat }) {
            cat.act(.heroComic, facingRight: rogue.turn > 0, at: CGPoint(x: rogue.position.x, y: rogue.position.y - 1))
            cat.sceneLift = 30 * rogue.scale * rogue.size
        }
    }

    // MARK: Sparring

    private func spar(dt: Double) {
        guard let pet = hero else { return stop() }
        guard cast.count > 1 else { return showOff(pet) }
        switch phase {
        case .ready:
            guard !pet.isMorphing, !robot.isTransforming, time > 0.3 else { return }
            if step == 0 {
                step = 1
                time = 0
                say(pet, pet.lines.hero)
                // Opposite each other, with room to swing.
                let left = pet.position.x < robot.position.x
                var middle = CGPoint(x: (pet.position.x + robot.position.x) / 2, y: (pet.position.y + robot.position.y) / 2)
                let gap = 100 * pet.yard
                if let r = pet.playground, r.width > gap * 3 { middle.x = min(max(middle.x, r.minX + gap * 1.4), r.maxX - gap * 1.4) }
                pet.head(to: pet.inside(CGPoint(x: middle.x + (left ? -gap : gap), y: middle.y)), speed: 560 * pet.yard)
                robot.head(to: pet.inside(CGPoint(x: middle.x + (left ? gap : -gap), y: middle.y)), speed: 420 * pet.yard)
                return
            }
            guard time > 0.4, (!pet.isMoving && !robot.isMoving) || time > 3 else { return }
            say(robot, ["Đấu tập nào! Nhẹ tay thôi nha!", "Ồ hố, siêu thú hả? Lên!", "Ai thua rửa chén!"])
            keepScore()
            enter(.fight)
        case .fight:
            if blow != nil { swing(dt: dt); return }
            faceEachOther(pet)
            if score.pet >= Self.goal || score.robot >= Self.goal || total > Self.limit - 10 { return decide(pet) }
            guard !robot.isTransforming else { return }
            rest -= dt
            guard rest <= 0 else { return }
            nextBlow(pet)
        case .cheer: afterwards(pet)
        case .after:
            // No hard feelings.
            if step == 0 {
                step = 1
                let side: CGFloat = pet.position.x < robot.position.x ? 1 : -1
                pet.head(to: pet.inside(CGPoint(x: robot.position.x - side * 46 * pet.scale, y: robot.position.y)), speed: 320 * pet.yard)
                robot.isInsulated = true
            }
            guard (time > 0.3 && !pet.isMoving) || time > 3 else { return }
            if step == 1 {
                step = 2
                time = 0
                pet.act(.love, facingRight: pet.position.x < robot.position.x)
                robot.wait(facingRight: robot.position.x < pet.position.x)
                say(won ? robot : pet, won ? ["Khá lắm! Mai tái đấu!", "Giỏi! Mình phục rồi!"] : pet.mind.species == .cat ? ["Tui nhường đó.", "Hừ, tại hôm nay trơn."] : ["Lần sau em thắng nha!", "Đánh vui ghê! Đói quá..."])
            }
            if Int(time * 5) != Int((time - dt) * 5) { pet.pop(.heart, above: 70, size: 18, life: 1.1) }
            if time > 2 { finish() }
        }
    }

    /// Alone on the desktop: one round through the air and a victory pose.
    private func showOff(_ pet: PetBrain) {
        guard !pet.isMorphing else { return }
        switch step {
        case 0:
            step = 1
            time = 0
            say(pet, pet.lines.hero)
            let r = pet.playground ?? CGRect(origin: pet.position, size: .zero)
            pet.head(to: CGPoint(x: pet.position.x < r.midX ? r.maxX - r.width * 0.1 : r.minX + r.width * 0.1, y: r.minY + r.height * 0.6), speed: 620 * pet.yard)
        case 1:
            guard (time > 0.3 && !pet.isMoving) || time > 5 else { return }
            step = 2
            time = 0
            pet.head(to: pet.inside(CGPoint(x: pet.position.x, y: pet.position.y - 260 * pet.yard)), speed: 520 * pet.yard)
        case 2:
            guard (time > 0.3 && !pet.isMoving) || time > 4 else { return }
            step = 3
            time = 0
            pet.perform(once: .heroSpecial, facingRight: true)
        case 3:
            guard time > 1 else { return }
            step = 4
            time = 0
            pet.flash()
            pet.celebrate(facingRight: true)
        case 4:
            guard time > 1.8 else { return }
            step = 5
            pet.transform(hero: false)
        default: finish()
        }
    }

    private func keepScore() {
        guard let pet = hero, cast.count > 1 else { return }
        pet.hearts = Hearts(left: max(0, Self.goal - score.robot), of: Self.goal)
        robot.hearts = Hearts(left: max(0, Self.goal - score.pet), of: Self.goal)
    }

    private func faceEachOther(_ pet: PetBrain) {
        let left = pet.position.x < robot.position.x
        if !pet.isMoving, pet.anim != .heroHurt || pet.isDone { pet.wait(facingRight: left) }
        if !robot.isTransforming { robot.wait(facingRight: !left) }
    }

    private func nextBlow(_ pet: PetBrain) {
        // They take turns, more or less; clicking on one of them helps.
        let byPet = Double.random(in: 0...1) < (lastByPet ? 0.3 : 0.7) + help.pet - help.robot
        lastByPet = byPet
        let edge = byPet ? help.pet - help.robot + (pet.mind.traits.brave - 0.5) * 0.3 : help.robot - help.pet
        let luck = Double.random(in: 0...1)
        let outcome: Blow.Outcome = luck < 0.62 + edge ? .hit : !byPet && luck > 0.84 ? .block : .miss
        help = (0, 0)
        let attacker: Performer = byPet ? pet : robot
        blow = Blow(attacker: attacker, isSpecial: byPet && Int.random(in: 0..<3) == 0, outcome: outcome)
        if outcome == .block {
            pet.act(.heroComic, facingRight: pet.position.x < robot.position.x)
            say(pet, pet.mind.species == .cat ? ["Khò... khò...", "Zzz... Ngủ Quyền..."] : ["Bụng Khiên!", "Boing! Bụng này là khiên!"])
        }
    }

    private func decide(_ pet: PetBrain) {
        won = score.pet == score.robot ? Bool.random() : score.pet > score.robot
        pet.mind.wasHero(won: won)
        onEnd(.spar, won)
        enter(.cheer)
        if won {
            pet.flash()
            pet.celebrate(facingRight: true)
            robot.wait(facingRight: robot.position.x < pet.position.x)
            say(pet, pet.mind.species == .cat ? ["Meo! Vô địch thiên hạ!", "Thắng! Cá thưởng đâu?"] : ["Chân ngắn vô đối! Gâu!", "Em thắng Sét Nhí rồi!"])
        } else {
            pet.transform(hero: false)
            robot.celebrate(facingRight: false)
            say(robot, ["Chiến binh vẫn là chiến binh!", "Thắng rồi! Ai cho pin nào?"])
        }
    }

    private func afterwards(_ pet: PetBrain) {
        if step == 0, time > (won ? 1.9 : 0.6) {
            step = 1
            if won { pet.transform(hero: false) } else { pet.act(.roll, facingRight: true) }
        }
        if time > 2.9, !pet.isMorphing { robot.change(to: .spark); enter(.after) }
    }

    // MARK: A blow

    private func aim(for attacker: Performer) -> (point: CGPoint, scale: CGFloat)? {
        if let rogue { return rogue.isAlive ? (rogue.position, rogue.scale * rogue.size) : nil }
        guard let pet = hero else { return nil }
        return attacker === robot ? (pet.position, pet.scale) : (robot.position, robot.scale)
    }

    private func swing(dt: Double) {
        guard var b = blow, let target = aim(for: b.attacker) else { blow = nil; rest = 0.3; return }
        defer { if blow != nil { blow = b } }
        b.time += dt
        let who = b.attacker, unit = who.yard, pet = who as? PetBrain
        let side: CGFloat = who.position.x < target.point.x ? -1 : 1    // where the attacker stands
        let isCat = pet?.mind.species == .cat
        let reach = pet == nil ? min(robot.form.reach * unit * 0.8, 150 * unit) : (b.isSpecial && isCat ? 74 : 62) * max(who.scale, 0.55)
        switch b.step {
        case 0:
            let spot = who.inside(CGPoint(x: target.point.x + side * reach, y: target.point.y))
            who.head(to: spot, speed: (pet == nil ? 480 : 700) * unit)
            guard (b.time > 0.12 && who.distance(to: spot) < 14 * max(who.scale, 0.5)) || b.time > 1.5 else { return }
            b.step = 1
            b.time = 0
            if let pet { pet.perform(once: b.isSpecial ? .heroSpecial : .heroStrike, facingRight: side < 0) }
            else { robot.stand(); robot.pose(.act, facingLeft: side > 0) }
            if b.isSpecial { say(who, isCat ? ["Cào Chớp!", "Chín mạng, ba nhát!"] : ["MÔNG SẤM!", "Tránh ra! Mông Sấm!"]) }
        case 1:
            if let pet { drive(pet, &b, side: side, target: target.point) }
            else if b.time > 0.36, b.dashes == 0 {
                b.dashes = 1
                if robot.form.reach > 150 { fire(from: robot, to: target) }
            }
            let impact = pet == nil ? 0.66 : b.isSpecial ? (isCat ? 0.72 : 0.56) : 0.26, length = pet == nil ? 1.08 : b.isSpecial ? 1.0 : 0.62
            if !b.hasLanded, b.time >= impact { b.hasLanded = true; land(b, target: target.point, side: side) }
            guard b.time >= length else { return }
            pet?.sceneLift = nil
            who.wait(facingRight: side < 0)
            // Room for the next one.
            if rogue == nil { who.shove(CGVector(dx: side * 330 * unit, dy: .random(in: -60...60) * unit)) }
            blow = nil
            rest = .random(in: 0.35...0.75)
        default: blow = nil
        }
    }

    /// The hero's own movement during its attack.
    private func drive(_ pet: PetBrain, _ b: inout Blow, side: CGFloat, target: CGPoint) {
        let unit = pet.yard, t = CGFloat(b.time)
        if !b.isSpecial {
            if b.dashes == 0, t > 0.14 { b.dashes = 1; pet.shove(CGVector(dx: -side * 330 * unit, dy: 0)) }
        } else if pet.mind.species == .cat {
            // Back and forth through the target.
            let dash = Int(t / 0.29)
            if dash >= b.dashes, b.dashes < 3 {
                b.dashes += 1
                let right = target.x > pet.position.x
                pet.shove(CGVector(dx: (right ? 1 : -1) * 860 * unit, dy: 0))
                pet.fx.emit(.sparkle, at: CGPoint(x: target.x, y: target.y + 44 * pet.scale), life: 0.35, size: 30 * pet.scale, grow: 1.3, front: true)
            }
        } else {
            let p = min(max((t - 0.16) / 0.38, 0), 1)
            pet.sceneLift = 88 * pet.scale * 4 * p * (1 - p)
            if b.dashes == 0, t > 0.18 { b.dashes = 1; pet.shove(CGVector(dx: -side * 210 * unit, dy: 0)) }
        }
    }

    private func fire(from who: Performer, to target: (point: CGPoint, scale: CGFloat)) {
        let start = CGPoint(x: who.position.x, y: who.position.y + 46 * who.scale), time: CGFloat = 0.3
        let end = CGPoint(x: target.point.x, y: target.point.y + 36 * target.scale)
        for i in 0..<3 {
            let spread = CGFloat(i - 1) * 10 * who.scale
            who.fx.emit(i == 1 ? .bolt : .sparkle, at: CGPoint(x: start.x, y: start.y + spread), velocity: CGVector(dx: (end.x - start.x) / time, dy: (end.y - start.y) / time), life: Double(time) * 1.05, size: 24 * who.scale, spin: 6, front: true)
        }
    }

    private func land(_ b: Blow, target: CGPoint, side: CGFloat) {
        let who = b.attacker, unit = who.yard
        if b.isSpecial, let pet = who as? PetBrain, pet.mind.species == .corgi { pet.flash(); pet.jolt(-8); pet.burst([.dust], count: 8, at: pet.position, speed: 190, size: 34, gravity: 0) }
        if let rogue {
            guard b.outcome == .hit else { if Int.random(in: 0..<2) == 0 { rogue.speak(["Hụt rồi, lêu lêu!", "Chậm quá!"]) }; return }
            rogue.strike(from: side, damage: (rogue.isStuck ? 2 : 1) + (b.isSpecial && rogue.kind.isBoss ? 1 : 0))
            if rogue.hits == 0 { return triumph() }
            return
        }
        guard let pet = hero else { return }
        let byPet = who === pet, victim: Performer = byPet ? robot : pet
        switch b.outcome {
        case .hit:
            victim.fx.emit(.bang, at: CGPoint(x: target.x, y: target.y + 42 * victim.scale), life: 0.4, size: (b.isSpecial ? 78 : 58) * victim.scale, grow: 1.3, front: true)
            victim.burst([.star, .bolt], count: b.isSpecial ? 9 : 5)
            victim.jolt(-7)
            victim.shove(CGVector(dx: -side * (b.isSpecial ? 760 : 520) * unit, dy: 0))
            if byPet { score.pet += 1 } else { score.robot += 1; pet.perform(once: .heroHurt, facingRight: side > 0) }
            keepScore()
            if Int.random(in: 0..<3) == 0 { say(victim, byPet ? ["Ui da! Khá đó!", "Móp giáp rồi!"] : pet.mind.species == .cat ? ["Méo! Rụng ria tui!", "Đau nha!"] : ["Ẳng! Ẳng!", "Ui, cái mông em!"]) }
            // A new form, a new chance.
            if byPet, score.pet < Self.goal { robot.change(to: Self.fighters.filter { $0 != robot.form }.randomElement()!) }
        case .miss:
            victim.shove(CGVector(dx: -side * 150 * unit, dy: (Bool.random() ? 1 : -1) * 260 * unit))
            victim.jolt(5)
            victim.pop(.sparkle, above: 60)
            if Int.random(in: 0..<3) == 0 { say(victim, ["Hụt!", "Né đẹp chưa!", "Gió không!"]) }
        case .block:
            who.fx.emit(.bang, at: CGPoint(x: target.x + side * 26 * pet.scale, y: target.y + 40 * pet.scale), life: 0.4, size: 60 * pet.scale, grow: 1.3, front: true)
            who.shove(CGVector(dx: side * 820 * unit, dy: 0))
            who.jolt(-8)
            // Tripping over a sleeping cat counts.
            if pet.mind.species == .cat { score.pet += 1; keepScore() }
        }
    }

    // MARK: Against a machine

    private func hunt(dt: Double) {
        guard let rogue else {
            // It got away, or its last sparks are gone.
            if phase == .ready || phase == .fight { flown() } else { homecoming() }
            return
        }
        switch phase {
        case .ready:
            for (i, pet) in fighters.enumerated() where !pet.isHero && !pet.isMorphing && time > 0.9 + 0.9 * Double(i) { pet.transform(hero: true) }
            rogue.goal = CGPoint(x: (rogue.position.x + (pets.first?.playground?.midX ?? rogue.position.x)) / 2, y: rogue.position.y)
            if step < fighters.count, fighters[step].isHero { say(fighters[step], fighters[step].lines.hero); step += 1 }
            guard fighters.allSatisfy({ $0.isHero && !$0.isMorphing }), !robot.inScene || !robot.isTransforming else { return }
            rest = 0.2
            enter(.fight)
        case .fight:
            guard rogue.isAlive else { return rogue.hits == 0 ? triumph() : flown() }
            if total > Self.limit - 6, blow == nil, raid == nil, tower == nil { rogue.flee(); return flown() }
            if tower != nil { return stack(rogue, dt: dt) }
            if raid != nil { return defend(rogue, dt: dt) }
            surround(rogue)
            if blow != nil { return swing(dt: dt) }
            rest -= dt
            guard rest <= 0 else { return }
            if rogue.kind.isBoss, rogue.hits <= 3, !hasStacked, fighters.count + (robot.inScene ? 1 : 0) > 1, fighters.contains(where: { $0.mind.species == .corgi }) {
                hasStacked = true
                tower = (0, 0)
                say(fighters.first { $0.mind.species == .corgi }!, ["Cả bọn, leo lên! THÁP SIÊU THÚ!"])
                return
            }
            if turns >= (rogue.isStuck ? 9 : rogue.kind.isBoss ? 1 : 2) || (turns == 1 && !rogue.isStuck && Bool.random()) { return startRaid(rogue) }
            guard rogue.mood == .roaming || rogue.isStuck else { return }
            turns += 1
            nextUp += 1
            let able = cast.filter { !($0 === robot) || !robot.isTransforming }
            guard !able.isEmpty else { return }
            let attacker = able[nextUp % able.count], boost = attacker === robot ? help.robot : help.pet
            help = (0, 0)
            blow = Blow(attacker: attacker, isSpecial: attacker !== robot && Int.random(in: 0..<3) == 0, outcome: rogue.isStuck || Double.random(in: 0...1) < (rogue.kind.isBoss ? 0.58 : 0.74) + boost ? .hit : .miss)
        case .cheer, .after: homecoming()
        }
    }

    /// Those who are not attacking stay close and keep an eye on it.
    private func surround(_ rogue: Rogue) {
        for (i, who) in cast.enumerated() {
            if let b = blow, b.attacker === who { continue }
            let side: CGFloat = i % 2 == 0 ? -1 : 1, lane = CGFloat(i / 2 + (cast.count > 2 && i == 2 ? 1 : 0))
            var post = CGPoint(x: rogue.position.x + side * (142 + 26 * lane) * who.yard, y: rogue.position.y + (i == 2 ? 74 : i == 1 ? 14 : -10) * who.yard)
            if let r = who.playground, post.x < r.minX || post.x > r.maxX { post.x = rogue.position.x - side * (150 + 60 * (lane + 1)) * who.yard }
            post = who.inside(post)
            if who.distance(to: post) > (who.isMoving ? 12 : 58) * who.yard { who.head(to: post, speed: 460 * who.yard) }
            else if !who.isMoving || who === robot {
                if let pet = who as? PetBrain, pet.anim == .heroHurt, !pet.isDone { continue }
                if who === robot, robot.isTransforming { continue }
                who.wait(facingRight: rogue.position.x > who.position.x)
            }
        }
    }

    private func startRaid(_ rogue: Rogue) {
        guard rogue.mood == .roaming, let target = cast.randomElement() else { return }
        turns = 0
        let boost = target === robot ? help.robot : help.pet
        raid = Raid(target: target, hits: Double.random(in: 0...1) > 0.58 + boost)
        rogue.face(target.position)
        rogue.wind()
    }

    private func defend(_ rogue: Rogue, dt: Double) {
        guard var r = raid else { return }
        defer { if raid != nil { raid = r } }
        guard rogue.isAlive else { raid = nil; return }
        r.time += dt
        r.beat += dt
        surround(rogue)
        let target = r.target, unit = target.yard, side: CGFloat = target.position.x < rogue.position.x ? -1 : 1
        if r.step == 0 {
            guard r.time > 0.5 else { return }
            r.step = 1
            r.time = 0
            r.beat = 1
            rogue.face(target.position)
            rogue.attack()
            if now - spokeAt > 2.5 { rogue.speak(rogue.kind.attack); spokeAt = now }
            return
        }
        func done(stuck: Double = 0) {
            raid = nil
            rest = stuck > 0 ? 0.25 : .random(in: 0.3...0.6)
            if stuck > 0 { rogue.getStuck(for: stuck) } else { rogue.calm() }
        }
        switch rogue.kind {
        case .printer:
            if r.beat > 0.16, r.step < 4 {
                r.beat = 0
                r.step += 1
                let from = rogue.mouth, to = CGPoint(x: target.position.x, y: target.position.y + 34 * target.scale), fly: CGFloat = 0.42
                rogue.fx.emit(.paper, at: from, velocity: CGVector(dx: (to.x - from.x) / fly, dy: (to.y - from.y) / fly + 60 * unit), gravity: 290 * unit, life: Double(fly), size: 26 * unit, spin: 9, front: true)
            }
            guard r.time > 0.85 else { return }
            suffer(target, r.hits, side: side)
            shots += 1
            if shots % 3 == 0 { rogue.speak(["KẸT GIẤY!!! Khoan đã!", "Ọc... kẹt... giấy..."]); spokeAt = now; done(stuck: 2.6) } else { done() }
        case .vacuum:
            if let cat = fighters.first(where: { $0.mind.species == .cat }), !hasRidden, shots >= 1 {
                // A cat on a vacuum cleaner: the end of it.
                hasRidden = true
                say(cat, ["Xe mới của tui nè!", "Meo! Chạy đi, taxi!"])
                rogue.getStuck(for: 3.2)
                rogue.isSpinning = true
                raid = nil
                rest = 2.4
                rogue.strike(from: 1, damage: max(1, rogue.hits - 1))
                return
            }
            // Everything that is not nailed down goes in.
            let mouth = rogue.mouth, pull = CGFloat(min(r.time / 0.9, 1)) * 0.075
            if target === robot { robot.stand() }
            target.shove(CGVector(dx: (mouth.x - target.position.x) * pull * 45, dy: (rogue.position.y - target.position.y) * pull * 45))
            if r.beat > 0.05 {
                r.beat = 0
                let a = CGFloat.random(in: -0.7...0.7), far = 110 * unit, dir: CGFloat = rogue.facesLeft ? -1 : 1
                rogue.fx.emit(Bool.random() ? .dust : .swirl, at: CGPoint(x: mouth.x + dir * cos(a) * far, y: mouth.y + sin(a) * far), velocity: CGVector(dx: -dir * cos(a) * far / 0.35, dy: -sin(a) * far / 0.35), life: 0.35, size: 20 * unit, grow: 0.4, spin: 6)
            }
            guard r.time > 1 else { return }
            shots += 1
            suffer(target, r.hits, side: side)
            done()
        case .clock:
            if r.beat > 0.28, r.step < 4 {
                r.beat = 0
                r.step += 1
                rogue.flash()
                for s in [-1, 1] as [CGFloat] { rogue.fx.emit(.wave, at: CGPoint(x: rogue.position.x + s * 40 * unit, y: rogue.position.y + 60 * unit), velocity: CGVector(dx: s * 260 * unit, dy: 0), life: 0.55, size: 40 * unit, grow: 1.7, angle: s < 0 ? .pi : 0, front: true) }
            }
            guard r.time > 0.95 else { return }
            for who in cast { suffer(who, who === target ? r.hits : Int.random(in: 0..<4) == 0, side: who.position.x < rogue.position.x ? -1 : 1) }
            done()
        }
    }

    private func suffer(_ who: Performer, _ hurts: Bool, side: CGFloat) {
        who.shove(CGVector(dx: side * (hurts ? 560 : 240) * who.yard, dy: hurts ? 0 : (Bool.random() ? 1 : -1) * 240 * who.yard))
        guard hurts else { who.jolt(5); who.pop(.sparkle, above: 60); return }
        who.jolt(-7)
        who.burst([.star, .drop], count: 5)
        if let pet = who as? PetBrain { pet.perform(once: .heroHurt, facingRight: side < 0) }
        if now - spokeAt > 2, Int.random(in: 0..<2) == 0 { say(who, who === robot ? ["Ui! Giáp mới mà!", "Chơi vậy ai chơi lại!"] : ["Ui da!", "Đau quá sếp ơi!", "Không sao, còn đánh được!"]) }
    }

    /// The final blow: the robot rides the corgi, with the cat on his head.
    private func stack(_ rogue: Rogue, dt: Double) {
        guard var t = tower, let dog = fighters.first(where: { $0.mind.species == .corgi }) else { tower = nil; return }
        defer { if tower != nil { tower = t } }
        t.time += dt
        let riders = cast.filter { $0 !== dog }
        switch t.step {
        case 0:
            dog.wait(facingRight: rogue.position.x > dog.position.x)
            for (i, who) in riders.enumerated() where !(who === robot && robot.isTransforming) { who.head(to: dog.inside(CGPoint(x: dog.position.x + (i == 0 ? -34 : 34) * dog.scale, y: dog.position.y)), speed: 620 * dog.yard) }
            guard (t.time > 0.3 && riders.allSatisfy { !$0.isMoving || $0.distance(to: dog.position) < 60 * dog.scale }) || t.time > 2.2 else { return }
            t = (1, 0)
            riders.forEach { $0.jolt(6) }
        case 1:
            guard t.time > 0.15 else { return }
            t = (2, 0)
            dog.jolt(-7)
            dog.flash()
            // Whoever is on top speaks, or the bubble would be hidden behind the others.
            if let cat = riders.first(where: { $0 is PetBrain }) { say(cat, ["XÔNG LÊNNNN!", "MÉOOOO!"]) } else { say(riders.first ?? dog, ["XÔNG LÊNNNN!"]) }
        case 2:
            // Holds the pose for a moment.
            guard t.time > 0.8 else { return }
            t = (3, 0)
        default:
            dog.head(to: rogue.position, speed: 860 * dog.yard)
            guard dog.distance(to: rogue.position) < 52 * dog.yard || t.time > 2.5 else { return }
            tower = nil
            let side: CGFloat = dog.position.x < rogue.position.x ? -1 : 1
            dog.flash()
            dog.burst([.bang, .star, .bolt], count: 10, speed: 260, size: 26)
            for who in riders {
                (who as? PetBrain)?.sceneLift = nil
                who.shove(CGVector(dx: side * .random(in: 200...420) * who.yard, dy: .random(in: 40...160) * who.yard))
            }
            if riders.contains(where: { $0 === robot }) { robot.wait(facingRight: side < 0) }
            dog.shove(CGVector(dx: side * 260 * dog.yard, dy: 0))
            rogue.strike(from: side, damage: rogue.hits)
            triumph()
        }
    }

    private func triumph() {
        guard phase == .fight else { return }
        blow = nil
        raid = nil
        won = true
        enter(.cheer)
        for pet in fighters { pet.mind.wasHero(won: true) }
        if let kind { onEnd(kind, true) }
    }

    private func flown() {
        guard phase != .cheer, phase != .after else { return }
        blow = nil
        raid = nil
        tower = nil
        won = false
        for pet in fighters { pet.sceneLift = nil; pet.mind.wasHero(won: false) }
        if let kind { onEnd(kind, false) }
        enter(.cheer)
    }

    /// Celebrates or shrugs, takes the costumes off and goes home.
    private func homecoming() {
        if step == 0 {
            guard time > 0.35 else { return }
            // Side by side first: after a tower they stand in one spot.
            step = 1
            time = 0
            let row = cast.sorted { $0.position.x < $1.position.x }, middle = row.map(\.position.x).reduce(0, +) / CGFloat(max(row.count, 1))
            for (i, who) in row.enumerated() {
                (who as? PetBrain)?.sceneLift = nil
                let place = who.inside(CGPoint(x: middle + (CGFloat(i) - CGFloat(row.count - 1) / 2) * 96 * who.scale, y: who.position.y))
                if row.contains(where: { $0 !== who && $0.distance(to: who.position) < 70 * who.scale }) { who.head(to: place, speed: 380 * who.yard) }
            }
        }
        if step == 1 {
            guard time > 1.4 || cast.allSatisfy({ !$0.isMoving }) else { return }
            step = 2
            time = 0
            for who in cast {
                if won { who.celebrate(facingRight: true) } else { who.wait(facingRight: true); who.pop(.question) }
            }
            if let pet = hero { say(pet, won ? (pet.mind.species == .cat ? ["Dọn dẹp xong. Cá đâu?", "Dễ như ăn cá!"] : ["Văn phòng an toàn rồi sếp!", "Thắng rồi! Gâu gâu!"]) : ["Chạy mất tiêu rồi!", "Lần sau biết tay!"]) }
        }
        if step == 2, time > (won ? 2.6 : 1.4) {
            step = 3
            fighters.forEach { $0.transform(hero: false) }
            if robot.inScene { robot.change(to: .spark) }
        }
        if step == 3, time > (won ? 3.4 : 2.2), fighters.allSatisfy({ !$0.isMorphing }), rogue == nil || rogue?.isAlive == false { finish() }
    }

    // MARK: Ending

    private func finish() {
        let players = cast
        kind = nil
        cast = []
        blow = nil
        raid = nil
        tower = nil
        for who in players {
            if let pet = who as? PetBrain { pet.leaveScene() } else { robot.leaveScene() }
        }
    }

    private func interrupted() {
        let left = cast.first
        finish()
        if let pet = left as? PetBrain { say(pet, pet.mind.species == .cat ? ["Ủa, chạy rồi hả? Tui thắng."] : ["Ơ, đang đánh mà!"]) } else if left != nil { robot.speak(["Hoà nha, đối thủ bị xách đi rồi!"]) }
    }

    /// Only one of them talks at a time, so the bubbles never cover each other.
    private func say(_ who: Performer, _ lines: [String]) {
        for other in cast where other !== who { other.hush() }
        spokeAt = now
        who.speak(lines)
    }
}

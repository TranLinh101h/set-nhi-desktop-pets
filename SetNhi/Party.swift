import Foundation

/// Something lying about or in the air that belongs to nobody: a cup, a laser dot, a lucky envelope.
struct Toy: Equatable { var kind: FXKind; var position: CGPoint; var size: CGFloat; var angle: CGFloat = 0; var opacity: CGFloat = 1 }
/// Drawn between two mouths or two pairs of hands.
struct Rope: Equatable {
    var from: CGPoint
    var to: CGPoint
    /// Where the red mark is, from 0 to 1; nil for a rope without one.
    var knot: CGFloat?
    /// How far the middle is above the straight line, or below it.
    var bow: CGFloat = 0
}

/// Games for whoever is there. Pure logic like Duo; anything the user does to one of the players ends the game.
final class Party {
    enum Game: String, CaseIterable, Codable {
        case hide, laser, conga, cup, tug, box, lion
        // The comic ones, see Comedy.swift.
        case meeting, photo, skip, banana, cloud, statue, magic, hiccup, copycat, drama, cool, gym

        /// Played for laughs.
        static let comedy: [Game] = [.meeting, .photo, .skip, .banana, .cloud, .statue, .magic, .hiccup, .copycat, .drama, .cool, .gym]
        static let classic = allCases.filter { !comedy.contains($0) }

        var title: String {
            switch self {
            case .meeting: return "Họp khẩn"
            case .photo: return "Chụp hình"
            case .skip: return "Nhảy dây"
            case .banana: return "Vỏ chuối"
            case .cloud: return "Mây đen"
            case .statue: return "Đứng hình"
            case .magic: return "Ảo thuật"
            case .hiccup: return "Nấc cụt"
            case .copycat: return "Nhại"
            case .drama: return "Giả xỉu"
            case .cool: return "Đeo kính"
            case .gym: return "Thể dục"
            case .hide: return "Trốn tìm"
            case .laser: return "Đèn laser"
            case .conga: return "Rồng rắn"
            case .cup: return "Đẩy cốc"
            case .tug: return "Kéo co"
            case .box: return "Hộp giấy"
            case .lion: return "Múa lân"
            }
        }

        /// What the user can do in it, or what it is about.
        var hint: String {
            switch self {
            case .laser: return "Đốm đỏ chạy theo chuột trong 20 giây."
            case .tug: return "Bấm vào đứa bạn muốn giúp."
            case .statue: return "Để yên chuột thì chúng lén lại gần, động chuột là đứng hình."
            case .drama: return "Lăn ra xỉu. Rê chuột lại vỗ về là hết."
            case .gym: return "Rủ bạn đứng dậy vươn vai, uống nước."
            case .meeting: return "Họp gấp năm phút, kết luận chẳng đâu vào đâu."
            case .cool: return "Khoe chiến tích rồi đeo kính râm."
            default: return title
            }
        }

        /// Whether these can play it.
        func suits(corgi: Bool, cat: Bool, robot: Bool) -> Bool {
            switch self {
            case .hide, .conga, .tug: return [corgi, cat, robot].filter { $0 }.count >= 2 && (corgi || cat)
            case .laser: return corgi || cat
            case .cup, .box: return cat
            case .lion: return corgi
            case .meeting, .magic: return robot && (corgi || cat)
            case .skip: return corgi && cat && robot
            case .copycat: return corgi && cat
            case .photo, .banana, .cloud, .statue, .hiccup, .drama, .cool, .gym: return corgi || cat
            }
        }
    }

    let robot: RobotBrain
    var pets: [PetBrain] { didSet { if game != nil { stop() } } }
    var hasRobot = true { didSet { if !hasRobot, game != nil { stop() } } }
    private(set) var game: Game?
    var toys: [Toy] = []
    var rope: Rope?
    /// Window edges to hide behind and to push cups from.
    var ledges: [Ledge] = []

    var cast: [Performer] = []
    var step = 0
    var time = 0.0                      // in the current step
    var total = 0.0
    var beat = 0.0
    var count = 0
    /// Which of its jokes a comic game tells this time.
    var act = 0
    var now = 0.0
    private var spokeAt = -10.0
    var spot = CGPoint.zero
    var from = CGPoint.zero
    var ledge: Ledge?
    var trail: [CGPoint] = []
    var pull: CGFloat = 0
    var drift: CGFloat = 0
    var dot = CGPoint.zero
    var cursor = CGPoint.zero
    var cursorMoved = -10.0
    /// The user holds the laser; otherwise it dances by itself.
    private var isGuided = false
    var help: [ObjectIdentifier: CGFloat] = [:]

    init(robot: RobotBrain, pets: [PetBrain]) {
        self.robot = robot
        self.pets = pets
    }

    var dog: PetBrain? { cast.compactMap { $0 as? PetBrain }.first { $0.mind.species == .corgi } }
    var cat: PetBrain? { cast.compactMap { $0 as? PetBrain }.first { $0.mind.species == .cat } }
    var scale: CGFloat { cast.first?.scale ?? 1 }
    var unit: CGFloat { max(scale, 0.7) }
    var area: CGRect { cast.first?.playground ?? CGRect(x: 0, y: 0, width: 800, height: 500) }

    private func isReady(_ pet: PetBrain) -> Bool {
        pet.roams && !pet.isQuiet && !pet.isHeld && !pet.isCarrying && ![.zapped, .fall, .leap, .thrown].contains(pet.trick)
    }
    private var robotIsReady: Bool { hasRobot && !robot.isHeld && !robot.isNeeded && !robot.isThrownAway }

    func canPlay(_ game: Game) -> Bool {
        let able = pets.filter(isReady).map(\.mind.species)
        return game.suits(corgi: able.contains(.corgi), cat: able.contains(.cat), robot: robotIsReady)
    }

    // MARK: Starting

    /// `guided`: the laser follows the cursor.
    func play(_ next: Game, guided: Bool = false) {
        guard game == nil, canPlay(next) else { return }
        let able = pets.filter(isReady), dogs = able.filter { $0.mind.species == .corgi }, cats = able.filter { $0.mind.species == .cat }
        var players: [Performer] = able
        switch next {
        case .hide, .tug: if able.count < 2 { players.append(robot) }
        case .conga: if robotIsReady { players.insert(robot, at: 0) }
        case .laser: break
        case .cup, .box: players = cats + dogs
        case .lion:
            players = dogs + cats
            if robotIsReady { players.append(robot) }
        case .meeting, .photo, .skip, .banana, .magic, .hiccup, .gym:
            if robotIsReady { players.append(robot) }
        case .cloud, .statue, .copycat: break
        // One has the stage, the other one has an opinion.
        case .drama, .cool: if Bool.random() { players.reverse() }
        }
        cast = players
        act = 0
        game = next
        step = 0
        time = 0
        total = 0
        beat = 0
        count = 0
        toys = []
        rope = nil
        trail = []
        help = [:]
        isGuided = guided
        for who in players {
            if let pet = who as? PetBrain { pet.enterScene(); pet.mind.think("Đang chơi: \(next.title.lowercased())") }
            else { robot.enterScene(as: next == .lion ? .drums : next == .magic ? .mage : .spark); robot.isInsulated = true }
        }
    }

    func stop() { if game != nil { finish() } }

    /// A click on one of the players during a tug of war gives it strength.
    func cheer(for who: Performer) -> Bool {
        guard game == .tug, step == 1, cast.contains(where: { $0 === who }) else { return false }
        help[ObjectIdentifier(who), default: 0] += 26 * unit
        who.jolt(5)
        who.pop(.sparkle)
        return true
    }

    func enter(_ next: Int) { step = next; time = 0; beat = 0 }
    func every(_ interval: Double, _ action: () -> Void) { if beat >= interval { beat = 0; action() } }
    func clamp(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(p.x, area.minX), area.maxX), y: min(max(p.y, area.minY), area.maxY)) }

    // MARK: Tick

    /// Call before ticking the brains.
    func tick(dt: Double, cursor mouse: CGPoint) {
        now += dt
        if hypot(mouse.x - cursor.x, mouse.y - cursor.y) > 0.5 { cursorMoved = now }
        cursor = mouse
        guard let game else { return }
        time += dt
        total += dt
        beat += dt
        if robot.inScene, robot.isUrgent { return interrupted() }
        guard cast.allSatisfy(\.inScene) else { return interrupted() }
        if total > 55 { return finish() }
        switch game {
        case .hide: hide()
        case .laser: laser(dt: dt)
        case .conga: conga()
        case .cup: cup(dt: dt)
        case .tug: tug(dt: dt)
        case .box: box(dt: dt)
        case .lion: lion()
        default: comedy(game, dt: dt)
        }
    }

    /// Sends them to their places; true once everybody is there, or when it takes too long.
    func gather(_ places: [(who: Performer, at: CGPoint)], speed: CGFloat = 420, within limit: Double = 5) -> Bool {
        var isReady = true
        for (who, place) in places {
            let p = clamp(place)
            guard who.distance(to: p) > 24 * unit else { continue }
            who.head(to: p, speed: speed * unit)
            isReady = false
        }
        return isReady && time > 0.3 || time > limit
    }

    // MARK: Hide and seek

    private func hide() {
        let seeker = cast[cast.count > 1 && cast[1] === robot ? 1 : 0], hider = cast[seeker === cast[0] ? 1 : 0]
        guard let pet = hider as? PetBrain else { return finish() }
        switch step {
        case 0:
            // Where to: behind a window if there is one, else half off the screen.
            let far = area.width * 0.3
            ledge = ledges.filter { $0.y < area.maxY - 40 * scale && $0.y > area.minY + 130 * scale && $0.to - $0.from > 150 * scale && $0.from < area.maxX - 80 * scale && $0.to > area.minX + 80 * scale }
                .max { abs(($0.from + $0.to) / 2 - seeker.position.x) < abs(($1.from + $1.to) / 2 - seeker.position.x) }
            if let ledge { spot = CGPoint(x: min(max((ledge.from + ledge.to) / 2 + .random(in: -40...40) * scale, area.minX), area.maxX), y: ledge.y) } else {
                // Beyond the edge of the screen, the far one first; not where the user types.
                let y = min(max(seeker.position.y + .random(in: -far...far) * 0.4, area.minY), area.maxY), edges = [area.minX - 88 * scale, area.maxX + 88 * scale]
                let hidden = (seeker.position.x > area.midX ? edges : edges.reversed()).map { CGPoint(x: $0, y: y) }.first { p in
                    !pet.areas.contains { $0.contains(p) } && !pet.fields.contains { $0.frame.insetBy(dx: -40 * scale, dy: 0).intersects(Clearing.body(at: p, scale: scale)) }
                }
                guard let hidden else { say(pet, ["Chỗ đâu mà trốn!", "Trống trơn vầy trốn đi đâu?"]); return finish() }
                spot = hidden
            }
            say(seeker, ["Úp mặt nè. Năm, mười...", "Trốn đi! Đếm tới ba nha!"])
            pet.head(to: ledge == nil ? clamp(spot) : clamp(CGPoint(x: spot.x, y: spot.y - 90 * scale)), speed: 560 * unit)
            enter(1)
        case 1:
            turnAway(seeker)
            every(1.1) {
                count += 1
                if count <= 3 { say(seeker, [["Một...", "Hai...", "Ba!"][count - 1]]) }
            }
            guard (time > 0.3 && !pet.isMoving) || time > 8 else { return }
            from = pet.position
            // Something is in the way, such as a text field that has just appeared.
            if ledge == nil, pet.distance(to: clamp(spot)) > 60 * unit { say(pet, ["Kẹt đường rồi, khỏi trốn!", "Chơi trò khác đi, hết chỗ trốn."]); return finish() }
            enter(2)
        case 2:
            // Slips into its hiding place.
            turnAway(seeker)
            let p = CGFloat(min(time / 0.6, 1)), hidden = hiding(peek: 0)
            if ledge != nil {
                pet.curtain = p > 0.55 ? spot.y : nil
                let up = CGPoint(x: spot.x, y: spot.y + 6 * scale), q = min(p / 0.55, 1), r = max(0, (p - 0.55) / 0.45)
                pet.act(.held, facingRight: true, at: CGPoint(x: from.x + (up.x - from.x) * q, y: (from.y + (up.y - from.y) * q + 50 * scale * 4 * q * (1 - q)) * (1 - r) + hidden.y * r))
            } else { pet.act(.crawl, facingRight: spot.x > from.x, at: CGPoint(x: from.x + (hidden.x - from.x) * p, y: spot.y)) }
            guard p >= 1, count >= 3 || time > 3 else { return }
            count = 0
            say(seeker, ["Đi tìm nè!", "Ra ngay, thấy rồi nha!"])
            enter(3)
        case 3:
            // Two wrong guesses, while a pair of ears comes up now and then.
            peek(pet)
            if !seeker.isMoving, beat > 1.3 || count == 0 {
                beat = 0
                count += 1
                if count > 3 { return enter(4) }
                if count > 1 { seeker.pop(.question); say(seeker, ["Không có...", "Ủa? Đâu ta?", "Khịt khịt... mùi quen quen."]) }
                if count == 3 { seeker.wait(facingRight: spot.x > seeker.position.x); return }
                seeker.head(to: CGPoint(x: .random(in: area.minX...area.maxX), y: .random(in: area.minY...area.minY + area.height * 0.4)), speed: 330 * unit)
            }
            if seeker.isMoving { beat = 0 }
        case 4:
            peek(pet)
            seeker.head(to: clamp(CGPoint(x: spot.x + (spot.x > area.midX ? -70 : 70) * scale, y: ledge == nil ? spot.y : spot.y - 96 * scale)), speed: 420 * unit)
            guard (time > 0.4 && !seeker.isMoving) || time > 5 else { return }
            seeker.wait(facingRight: spot.x > seeker.position.x)
            seeker.pop(.bang)
            say(seeker, ["THẤY RỒI!", "Á à! Lòi cái tai kìa!"])
            pet.jolt(-6)
            enter(5)
        case 5:
            // Jumps out.
            let p = CGFloat(min(time / 0.45, 1)), hidden = hiding(peek: 0), out = clamp(CGPoint(x: spot.x + (spot.x > area.midX ? 40 : -40) * scale, y: ledge == nil ? spot.y : spot.y - 90 * scale))
            pet.curtain = ledge != nil && p < 0.4 ? spot.y : nil
            pet.act(.shock, facingRight: seeker.position.x > spot.x, at: CGPoint(x: hidden.x + (out.x - hidden.x) * p, y: hidden.y + (out.y - hidden.y) * p + 70 * scale * 4 * p * (1 - p)))
            guard p >= 1 else { return }
            enter(6)
        default:
            seeker.celebrate(facingRight: true)
            pet.act(time < 0.7 ? .shock : .roll, facingRight: true)
            if time > 0.8, count < 9 { count = 9; say(pet, pet.mind.species == .cat ? ["Tui cho tìm thấy đó.", "Tại cái tai tui đẹp quá."] : ["Sao biết hay vậy?", "Em nín thở rồi mà!"]) }
            if time > 2.6 { everyoneHadFun(0.12); finish() }
        }
        if let old = ledge, step < 6 {
            // The window moved or was closed: found.
            guard let current = ledges.first(where: { $0.id == old.id }), abs(current.y - old.y) < 2, abs(current.windowX - old.windowX) < 2 else {
                pet.curtain = nil
                pet.jolt(-5)
                say(pet, ["Ơ, chỗ trốn của em!"])
                return finish()
            }
        }
    }

    private func hiding(peek: CGFloat) -> CGPoint {
        ledge != nil ? CGPoint(x: spot.x, y: spot.y - (92 - 40 * peek) * scale) : CGPoint(x: spot.x + (spot.x > area.midX ? -1 : 1) * 34 * peek * scale, y: spot.y)
    }

    private func peek(_ pet: PetBrain) {
        let t = total.truncatingRemainder(dividingBy: 2.6), up = CGFloat(t < 1.2 ? sin(t / 1.2 * Double.pi) : 0)
        if ledge != nil { pet.curtain = spot.y }
        pet.act(ledge == nil ? .crawl : .idle, facingRight: spot.x < area.midX, at: hiding(peek: up))
    }

    func turnAway(_ who: Performer) {
        if let pet = who as? PetBrain { pet.face(8, .sit) } else { who.wait(facingRight: true) }
    }

    // MARK: The laser dot

    private func laser(dt: Double) {
        let r = area
        if step == 0 {
            dot = isGuided ? cursor : CGPoint(x: r.midX, y: r.minY + r.height * 0.3)
            drift = .random(in: 0...6)
            for pet in cast { pet.pop(.question) }
            if let first = cast.first { say(first, ["Đốm đỏ! ĐỐM ĐỎ!", "Cái gì đỏ đỏ kìa?!"]) }
            enter(1)
        }
        guard step == 1 else {
            toys = []
            for case let pet as PetBrain in cast { pet.act(.sit, facingRight: pet.position.x < dot.x) }
            if count == 0 { count = 1; cast.forEach { $0.pop(.question) }; if let one = cast.randomElement() { say(one, ["Ủa... đâu rồi?", "Biến mất tiêu!", "Nó ở dưới chân tui hả?"]) } }
            if time > 2 { everyoneHadFun(0.15); finish() }
            return
        }
        let t = CGFloat(total)
        // Follows the hand, and wanders about by itself as soon as the hand rests.
        let isLed = isGuided && now - cursorMoved < 1.5
        let target = isLed ? cursor : CGPoint(x: r.midX + r.width * 0.42 * sin(t * 1.05 + drift), y: r.minY + r.height * (0.22 + 0.2 * sin(t * 1.7 + drift)))
        let blend = CGFloat(1 - exp(-dt * (isLed ? 22 : isGuided ? 3 : 9)))
        dot = CGPoint(x: dot.x + (target.x - dot.x) * blend + sin(t * 41) * 0.7, y: dot.y + (target.y - dot.y) * blend)
        toys = [Toy(kind: .laser, position: dot, size: (34 + 4 * sin(t * 17)) * max(scale, 0.6))]
        for (i, who) in cast.enumerated() {
            guard let pet = who as? PetBrain else { continue }
            let away = pet.distance(to: dot), key = ObjectIdentifier(pet), jump = help[key] ?? 0
            if jump > 0 {
                // In the air, paws first.
                let p = min(1, 1 - jump + CGFloat(dt) / 0.36)
                help[key] = p >= 1 ? 0 : 1 - p
                pet.sceneLift = p >= 1 ? nil : 46 * scale * 4 * p * (1 - p)
                pet.act(.box, facingRight: dot.x > pet.position.x)
                if p >= 1 { pet.jolt(-5); pet.pop(.sparkle, above: 20); if Int.random(in: 0..<4) == 0 { say(pet, ["Bắt được! ...Ủa?", "Trượt!", "Nó xuyên qua tay tui!"]) } }
            } else if away < 86 * scale, beat > 0.7 + 0.35 * Double(i) {
                beat = 0
                help[key] = 1
                pet.shove(CGVector(dx: (dot.x - pet.position.x) * 4.4, dy: (dot.y - pet.position.y) * 4.4))
                pet.act(.box, facingRight: dot.x > pet.position.x)
            } else if away > 60 * scale { pet.go(to: clamp(CGPoint(x: dot.x + CGFloat(i) * 40 * scale, y: dot.y - 10 * scale)), speed: (away > 300 * unit ? 700 : 430) * unit, gap: 22 * scale) }
            else if !pet.isMoving { pet.act(.crawl, facingRight: dot.x > pet.position.x) }
        }
        if time > (isGuided ? 20 : 13) { cast.forEach { ($0 as? PetBrain)?.sceneLift = nil }; count = 0; enter(2) }
    }

    // MARK: Dragon-snake in a row

    private func conga() {
        guard let leader = cast.first else { return finish() }
        let gap = 74 * scale
        if step == 0 {
            say(leader, ["Rồng rắn lên mây!", "Nối đuôi nhau nào!"])
            trail = [leader.position]
            nextTurn(leader)
            enter(1)
        }
        if hypot((trail.last ?? .zero).x - leader.position.x, (trail.last ?? .zero).y - leader.position.y) > 5 * scale { trail.append(leader.position) }
        if trail.count > 220 { trail.removeFirst(trail.count - 220) }
        if step == 1 {
            if !leader.isMoving || leader.distance(to: spot) < 70 * unit { nextTurn(leader) }
            for (i, who) in cast.enumerated().dropFirst() { who.head(to: point(behind: gap * CGFloat(i)), speed: 420 * unit) }
            every(2.4) {
                let verse = ["Rồng rắn lên mây", "Có cây lúc lắc", "Hỏi thăm thầy thuốc", "Có nhà hay không?"]
                say(cast[count % cast.count], [verse[count % verse.count]])
                cast[count % cast.count].pop(.note)
                count += 1
            }
            if time > 11 {
                say(leader, ["Thầy thuốc bắt khúc đuôi nè!", "Bắt cái đuôi!"])
                enter(2)
            }
            return
        }
        guard let tail = cast.last else { return finish() }
        if step == 2 {
            // The head goes for the tail.
            leader.head(to: tail.position, speed: 560 * unit)
            if !tail.isMoving || tail.distance(to: spot) < 60 * unit { nextTurn(tail) }
            if cast.count > 2 { cast[1].head(to: point(behind: gap), speed: 460 * unit) }
            guard leader.distance(to: tail.position) < 50 * scale || time > 3.5 else { return }
            tail.burst([.star, .note], count: 7)
            say(tail, ["Á! Bị bắt rồi!", "Buông cái đuôi ra!"])
            enter(3)
        }
        cast.forEach { $0.celebrate(facingRight: true) }
        if time > 2.2 { everyoneHadFun(0.14); finish() }
    }

    private func nextTurn(_ who: Performer) {
        let r = area
        var best = -CGFloat.infinity
        for _ in 0..<8 {
            let p = CGPoint(x: .random(in: r.minX...r.maxX), y: .random(in: r.minY...r.minY + r.height * 0.7)), d = who.distance(to: p)
            let score = min(d, 420 * unit) - abs(p.y - who.position.y) * 0.4 + .random(in: 0...90)
            if score > best { best = score; spot = p }
        }
        who.head(to: spot, speed: (step == 2 ? 480 : 300) * unit)
    }

    /// A place on the leader's track, so far behind him.
    private func point(behind length: CGFloat) -> CGPoint {
        var left = length
        for i in stride(from: trail.count - 1, to: 0, by: -1) {
            let a = trail[i], b = trail[i - 1], d = hypot(a.x - b.x, a.y - b.y)
            if d >= left { let p = left / max(d, 0.01); return CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p) }
            left -= d
        }
        return trail.first ?? .zero
    }

    // MARK: The cup

    private func cup(dt: Double) {
        guard let cat else { return finish() }
        let size = 40 * max(scale, 0.55), half = size * 0.42
        if step == 0 {
            // On top of a window if one is in reach, close to its end; else on the floor.
            ledge = ledges.filter { $0.y < area.maxY && $0.y > area.minY + 120 * scale && $0.to - $0.from > 190 * scale && $0.from > area.minX - 20 && $0.to < area.maxX + 20 }.randomElement()
            if let ledge {
                from = CGPoint(x: ledge.to - 74 * scale, y: ledge.y)
                cat.head(to: clamp(CGPoint(x: from.x - 60 * scale, y: ledge.y - 110 * scale)), speed: 380 * unit)
            } else {
                from = clamp(CGPoint(x: cat.position.x + (cat.position.x < area.midX ? 190 : -40) * scale, y: cat.position.y))
                cat.head(to: CGPoint(x: from.x - 60 * scale, y: from.y), speed: 260 * unit)
            }
            spot = from
            drift = 0
            pull = 0
            say(cat, ["Ồ. Một cái cốc.", "Cốc của ai để đây ta?"])
            enter(1)
        }
        let nose = CGPoint(x: spot.x - 46 * scale, y: spot.y)
        if step < 4 { toys = [Toy(kind: .cup, position: CGPoint(x: spot.x, y: spot.y + half), size: size)] }
        if let dog, step < 4 {
            let seat = clamp(CGPoint(x: from.x + 130 * scale, y: (ledge == nil ? from.y : area.minY) - 6 * scale))
            if step == 1, dog.distance(to: seat) > 60 * scale { dog.head(to: seat, speed: 340 * unit) } else if !dog.isMoving { dog.act(.sit, facingRight: false) }
        }
        switch step {
        case 1:
            guard (time > 0.3 && !cat.isMoving) || time > 5 else { return }
            pull = cat.position.x
            drift = cat.position.y
            enter(2)
        case 2:
            // Hops up beside it.
            let p = CGFloat(min(time / 0.42, 1))
            cat.act(p < 1 && ledge != nil ? .held : .sit, facingRight: true, at: CGPoint(x: pull + (nose.x - pull) * p, y: drift + (nose.y - drift) * p + (ledge == nil ? 0 : 60 * scale * 4 * p * (1 - p))))
            guard time > 1.2 else { return }
            count = 0
            enter(3)
        case 3:
            // Push, look at the user, push.
            let push = time.truncatingRemainder(dividingBy: 1.5)
            if push < 0.5 {
                cat.act(.pawR, facingRight: true, at: CGPoint(x: cat.position.x, y: spot.y))
                if push > 0.2, count == Int(time / 1.5) { count += 1; spot.x += 25 * scale; cat.jolt(2); if count == 2 { say(cat, ["Nhìn tui nè. Tui đẩy đó.", "Rớt là tại trọng lực nha."]) } }
            } else { cat.act(.sit, facingRight: false, at: CGPoint(x: min(cat.position.x + 40 * scale * CGFloat(dt), spot.x - 40 * scale), y: spot.y)) }
            guard count >= 3, push > 0.3 else { return }
            pull = 0
            drift = ledge == nil ? from.y : area.minY + 4
            enter(4)
        case 4:
            // Gravity.
            pull += 1_500 * max(scale, 0.6) * CGFloat(dt)
            spot.x += 60 * scale * CGFloat(dt)
            spot.y -= (ledge == nil ? 0 : pull * CGFloat(dt))
            let tip = CGFloat(min(time / 0.45, 1)) * 1.6
            toys = [Toy(kind: .cup, position: CGPoint(x: spot.x, y: spot.y + half), size: size, angle: -tip - (ledge == nil ? 0 : CGFloat(time) * 5))]
            cat.act(.sit, facingRight: true)
            guard ledge == nil ? time > 0.45 : spot.y <= drift else { return }
            spot.y = drift
            cat.fx.emit(.bang, at: CGPoint(x: spot.x, y: spot.y + half), life: 0.4, size: 52 * scale, grow: 1.3)
            let audience: Performer = dog ?? cat
            audience.burst([.drop, .star], count: 8, at: CGPoint(x: spot.x, y: spot.y + half), speed: 200, size: 15)
            if let dog { dog.act(.shock, facingRight: false); dog.jolt(-7); say(dog, ["Á! Bể rồi! Không phải em!", "Em làm chứng! Mèo làm đó!"]) } else { say(cat, ["Ối. Lỡ chân.", "Trọng lực vẫn hoạt động."]) }
            enter(5)
        default:
            toys = [Toy(kind: .brokenCup, position: CGPoint(x: spot.x, y: spot.y + half * 0.7), size: size * 1.1, opacity: CGFloat(min(1, max(0, (3.4 - time) / 0.6))))]
            cat.act(time < 1.6 ? .sit : .groom, facingRight: true)
            if time > 0.8 { dog?.act(.sit, facingRight: false) }
            if time > 1.7, count < 9 { count = 9; say(cat, ["Ai làm bể vậy ta?", "Dọn đi, đồ hầu."]) }
            if time > 3.6 { everyoneHadFun(0.12); finish() }
        }
    }

    // MARK: Tug of war

    private func tug(dt: Double) {
        guard cast.count == 2 else { return finish() }
        let left = cast[0].position.x <= cast[1].position.x ? 0 : 1, gap = 66 * scale
        if step == 0 {
            if count == 0 {
                count = 1
                from = CGPoint(x: (cast[0].position.x + cast[1].position.x) / 2, y: (cast[0].position.y + cast[1].position.y) / 2)
                from.x = min(max(from.x, area.minX + 210 * unit), max(area.minX + 210 * unit, area.maxX - 210 * unit))
                pull = 0
                drift = 0
                say(cast[0], ["Kéo co! Thua rửa chén!", "Dây này của tui!"])
            }
            guard gather([(cast[left], CGPoint(x: from.x - gap, y: from.y)), (cast[1 - left], CGPoint(x: from.x + gap, y: from.y))], speed: 440) else { return }
            enter(1)
        }
        let a = cast[left], b = cast[1 - left]
        if step == 1 {
            // Back and forth; positive = to the right.
            drift += (.random(in: -900...900) - drift * 0.8) * CGFloat(dt) * 6
            let boost = (help[ObjectIdentifier(b)] ?? 0) - (help[ObjectIdentifier(a)] ?? 0)
            help = help.mapValues { $0 * CGFloat(exp(-dt * 0.8)) }
            pull += (drift * 0.55 + boost * 3 + pull * CGFloat(time) * 0.10) * CGFloat(dt)
            if time < 4 { pull = min(max(pull, -90 * unit), 90 * unit) }   // nobody loses before it got exciting
            let shake = sin(CGFloat(time) * 24) * 1.6 * scale
            for (who, side) in [(a, -1), (b, 1)] as [(Performer, CGFloat)] {
                let p = clamp(CGPoint(x: from.x + pull + side * gap + shake, y: from.y))
                if let pet = who as? PetBrain { pet.act(.angry, facingRight: side < 0, at: p) } else { robot.pose(.act, facingLeft: side > 0, at: p) }
            }
            tie(a, b)
            every(0.3) {
                let who = pull > 0 ? a : b
                who.fx.emit(.dust, at: CGPoint(x: who.position.x, y: who.position.y + 3 * scale), velocity: CGVector(dx: (pull > 0 ? 1 : -1) * 60 * scale, dy: 20 * scale), life: 0.4, size: 20 * scale, grow: 1.5)
            }
            if count == 1, time > 2 { count = 2; say(a, ["Hự... hự...", "Dô ta nào!"]) }
            if count == 2, time > 4 { count = 3; say(b, ["Buông ra! Của tui!", "Grrr... nặng quá!"]) }
            guard abs(pull) > 120 * unit || time > 9 else { return }
            count = pull > 0 ? 1 - left : left  // the winner
            enter(2)
            return
        }
        let winner = cast[min(count, 1)], loser = cast[1 - min(count, 1)]
        rope = nil
        everyoneHadFun(0.12)
        let side: CGFloat = winner.position.x > loser.position.x ? 1 : -1
        loser.burst([.star, .bang], count: 6)
        say(winner, ["Thắng! Dây về tay!", "Vô địch kéo co!"])
        let players = cast
        finish()
        for who in players {
            if let pet = who as? PetBrain { if who === loser { pet.launch(CGVector(dx: side * 760 * unit, dy: 60 * unit)) } else { pet.perform(.dance, silent: true) } }
            else if who === loser { robot.launch(CGVector(dx: side * 520 * unit, dy: 60 * unit)) }
        }
    }

    private func tie(_ a: Performer, _ b: Performer) {
        func mouth(_ who: Performer, _ side: CGFloat) -> CGPoint { CGPoint(x: who.position.x + side * 30 * scale, y: who.position.y + (who === robot ? 26 : 36) * scale) }
        rope = Rope(from: mouth(a, 1), to: mouth(b, -1), knot: 0.5 - min(max(pull / (300 * unit), -0.3), 0.3))
    }

    // MARK: The cardboard box

    private func box(dt: Double) {
        guard let cat else { return finish() }
        switch step {
        case 0:
            spot = clamp(CGPoint(x: min(max(cat.position.x, area.minX + 110 * unit), area.maxX - 110 * unit), y: cat.position.y))
            cat.head(to: spot, speed: 300 * unit)
            if let dog { dog.head(to: clamp(CGPoint(x: spot.x + (spot.x < area.midX ? 230 : -230) * unit, y: spot.y)), speed: 300 * unit) }
            guard (time > 0.3 && cast.allSatisfy { !$0.isMoving }) || time > 4 else { return }
            cat.burst([.dust], count: 8, speed: 120, size: 46, gravity: 0)
            say(cat, ["Hộp! Vừa khít người tui!", "Nhà mới của tui."])
            enter(1)
        case 1:
            cat.act(.boxed, facingRight: (dog?.position.x ?? area.midX) > cat.position.x)
            guard let dog else {
                // Nobody to fool: it looks around for a while.
                if count == 0, time > 3 { count = 1; say(cat, ["Tui là món quà.", "Đừng mở. Có mèo."]) }
                if time > 8 { everyoneHadFun(0.12); finish() }
                return
            }
            dog.act(time < 1 ? .idle : .sit, facingRight: cat.position.x > dog.position.x)
            guard time > 1.8 else { return }
            dog.pop(.question)
            say(dog, ["Hộp gì đây? Đồ ăn hả?", "Ai giao hàng vậy ta?"])
            count = 0
            enter(2)
        case 2:
            guard let dog else { return finish() }
            // The box comes closer whenever the corgi looks the other way.
            let side: CGFloat = dog.position.x > cat.position.x ? 1 : -1, sneaks = time.truncatingRemainder(dividingBy: 2) > 0.8
            if sneaks { dog.face(side > 0 ? 3 : 13) } else { dog.act(.idle, facingRight: side < 0) }
            let gap = abs(dog.position.x - cat.position.x)
            cat.act(.boxed, facingRight: side > 0, at: CGPoint(x: cat.position.x + (sneaks && gap > 74 * scale ? side * 88 * unit * CGFloat(dt) : 0), y: cat.position.y))
            if sneaks { every(0.2) { cat.fx.emit(.dust, at: CGPoint(x: cat.position.x - side * 26 * scale, y: cat.position.y + 3 * scale), life: 0.4, size: 16 * scale, grow: 1.4) } }
            if count == 0, time > 3 { count = 1; say(dog, ["Ủa... nó gần hơn hồi nãy?", "Hình như cái hộp có mắt."]) }
            guard gap < 80 * scale || time > 9 else { return }
            cat.jolt(-8)
            cat.flash()
            say(cat, ["HÙ!!!", "MÉOOO! Bất ngờ chưa!"])
            dog.act(.shock, facingRight: side < 0)
            dog.jolt(-7)
            dog.burst([.drop, .star], count: 7)
            enter(3)
        default:
            cat.act(.boxed, facingRight: true)
            if time > 0.9 { dog?.act(.sit, facingRight: (dog?.position.x ?? 0) < cat.position.x) }
            if time > 1.4, count < 5 { count = 5; if let dog { say(dog, ["Hết hồn! Cho em vô với!", "Đồ hộp gì kỳ vậy!"]) } }
            if time > 3.2 { everyoneHadFun(0.14); finish() }
        }
    }

    // MARK: Lion dance

    private func lion() {
        guard let dog else { return finish() }
        let t = CGFloat(total), high = 120 * scale
        switch step {
        case 0:
            if robot.inScene, robot.isTransforming { time = 0; return }
            spot = clamp(CGPoint(x: min(max(dog.position.x, area.minX + 160 * unit), max(area.minX + 160 * unit, area.maxX - 160 * unit)), y: dog.position.y))
            var places: [(who: Performer, at: CGPoint)] = [(dog, spot)]
            if let cat { places.append((cat, CGPoint(x: spot.x - 150 * unit, y: spot.y))) }
            if robot.inScene { places.append((robot, CGPoint(x: spot.x + 150 * unit, y: spot.y))) }
            guard gather(places, within: 4) else { return }
            dog.burst([.dust], count: 8, speed: 120, size: 46, gravity: 0)
            dog.flash()
            say(dog, ["Múa lân đây! Tùng cắc tùng!", "Lân corgi xin ra mắt!"])
            enter(1)
        case 1, 2:
            let side = sin(t * 1.5)
            dog.act(.lion, facingRight: cos(t * 1.5) > 0, at: clamp(CGPoint(x: spot.x + side * 74 * unit, y: spot.y)))
            if robot.inScene { robot.pose(.act, facingLeft: true) }
            cat?.act(.dance, facingRight: true)
            every(0.24) {
                let who = cast.randomElement()!
                who.fx.emit([.note, .firework, .sparkle].randomElement()!, at: CGPoint(x: who.position.x + .random(in: -50...50) * scale, y: who.position.y + .random(in: 70...110) * scale), velocity: CGVector(dx: 0, dy: 30 * scale), life: 0.9, size: .random(in: 16...28) * scale, grow: 1.2, spin: 1)
            }
            // A lucky envelope comes down; the lion snaps it.
            let down = step == 1 ? 0 : CGFloat(min(time / 1.4, 1))
            if step == 2 { toys = [Toy(kind: .envelope, position: CGPoint(x: spot.x, y: spot.y + high + 150 * scale * (1 - down)), size: 34 * max(scale, 0.6), angle: 0.16 * sin(t * 5))] }
            if step == 1, time > 4.5 { say(cat ?? dog, ["Lì xì kìa! Đớp đi!", "Phong bao đỏ!"]); enter(2) }
            if step == 2, time > 1.7 { from = dog.position; enter(3) }
        case 3:
            let p = CGFloat(min(time / 0.6, 1))
            dog.act(.lion, facingRight: spot.x > from.x, at: CGPoint(x: from.x + (spot.x - from.x) * min(1, p * 2), y: spot.y))
            dog.sceneLift = 78 * scale * 4 * p * (1 - p)
            toys = p < 0.5 ? [Toy(kind: .envelope, position: CGPoint(x: spot.x, y: spot.y + high), size: 34 * max(scale, 0.6))] : []
            guard p >= 1 else { return }
            dog.sceneLift = nil
            dog.jolt(-6)
            dog.flash()
            dog.burst([.firework, .star, .envelope], count: 10, speed: 230, size: 24)
            say(dog, ["Chúc mừng năm mới!", "An khang thịnh vượng, pate đầy chén!", "Năm mới tiền vô như nước!"])
            enter(4)
        default:
            dog.act(.lion, facingRight: true)
            if robot.inScene { robot.pose(.act, facingLeft: true) }
            cat?.act(.dance, facingRight: true)
            every(0.3) { dog.burst([.firework], count: 2, at: CGPoint(x: dog.position.x + .random(in: -90...90) * scale, y: dog.position.y + .random(in: 80...130) * scale), speed: 60, size: 34, gravity: 0) }
            if time > 3 { everyoneHadFun(0.18); finish() }
        }
    }

    // MARK: Ending

    func everyoneHadFun(_ amount: Double) {
        for case let pet as PetBrain in cast { pet.mind.hadFun(amount); pet.mind.traits.drift(\.playful, 0.008) }
    }

    func finish() {
        let players = cast
        game = nil
        cast = []
        toys = []
        rope = nil
        for who in players {
            if let pet = who as? PetBrain { pet.leaveScene() } else { robot.leaveScene() }
        }
    }

    private func interrupted() {
        let left = cast.first { $0.inScene }
        finish()
        if let left { left.speak(["Ơ, đang chơi mà!", "Bỏ cuộc hả? Tính thua nha!"]) }
    }

    /// Only one of them talks at a time, so the bubbles never cover each other.
    func say(_ who: Performer, _ lines: [String]) {
        for other in cast where other !== who { other.hush() }
        spokeAt = now
        who.speak(lines)
    }
}

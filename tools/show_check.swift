// Headless check of the group games, the director, and what the pets learn and plan. Run: ./tools/check.sh
import Foundation

@main
enum ShowCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; if failures < 40 { print("FAIL \(what)") } } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)
    static let window = Ledge(id: 7, windowX: 420, from: 420, to: 1020, y: 520)

    final class World {
        let robot = RobotBrain(position: CGPoint(x: 800, y: 200)), dog = PetBrain(position: CGPoint(x: 300, y: 120)), cat = PetBrain(position: CGPoint(x: 1100, y: 140), species: .cat)
        let party: Party, battle: Battle, meet: Encounters, duo: Duo, director: Director
        var said: [String] = [], t = 0.0, cursor: CGPoint?, biggest: CGFloat = 0, idle = 1.0, isFocusing = false, isFull = false
        var date = Date(timeIntervalSince1970: 1_798_000_000)
        let hasRobot: Bool

        init(scale: CGFloat = 1, dogs: Bool = true, cats: Bool = true, robots: Bool = true) {
            hasRobot = robots
            let pets = (dogs ? [dog] : []) + (cats ? [cat] : [])
            party = Party(robot: robot, pets: pets); battle = Battle(robot: robot, pets: pets); meet = Encounters(robot: robot, pets: pets); duo = Duo(dog: dog, cat: cat)
            director = Director(encounters: meet, battle: battle, party: party)
            director.pets = pets; director.hasRobot = robots; party.hasRobot = robots; battle.hasRobot = robots; meet.isOn = robots
            if dogs, cats { director.duo = duo }
            robot.areas = [screen]; robot.scale = scale; robot.autoFoes = false
            robot.onSay = { [unowned self] in said.append("R:" + $0) }
            for p in [dog, cat] { p.areas = [screen]; p.scale = scale; p.isSmooth = scale <= 0.5; p.onSay = { [unowned self] in said.append("P:" + $0) } }
            director.today = { [unowned self] in date.addingTimeInterval(t) }
            for p in [dog, cat] { p.mind.today = { [unowned self] in date.addingTimeInterval(t) } }
        }

        @discardableResult
        func run(_ seconds: Double, rate: Double = 60, directed: Bool = false, _ each: () -> Bool = { false }) -> Double {
            var time = 0.0
            while time < seconds {
                time += 1 / rate; t += 1 / rate
                let c = cursor ?? CGPoint(x: 720 + 500 * cos(t / 3), y: 700 + 100 * sin(t)), before = [dog.position, cat.position]
                if directed { director.tick(dt: 1 / rate, idle: idle, isFocusing: isFocusing, hasFullScreen: isFull); duo.tick(dt: 1 / rate); meet.tick(dt: 1 / rate); battle.tick(dt: 1 / rate) }
                party.tick(dt: 1 / rate, cursor: c)
                dog.tick(dt: 1 / rate, cursor: c); cat.tick(dt: 1 / rate, cursor: c)
                if hasRobot { robot.tick(dt: 1 / rate, cursor: c) }
                if directed { meet.settle(); battle.settle() }
                for (p, old) in zip([dog, cat], before) {
                    expect(p.position.x.isFinite && p.position.y.isFinite && p.lift.isFinite && p.lift >= 0 && p.frame >= 0 && p.frame < p.anim.frames && (0..<16).contains(p.direction), "pet broken: \(p.anim) \(p.frame)")
                    let row = p.cell.row
                    expect(row >= 0 && row < p.anim.rows, "\(p.anim) has no row \(row)")
                    if p.inScene { biggest = max(biggest, hypot(p.position.x - old.x, p.position.y - old.y)) }
                }
                expect(robot.position.x.isFinite && robot.frame < robot.anim.frames(robot.form) && (robot.form == .spark || [.idle, .move, .act].contains(robot.anim)), "robot broken \(robot.form) \(robot.anim)")
                if each() { break }
            }
            return time
        }

        func calm(_ label: String) {
            expect(party.game == nil && party.toys.isEmpty && party.rope == nil, "\(label) does not end")
            run(14)
            for p in [dog, cat] {
                expect(!p.inScene && p.curtain == nil && !p.anim.isCostume && p.turn == 1, "\(label) leaves the \(p.mind.species) stuck in \(p.anim)")
                expect(screen.insetBy(dx: -90, dy: -40).contains(p.position), "\(label) leaves the \(p.mind.species) at \(p.position)")
            }
            expect(!robot.inScene && !robot.isInsulated, "\(label) leaves the robot stuck")
        }
    }

    static func main() {
        games()
        looks()
        plans()
        presence()
        learning()
        days()
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }

    /// Every game with every cast, with and without a window to use.
    static func games() {
        var lengths: [String: Double] = [:]
        for game in Party.Game.allCases { for scale in [0.35, 0.5, 1, 1.8] as [CGFloat] { for team in 0..<6 { for hasWindow in [true, false] {
            let dogs = team % 3 != 1, cats = team % 3 != 2, robots = team < 3
            let w = World(scale: scale, dogs: dogs, cats: cats, robots: robots), label = "\(game) x\(scale) team \(team)\(hasWindow ? " window" : "")"
            w.robot.autoForms = false
            if hasWindow { w.party.ledges = [window]; w.dog.ledges = [window]; w.cat.ledges = [window] }
            w.run(0.5)
            w.party.play(game)
            guard game.suits(corgi: dogs, cat: cats, robot: robots) else { expect(w.party.game == nil, "\(label) with the wrong players"); continue }
            expect(w.party.game == game, "\(label) does not start")
            var toys = false, rope = false, hidden = false, costume = false
            let time = w.run(70) {
                if !w.party.toys.isEmpty { toys = true }
                if w.party.rope != nil { rope = true }
                if w.dog.curtain != nil || w.cat.curtain != nil { hidden = true }
                if [w.dog.anim, w.cat.anim].contains(where: { $0 == .boxed || $0 == .lion }) { costume = true }
                return w.party.game == nil
            }
            lengths[game.rawValue] = max(lengths[game.rawValue] ?? 0, time)
            expect(time > 3 && time < 56, "\(label) lasts \(time) s"); expect(w.said.count >= 2, "\(label) is silent")
            expect(w.biggest < 110 * max(scale, 0.8), "\(label) jumps \(w.biggest)")
            if [.cup, .laser, .lion].contains(game) { expect(toys, "\(label) without its toy") }
            if game == .tug { expect(rope, "\(label) without a rope") }
            if game == .hide, hasWindow { expect(hidden, "\(label) nobody hides") }
            if [.box, .lion].contains(game) { expect(costume, "\(label) without a costume") }
            w.calm(label)
        } } } }
        print("longest games:", lengths.sorted { $0.key < $1.key }.map { "\($0.key) \(Int($0.value)) s" }.joined(separator: ", "))

        // Taking somebody away, closing the window, or stopping ends it
        for game in Party.Game.allCases { for what in 0..<3 { for _ in 0..<6 {
            let w = World(); w.party.ledges = [window]; w.run(0.5); w.party.play(game); w.run(.random(in: 0.2...9)); guard w.party.game != nil else { continue }
            let pet = game == .cup || game == .box ? w.cat : w.dog
            switch what {
            case 0: guard pet.inScene else { continue }; pet.pickUp(); w.run(0.4); pet.letGo(); expect(w.party.game == nil, "\(game) goes on without a player")
            case 1: w.party.ledges = []; w.run(60) { w.party.game == nil }
            default: w.party.stop()
            }
            w.calm("\(game) after \(what)")
        } } }

        // The laser runs by itself while the hand rests
        let q = World(); q.cursor = CGPoint(x: 1000, y: 700); q.run(12); q.party.play(.laser, guided: true); var spots: [CGPoint] = []
        q.run(15) { if let dot = q.party.toys.first { spots.append(dot.position) }; return false }
        expect(spots.count > 700 && (spots.map(\.x).max() ?? 0) - (spots.map(\.x).min() ?? 0) > 500, "the laser waits for a hand"); q.run(20); q.calm("laser at rest")

        // The laser follows the hand
        let l = World(); l.cursor = CGPoint(x: 200, y: 150); l.run(0.5); l.party.play(.laser, guided: true)
        var far: CGFloat = 0
        for i in 0..<600 { l.cursor = CGPoint(x: 200 + CGFloat(i) * 1.6, y: 150 + 60 * sin(CGFloat(i) / 30)); l.run(1 / 60.0); if i > 60, let dot = l.party.toys.first { far = max(far, hypot(dot.position.x - l.cursor!.x, dot.position.y - l.cursor!.y)) } }
        expect(l.party.game == .laser && far < 60, "the dot is \(far) behind the hand"); expect(l.cat.position.x > 500, "the cat does not care")
    }

    /// Sitting down, following the cursor with the head, lying down and getting up again.
    static func looks() {
        for species in [Species.corgi, .cat] {
            let b = PetBrain(position: CGPoint(x: 700, y: 300), species: species); b.areas = [screen]; b.autoTricks = false; b.roams = false
            var seen = Set<Anim>(), rows = Set<Int>(), columns = Set<Int>(), cuts = 0, last = b.anim
            for i in 0..<(60 * 12) {
                let a = Double(i) / 60 * 1.1
                b.tick(dt: 1 / 60, cursor: CGPoint(x: 700 + 60 * cos(a), y: 330 + 30 * sin(a)))
                seen.insert(b.anim)
                if b.anim == .look { rows.insert(b.cell.row); columns.insert(b.cell.frame) }
                if last == .idle, b.anim.isSeated { cuts += 1 }
                last = b.anim
            }
            expect(seen.contains(.sitDown) && seen.contains(.look), "\(species) does not sit down and look: \(seen)"); expect(cuts == 0, "\(species) sits down with a jump")
            for x in stride(from: 100.0, through: 1300, by: 4) { b.roams = true; b.tick(dt: 1 / 60, cursor: CGPoint(x: x, y: 300 + 0.6 * abs(x - 700))); if b.anim == .look { rows.insert(b.cell.row); columns.insert(b.cell.frame) } }
            expect(rows.count >= 6, "\(species) hardly turns its head: \(rows)")
            // Blinks now and then, not on every round
            let c = PetBrain(position: CGPoint(x: 700, y: 300), species: species); c.roams = false; c.autoTricks = false
            var blinks: [Double] = [], was = false
            for i in 0..<(60 * 42) { c.tick(dt: 1 / 60, cursor: CGPoint(x: 740, y: 300)); let blink = c.anim == .sit && c.frame == 2; if blink, !was { blinks.append(Double(i) / 60) }; was = blink }
            let gaps = zip(blinks.dropFirst(), blinks).map { $0 - $1 }
            expect(blinks.count > 5 && blinks.count < 24 && Set(gaps.map { Int($0 * 4) }).count > 3, "\(species) blinks like a machine: \(blinks.count) \(gaps.prefix(6))")
            for _ in 0..<(60 * 12) { c.tick(dt: 1 / 60, cursor: CGPoint(x: 740, y: 300)) }
            expect(c.anim == .sleep, "\(species) does not fall asleep: \(c.anim)")
            expect(c.fx.particles.count <= FX.limit, "dreams too much")
        }
        // Walks around the other one instead of through it
        var closest = CGFloat.infinity, plain = CGFloat.infinity
        for avoids in [true, false] {
            let b = PetBrain(position: CGPoint(x: 300, y: 300)); b.areas = [screen]; b.autoTricks = false
            let other = CGPoint(x: 700, y: 304)
            for _ in 0..<12 {
                b.mind.stash = Stash(point: CGPoint(x: 1100, y: 300), date: Date())
                b.place(at: CGPoint(x: 300, y: 300)); b.run(.digUp)
                if avoids { b.neighbours = [other] }
                for _ in 0..<(60 * 14) { b.tick(dt: 1 / 60, cursor: CGPoint(x: 10, y: 850)); if b.isMoving { let d = hypot(b.position.x - other.x, b.position.y - other.y); if avoids { closest = min(closest, d) } else { plain = min(plain, d) } }; if b.position.x > 1000 { break } }
            }
        }
        expect(plain < 20 && closest > 45, "walks through the other one: \(closest), without looking \(plain)")
        print("closest pass: \(Int(closest)) points around, \(Int(plain)) without looking")
    }

    static func plans() {
        // Buries a bone, remembers it on another day and digs it up
        let w = World(); w.dog.autoTricks = false; w.robot.place(at: CGPoint(x: 1300, y: 700)); w.run(0.5)
        w.dog.run(.bury); w.run(40, rate: 30) { w.dog.mind.stash != nil }
        expect(w.dog.mind.stash != nil && w.dog.mouthful == nil, "does not bury the bone")
        expect(!w.dog.mind.isStashRipe && w.dog.mind.score(.digUp, mayPlayTricks: true, hasLedges: false) == 0, "digs it up at once")
        w.date = w.date.addingTimeInterval(20 * 3600)
        expect(w.dog.mind.isStashRipe && w.dog.mind.score(.digUp, mayPlayTricks: true, hasLedges: false) > 0.5, "forgets the bone")
        w.dog.run(.digUp); var dug = false; w.run(40, rate: 30) { if w.dog.trick == .dig { dug = true }; return w.dog.mind.stash == nil }
        expect(dug && w.dog.mind.stash == nil, "does not dig it up")
        // A plan survives an interruption: goes on to where it was going
        var reached = 0
        for _ in 0..<12 {
            let v = World(); v.dog.autoTricks = false; v.run(0.5); v.dog.place(at: CGPoint(x: 720, y: 500)); v.dog.run(.bury); v.run(1.2)
            v.dog.zap(); v.run(60, rate: 30) { v.dog.mind.stash != nil }
            if v.dog.mind.stash != nil { reached += 1 }
        }
        expect(reached >= 9, "a shock ends the plan: \(reached) of 12")
        // Comes over to say hello after a longer absence
        for wait in 0..<20 {
            let r = World(); r.cursor = CGPoint(x: 1200, y: 600); r.idle = 400; r.run(16 + Double(wait), rate: 30, directed: true); r.said = []; r.idle = 0.5; r.run(9, rate: 30, directed: true)
            expect(r.said.contains { line in (Lines.corgi.wokeUp + Lines.cat.wokeUp).contains { line.hasSuffix($0) } } || r.dog.perch != nil || r.cat.perch != nil, "nobody is glad after \(wait): \(r.said)")
        }
    }

    static func presence() {
        let p = Presence(); var back: Double?
        p.onReturn = { back = $0 }
        func tick(_ seconds: Double, idle: Double, keys: Int = 0, focus: Bool = false, full: Bool = false) { for i in 0..<Int(seconds) { if keys > 0 { p.pressed(keys) }; p.tick(dt: 1, idle: idle > 30 ? idle + Double(i) : idle, isFocusing: focus, hasFullScreen: full) } }
        tick(5, idle: 1); expect(p.state == .relaxed, "relaxed: \(p.state)")
        tick(10, idle: 0, keys: 3); expect(p.state == .typing, "typing: \(p.state)")
        tick(20, idle: 60); expect(p.state == .idle, "idle: \(p.state)")
        tick(20, idle: 200); expect(p.state == .away && back == nil, "away: \(p.state)")
        tick(1, idle: 0); expect((back ?? 0) > 150 && p.state == .relaxed, "return: \(String(describing: back)) \(p.state)")
        tick(5, idle: 0, focus: true); expect(p.state == .focusing && p.isQuiet, "focus: \(p.state)")
        tick(5, idle: 0, keys: 3, full: true); expect(!p.isQuiet, "quiet while working in full screen"); tick(200, idle: 1, full: true); expect(p.state == .watching && p.isQuiet, "film: \(p.state)")
        // Full screen or just a large window
        let s = CGRect(x: 0, y: 0, width: 1512, height: 982)
        expect(WindowLedges.isFull(s, windows: [CGRect(x: 0, y: 0, width: 1512, height: 949)], bars: []), "full screen beside a notch"); expect(!WindowLedges.isFull(s, windows: [CGRect(x: 0, y: 0, width: 1512, height: 949)], bars: [CGRect(x: 0, y: 949, width: 1512, height: 33)]), "a zoomed window is not full screen")
        expect(!WindowLedges.isFull(s, windows: [CGRect(x: 0, y: 80, width: 1512, height: 860)], bars: []), "a window above the Dock is not full screen")
        // Quiet: ends games, goes to a corner, lies still, says nothing; afterwards life goes on
        let w = World(); w.run(1, directed: true); w.party.play(.conga); w.run(2, directed: true); w.isFocusing = true; w.run(12, directed: true)
        expect(!w.director.isBusy, "plays on while the user concentrates"); w.said = []; var moved = 0
        w.run(120, rate: 30, directed: true) { if w.dog.isMoving || w.cat.isMoving { moved += 1 }; return false }
        expect(w.said.filter { $0.hasPrefix("P:") }.isEmpty && moved < 240, "restless: \(w.said.prefix(3)) \(moved)")
        expect([w.dog, w.cat].allSatisfy { $0.trick == .lounge || $0.isAsleep || $0.trick == nil }, "does not lie down: \(String(describing: w.dog.trick))")
        w.isFocusing = false; w.run(200, rate: 30, directed: true); expect(!w.said.isEmpty, "stays silent for ever")
        // Habits
        var h = Habits(); for _ in 0..<5 { for hour in 8..<17 { h.note(60, slot: Habits.slot(weekday: 2, hour: hour)) } }
        expect(h.usuallyLeaves(at: Habits.slot(weekday: 2, hour: 17)) && !h.usuallyLeaves(at: Habits.slot(weekday: 2, hour: 12)), "does not know the end of the day")
        for _ in 0..<40 { for hour in 13..<21 { h.note(60, slot: Habits.slot(weekday: 2, hour: hour)) } }
        expect(!h.usuallyLeaves(at: Habits.slot(weekday: 2, hour: 17)) && h.usuallyLeaves(at: Habits.slot(weekday: 2, hour: 21)), "old habits stay for ever")
        expect((try? JSONDecoder().decode(Habits.self, from: JSONEncoder().encode(h))) == h, "habits are not saved")
        // New year
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar(identifier: .gregorian).date(from: DateComponents(timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh"), year: y, month: m, day: d, hour: 12))! }
        expect(Director.isTet(day(2027, 2, 6)) && Director.isTet(day(2027, 1, 31)) && Director.isTet(day(2027, 2, 14)), "no Tet in February 2027"); expect(!Director.isTet(day(2027, 1, 20)) && !Director.isTet(day(2027, 3, 1)) && !Director.isTet(day(2026, 12, 28)), "Tet all year round")
    }

    static func learning() {
        // Petting after a trick makes it more frequent, being carried off less so
        let m = PetMind(species: .corgi)
        for _ in 0..<4 { m.performed("dance"); m.wasPetted(); m.performed("fart"); m.wasTaken(from: .zero); m.tick(dt: 10, doing: .resting) }
        expect((m.tricks["dance"] ?? 1) > 2 && (m.tricks["fart"] ?? 1) < 0.4 && m.favoriteTrick == "dance", "learns nothing: \(m.tricks)")
        var count: [String: Int] = [:]; for _ in 0..<3000 { count[m.pickTrick(from: ["dance", "fart", "howl"])!, default: 0] += 1 }
        expect(count["dance"]! > 2 * count["howl"]! && count["howl"]! > 2 * (count["fart"] ?? 0), "does not show favourites: \(count)")
        m.performed("howl"); m.tick(dt: 9, doing: .resting); m.wasPetted(); expect(m.tricks["howl"] == nil, "praise that comes too late counts")
        // Character drifts, but never to the end
        var t = Traits.typical(of: .cat); for _ in 0..<2000 { t.drift(\.clingy, 0.02) }; expect(t.clingy > 0.85 && t.clingy <= 0.92, "clingy \(t.clingy)"); for _ in 0..<2000 { t.drift(\.clingy, -0.02) }; expect(t.clingy < 0.2 && t.clingy >= 0.08, "clingy \(t.clingy)")
    }

    /// Hours with the director: varied, with breaks, and never two shows at once.
    static func days() {
        for robots in [true, false] {
            let w = World(robots: robots); var shows: [String: Int] = [:], last = "", busy = 0, twice = 0, heroes = 0, wasHero = false
            let hours = 4.0
            w.run(hours * 3600, rate: 20, directed: true) {
                if Int(w.t) % 40 < 12, Int(w.t * 20) % 10 == 0 { w.director.presence.pressed(2) }
                let on = [w.duo.game.map { "duo.\($0)" }, w.meet.game.map { "meet.\($0)" }, w.party.game.map { "party.\($0)" }, w.battle.kind.map { $0 == .spar ? "spar" : "rogue" }].compactMap { $0 }
                if on.count > 1 { twice += 1 }
                if on.count > 0 { busy += 1 }
                if let now = on.first { if now != last { shows[now, default: 0] += 1 }; last = now } else { last = "" }
                let hero = w.dog.isHero || w.cat.isHero
                if hero, !wasHero { heroes += 1 }
                wasHero = hero
                if Int(w.t * 20) % 24_000 == 0 { w.dog.mind.ate(); w.cat.mind.ate() }
                return false
            }
            let total = shows.values.reduce(0, +), share = Double(busy) / (hours * 3600 * 20)
            print("\(Int(hours)) h \(robots ? "with" : "without") the robot: \(total) shows of \(shows.count) kinds, \(Int(share * 100))% of the time, \(heroes) transformations;", shows.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
            expect(twice == 0, "two shows at once for \(twice) ticks"); expect(shows.count >= (robots ? 14 : 10), "only \(shows.count) kinds of shows"); expect(share > 0.08 && share < 0.55, "busy \(share)")
            expect(total > 60, "only \(total) shows"); if robots { expect(heroes > 2 && heroes < 60, "\(heroes) transformations") }
            expect(w.dog.mind.needs.energy > 0.02 && w.cat.mind.needs.fun > 0.05, "worn out")
        }
        // Nothing wild while the user types
        let w = World(robots: false); w.run(1); w.run(60) { w.dog.canPlay && w.cat.canPlay }; var wild = 0, calm = 0
        for _ in 0..<4000 { w.director.presence.pressed(3); w.director.presence.tick(dt: 0.5, idle: 0, isFocusing: false, hasFullScreen: false); if let show = w.director.choose() { if Director.isCalm(show) { calm += 1 } else { wild += 1 } } }
        expect(calm > wild * 3, "\(wild) wild shows while typing, \(calm) calm ones")
    }
}

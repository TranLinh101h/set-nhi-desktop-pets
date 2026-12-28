// Headless check of the superheroes, the sparring matches and the rogue machines. Run: ./tools/check.sh
import Foundation

@main
enum BattleCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; if failures < 40 { print("FAIL \(what)") } } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)

    final class World {
        let robot = RobotBrain(position: CGPoint(x: 800, y: 200)), dog = PetBrain(position: CGPoint(x: 300, y: 120)), cat = PetBrain(position: CGPoint(x: 1100, y: 140), species: .cat)
        let battle: Battle
        var said = 0, ended: [Bool] = [], cursor = CGPoint(x: 20, y: 800)
        var wasHero = Set<Species>(), rode = false, stacked = false, biggest: CGFloat = 0, seen = Set<Anim>()
        var hasRobot: Bool

        init(scale: CGFloat = 1, dogs: Bool = true, cats: Bool = true, robots: Bool = true) {
            hasRobot = robots
            battle = Battle(robot: robot, pets: (dogs ? [dog] : []) + (cats ? [cat] : []))
            battle.hasRobot = robots
            robot.areas = [screen]; robot.scale = scale; robot.autoFoes = false; robot.autoForms = false
            for p in [dog, cat] { p.areas = [screen]; p.scale = scale; p.autoTricks = false; p.isSmooth = scale <= 0.5 }
            robot.onSay = { [unowned self] _ in said += 1 }
            for p in [dog, cat] { p.onSay = { [unowned self] _ in said += 1 } }
            battle.onRogue = { [unowned self] r in r.onSay = { [unowned self] _ in said += 1 } }
            battle.onEnd = { [unowned self] _, won in ended.append(won) }
        }

        @discardableResult
        func run(_ seconds: Double, rate: Double = 60, _ each: () -> Bool = { false }) -> Double {
            var time = 0.0
            while time < seconds {
                time += 1 / rate
                let before = [dog.position, cat.position]
                battle.tick(dt: 1 / rate)
                dog.tick(dt: 1 / rate, cursor: cursor); cat.tick(dt: 1 / rate, cursor: cursor)
                if hasRobot { robot.tick(dt: 1 / rate, cursor: cursor) }
                battle.settle()
                for (p, old) in zip([dog, cat], before) {
                    if p.isHero { wasHero.insert(p.mind.species) }
                    seen.insert(p.anim)
                    if battle.fighters.contains(where: { $0 === p }) { biggest = max(biggest, hypot(p.position.x - old.x, p.position.y - old.y)) }
                    expect(p.position.x.isFinite && p.position.y.isFinite && p.lift.isFinite && p.lift >= 0 && p.squash > 0.5 && p.frame >= 0 && p.frame < p.anim.frames && (0..<16).contains(p.direction), "pet broken: \(p.anim) \(p.frame) lift \(p.lift)")
                    expect(screen.insetBy(dx: -2, dy: -2).contains(p.position) || !p.inScene, "\(p.mind.species) fights off the screen at \(p.position)")
                    expect(!p.isHero || p.inScene, "a superhero outside a fight")
                    expect(p.fx.particles.count <= FX.limit, "too many particles")
                }
                expect(robot.position.x.isFinite && robot.frame < robot.anim.frames(robot.form) && (robot.form == .spark || [.idle, .move, .act].contains(robot.anim)), "robot broken \(robot.form) \(robot.anim)")
                if let rogue = battle.rogue {
                    expect(rogue.position.x.isFinite && rogue.turn.isFinite && rogue.cell.frame < rogue.cell.frames, "machine broken")
                    if rogue.isAlive { expect(screen.insetBy(dx: -4, dy: -4).contains(rogue.position), "machine off the screen at \(rogue.position)") }
                    if rogue.isSpinning { rode = true }
                }
                if battle.isTower { stacked = true }
                if each() { break }
            }
            return time
        }

        func calm(_ label: String) {
            expect(battle.kind == nil, "\(label) does not end")
            run(12)
            for p in [dog, cat] {
                expect(!p.isHero && !p.isMorphing && !p.inScene && p.turn == 1 && p.hearts == nil && !p.anim.isCostume, "\(label) leaves the \(p.mind.species) in costume: \(p.anim) \(p.turn)")
                expect(p.lift < 1 || p.trick != nil, "\(label) leaves the \(p.mind.species) in the air")
            }
            expect(!robot.inScene && !robot.isInsulated && robot.hearts == nil, "\(label) leaves the robot stuck")
            expect(battle.rogue == nil, "\(label) leaves a machine behind")
        }
    }

    static func main() {
        // Two hundred matches: over in time, one winner, everybody back to normal
        var lengths: [Double] = [], wins = 0, matches = 0
        for scale in [0.35, 0.5, 1, 1.8] as [CGFloat] { for species in [Species.corgi, .cat] { for round in 0..<25 {
            let w = World(scale: scale), pet = species == .cat ? w.cat : w.dog, label = "match of the \(species) x\(scale)"
            w.run(0.5)
            pet.place(at: CGPoint(x: .random(in: 80...1360), y: .random(in: 20...600)))
            let before = pet.mind.needs
            expect(w.battle.spar(pet), "\(label) does not start")
            expect(!w.battle.spar(pet) && !w.battle.release(.printer), "\(label) starts twice")
            var fought = false
            let time = w.run(90, rate: round % 5 == 0 ? 20 : 60) { if w.battle.phase == .fight { fought = true }; return w.battle.kind == nil }
            expect(time < 75 && time > 8, "\(label) takes \(time) s"); expect(fought && w.wasHero == [species], "\(label) without a superhero")
            expect(w.ended.count == 1, "\(label) has \(w.ended.count) ends"); expect(w.said >= 4, "\(label) is silent")
            expect(pet.mind.needs.food < before.food && pet.mind.needs.energy < before.energy, "\(label) costs nothing")
            expect(w.biggest < 140 * max(scale, 0.7), "\(label) jumps \(w.biggest)")
            lengths.append(time); matches += 1; if w.ended.first == true { wins += 1 }
            w.calm(label)
        } } }
        print("\(matches) matches: \(Int(lengths.reduce(0, +) / Double(lengths.count))) s on average, \(Int(lengths.max()!)) s at most, pets win \(100 * wins / matches)%")
        expect((25...80).contains(100 * wins / matches), "matches are unfair")

        // Cheering helps
        var cheered = 0
        for _ in 0..<60 {
            let w = World(); w.run(0.3); w.battle.spar(w.dog)
            var t = 0
            w.run(90) { t += 1; if t % 30 == 0 { _ = w.battle.cheer(for: w.dog) }; return w.battle.kind == nil }
            if w.ended.first == true { cheered += 1 }
        }
        print("with cheering the corgi wins \(cheered) of 60"); expect(cheered > 36, "cheering does not help: \(cheered) of 60")

        // Every machine against every team
        for kind in Rogue.Kind.allCases {
            var lengths: [Double] = [], beaten = 0, rode = 0, stacked = 0, fights = 0, piled = 0
            for scale in [0.35, 0.5, 1, 1.8] as [CGFloat] { for team in 0..<6 { for round in 0..<8 {
                let w = World(scale: scale, dogs: team % 3 != 1, cats: team % 3 != 2, robots: team < 3), label = "\(kind) against team \(team) x\(scale)"
                w.run(0.5)
                expect(w.battle.release(kind), "\(label) does not come")
                let time = w.run(100, rate: round == 0 ? 20 : 60) { w.battle.kind == nil }
                expect(time < 75, "\(label) takes \(time) s"); expect(w.ended.count == 1, "\(label) has \(w.ended.count) ends")
                expect(w.wasHero.count == w.battle.pets.count, "\(label) without superheroes")
                lengths.append(time); fights += 1
                if w.ended.first == true { beaten += 1 }
                if w.rode { rode += 1 }
                if w.stacked { stacked += 1 }
                let spots = w.battle.pets.map(\.position) + (w.hasRobot ? [w.robot.position] : [])
                if w.ended.first == true { for (i, a) in spots.enumerated() { for b in spots[(i + 1)...] where hypot(a.x - b.x, a.y - b.y) < 30 * scale { piled += 1 } } }
                w.calm(label)
            } } }
            print("\(kind): \(fights) fights, \(100 * beaten / fights)% won, \(Int(lengths.reduce(0, +) / Double(lengths.count))) s on average, \(Int(lengths.max()!)) s at most, \(rode) cat rides, \(stacked) towers")
            expect(piled < 20, "\(kind): \(piled) pairs end in one spot")
            expect(100 * beaten / fights > (kind.isBoss ? 55 : 80), "\(kind) is too strong")
            if kind == .vacuum { expect(rode > 20, "no cat on the vacuum cleaner") }
            if kind == .clock { expect(stacked > 40, "no tower") }
        }

        // Somebody steps in at any moment
        for what in 0..<6 { for _ in 0..<25 {
            let w = World(); w.run(0.3)
            if what % 2 == 0 { w.battle.spar(w.dog) } else { w.battle.release(Rogue.Kind.allCases.randomElement()!) }
            w.run(.random(in: 0.1...16))
            switch what {
            case 0, 1: w.cursor = CGPoint(x: w.dog.position.x, y: w.dog.position.y + 40); w.run(0.05); w.dog.pickUp(); w.run(0.5); expect(!w.dog.isHero, "still a superhero in the hand"); w.dog.letGo()
            case 2, 3: let news = RobotBrain.News(id: "z", app: "Zalo", count: 2); w.robot.update(unread: [news], fresh: [news]); w.run(3); expect(!w.robot.inScene, "fights on instead of bringing the news")
            case 4: w.battle.stop()
            default: w.battle.pets = [w.cat]
            }
            w.run(80) { w.battle.kind == nil && w.battle.rogue == nil }
            w.calm("interruption \(what)")
        } }

        // Clicks alone finish off a machine
        let c = World(); c.run(0.3); c.battle.release(.printer); c.run(2)
        for _ in 0..<4 { c.battle.rogue?.strike(from: 1); c.run(0.6) }
        expect(c.battle.rogue?.isAlive != true, "clicks do nothing"); c.run(20) { c.battle.kind == nil }; expect(c.ended == [true], "a clicked machine is not a victory"); c.calm("clicks")

        // Alone with nobody to fight: shows off
        for species in [Species.corgi, .cat] {
            let w = World(robots: false); w.run(0.3); let pet = species == .cat ? w.cat : w.dog
            expect(!w.battle.spar(pet) && w.battle.pose(pet), "does not show off"); let time = w.run(40) { w.battle.kind == nil }; expect(time < 25 && w.wasHero == [species], "shows off for \(time) s"); w.calm("show")
        }

        // Three shocks and one more
        let p = PetBrain(position: CGPoint(x: 500, y: 200)); p.areas = [screen]
        for i in 0..<3 { expect(p.zap(), "no shock \(i)"); for _ in 0..<600 { p.tick(dt: 1 / 60, cursor: .zero) } }
        expect(p.mind.isCharged, "three shocks do not charge: \(p.mind.power)")
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }
}

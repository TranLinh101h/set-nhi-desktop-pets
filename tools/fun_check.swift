// Headless check of the comic games' endings and of what the pets notice in the user's day. Run: ./tools/check.sh
import Foundation

@main
enum FunCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; if failures < 30 { print("FAIL \(what)") } } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)

    final class World {
        let robot = RobotBrain(position: CGPoint(x: 800, y: 200)), dog = PetBrain(position: CGPoint(x: 500, y: 180)), cat = PetBrain(position: CGPoint(x: 950, y: 220), species: .cat)
        let party: Party, director: Director, duo: Duo, meet: Encounters, battle: Battle
        var said: [String] = [], t = 0.0, cursor = CGPoint(x: 720, y: 640), idle = 1.0

        init(scale: CGFloat = 0.5, pets: [Species] = [.corgi, .cat], hasRobot: Bool = true) {
            let all = [dog, cat].filter { pets.contains($0.mind.species) }
            party = Party(robot: robot, pets: all); battle = Battle(robot: robot, pets: all); meet = Encounters(robot: robot, pets: all); duo = Duo(dog: dog, cat: cat)
            director = Director(encounters: meet, battle: battle, party: party)
            director.pets = all; director.hasRobot = hasRobot; party.hasRobot = hasRobot; battle.hasRobot = hasRobot; meet.isOn = hasRobot
            if all.count == 2 { director.duo = duo }
            robot.areas = [screen]; robot.scale = scale; robot.autoFoes = false; robot.autoForms = false
            robot.onSay = { [unowned self] in said.append("R:" + $0) }
            for p in [dog, cat] { p.areas = [screen]; p.scale = scale; p.autoTricks = false; p.onSay = { [unowned self] in said.append((p.mind.species == .cat ? "C:" : "D:") + $0) } }
        }

        @discardableResult
        func run(_ seconds: Double, rate: Double = 60, directed: Bool = false, _ each: () -> Bool = { false }) -> Double {
            var time = 0.0
            while time < seconds {
                time += 1 / rate; t += 1 / rate
                if directed { director.tick(dt: 1 / rate, idle: idle, isFocusing: false, hasFullScreen: false); duo.tick(dt: 1 / rate); meet.tick(dt: 1 / rate); battle.tick(dt: 1 / rate) }
                party.tick(dt: 1 / rate, cursor: cursor)
                dog.tick(dt: 1 / rate, cursor: cursor); cat.tick(dt: 1 / rate, cursor: cursor); robot.tick(dt: 1 / rate, cursor: cursor)
                if directed { meet.settle(); battle.settle() }
                if each() { break }
            }
            return time
        }
        func has(_ words: String) -> Bool { said.contains { $0.contains(words) } }
    }

    static func main() {
        sketches()
        noticing()
        reactions()
        words()
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }

    /// The jokes work out: who falls, who wins, what the user can do.
    static func sketches() {
        for scale in [0.35, 0.5, 1, 1.8] as [CGFloat] {
            // The user leaves the mouse alone: they reach it. The user keeps moving it: they stand still.
            var w = World(scale: scale); w.run(1); w.party.play(.statue); w.run(30) { w.party.game == nil || w.said.contains { $0.hasPrefix("D:CHẠM") || $0.contains("Chạm rồi") || $0.contains("Tui thắng") || $0.contains("Bắt được chuột") } }
            expect(w.said.contains { $0.contains("CHẠM") || $0.contains("Chạm rồi") || $0.contains("Tui thắng") || $0.contains("Bắt được chuột") }, "nobody gets to a resting mouse x\(scale): \(w.said)")
            w = World(scale: scale); w.run(1); w.party.play(.statue); w.run(0.3); var moved: CGFloat = 0
            for i in 0..<360 { w.cursor.x = 700 + CGFloat(i % 60); let a = w.dog.position; w.run(1 / 60.0); if i > 24 { moved += abs(w.dog.position.x - a.x) } }
            expect(moved < 3 && w.party.game == .statue, "moves while it is watched: \(moved) x\(scale)")
            // Fainting: cured by the user, or not
            w = World(scale: scale); w.run(1); w.party.play(.drama); w.run(6); expect(w.dog.anim == .dead || w.cat.anim == .dead, "does not faint x\(scale): \(w.dog.anim) \(w.cat.anim)")
            let star = w.dog.anim == .dead ? w.dog : w.cat
            for i in 0..<20 { w.cursor = CGPoint(x: star.position.x + CGFloat(i % 5) * 3, y: star.position.y + 20); w.run(0.05) }
            w.run(0.4); expect(star.anim == .love || star.anim == .shock, "petting does not help x\(scale): \(star.anim)")
            w = World(scale: scale); w.run(1); w.party.play(.drama); w.run(30) { w.party.game == nil }; expect(w.has("Tập kịch") || w.has("coi trần nhà"), "nobody came, and that is all? \(w.said)")
            // The rope: some jumps, then the fall; the peel gets both of them; the cloud finds the cat
            w = World(scale: scale); w.run(1); var high: CGFloat = 0, bow: [CGFloat] = [], tumbles = 0, last = Anim.idle
            w.party.play(.skip); w.run(40) { high = max(high, w.dog.sceneLift ?? 0); if let r = w.party.rope { bow.append(r.bow) }; if w.dog.anim == .tumble, last != .tumble { tumbles += 1 }; last = w.dog.anim; return w.party.game == nil }
            expect(high > 40 * scale && (bow.max() ?? 0) > 100 * scale && (bow.min() ?? 0) < -30 * scale && tumbles == 1 && w.has("Một!") && w.has("Mèo thắng") != w.has("Trọng tài cũng"), "rope x\(scale): \(high) \(tumbles) \(w.said)")
            w = World(scale: scale); w.run(1); var fell = Set<Species>(); w.party.play(.banana); w.run(50) { for p in [w.dog, w.cat] where p.anim == .tumble { fell.insert(p.mind.species) }; return w.party.game == nil }; expect(fell.count == 2, "only \(fell) slip x\(scale)")
            w = World(scale: scale); w.run(1); var wet = false; w.party.play(.cloud); w.run(50) { if w.cat.anim == .angry { wet = true }; return w.party.game == nil }; expect(wet, "the cat stays dry x\(scale)")
            // Magic: gone for a while, then back
            w = World(scale: scale); w.run(1); var gone = 0.0; w.party.play(.magic); w.run(50) { if w.dog.curtain != nil { gone += 1 / 60.0 }; return w.party.game == nil }; expect(gone > 3 && w.dog.curtain == nil, "magic x\(scale): gone for \(gone) s")
        }
        expect(Party.mock("Nhìn em nè!") == "nHìN eM nÈ!", "mocks badly: \(Party.mock("Nhìn em nè!"))")
        // Everybody gets to be alone on stage as well
        for game in Party.Game.comedy { for pets in [[Species.corgi], [.cat]] { for hasRobot in [true, false] where game.suits(corgi: pets == [.corgi], cat: pets == [.cat], robot: hasRobot) {
            let w = World(pets: pets, hasRobot: hasRobot); w.run(1); w.party.play(game); let time = w.run(60) { w.party.game == nil }
            expect(time < 56 && w.said.count > 1, "\(game) alone: \(time) s \(w.said)"); w.run(4)
        } } }
    }

    static func noticing() {
        let w = Wits(); var seen: [Wits.Moment] = []; w.onMoment = { seen.append($0) }
        var date = Date(timeIntervalSince1970: 1_798_000_000), t = 0.0
        func day(_ y: Int, _ m: Int, _ d: Int, _ hour: Int = 14) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))! }
        w.today = { date }
        func tick(_ seconds: Double, idle: Double = 1) { var left = seconds; while left > 0 { w.tick(dt: 0.05, idle: idle); t += 0.05; left -= 0.05 } }
        func after(_ what: String, _ moment: Wits.Moment?, _ action: () -> Void) { seen = []; action(); expect(moment == nil ? seen.isEmpty : seen.contains(moment!), "\(what): \(seen)") }
        // Shaken, but not by ordinary moves
        after("shaking", .shaken) { for i in 0..<40 { w.moved(to: CGPoint(x: 700 + 120 * sin(Double(i) * 1.2), y: 400)); tick(0.05) } }
        tick(30)
        after("moving about", nil) { for i in 0..<200 { w.moved(to: CGPoint(x: 700 + 400 * sin(Double(i) * 0.12), y: 400)); tick(0.05) } }
        // Clicks
        after("clicking away", .hammered) { for _ in 0..<10 { w.clicked(at: CGPoint(x: 300, y: 300)); tick(0.15) } }
        tick(100); after("clicks here and there", nil) { for i in 0..<12 { w.clicked(at: CGPoint(x: 100 * Double(i), y: 300)); tick(0.15) } }
        // Keys
        after("typing fast", nil) { for _ in 0..<100 { w.pressed(1); tick(0.1) } }
        after("a hand on the keys", .mashed) { for _ in 0..<40 { w.pressed(2); tick(0.05) } }
        // Apps
        after("from app to app", .restless) { for i in 0..<9 { w.came(forward: "app\(i % 4)"); tick(0.8) } }
        // The network: a hiccup does not count
        after("a short gap", nil) { w.network(isUp: false); tick(2); w.network(isUp: true); tick(2) }
        after("offline", .offline) { w.network(isUp: false); tick(6) }; after("online", .online) { w.network(isUp: true) }
        // An hour at the desk, with a break and without
        date = day(2026, 11, 11); w.said = [:]
        after("a break in between", nil) { tick(40 * 60); tick(300, idle: 200); tick(40 * 60, idle: 40) }
        after("an hour without a break", .marathon) { tick(20 * 60) }
        // Once a day
        func once(_ what: String, _ when: Date, _ moment: Wits.Moment) { date = when; w.said = [:]; seen = []; tick(4_000); expect(seen.contains(moment), "\(what): \(seen)"); let n = seen.filter { $0 == moment }.count; expect(n == 1, "\(what) \(n) times") }
        once("late", day(2026, 11, 11, 23).addingTimeInterval(2_400), .lateNight); once("noon", day(2026, 11, 11, 12), .lunch); once("Friday", day(2026, 11, 13, 16), .friday); once("Monday", day(2026, 11, 16, 9), .monday)
        once("the last day", day(2026, 12, 31), .yearEnd); once("the first day", day(2027, 1, 1), .newYear); once("Saturday", day(2026, 11, 14), .weekend)
        expect(Wits.daysToTet(from: day(2026, 12, 30)) == 38 && Wits.daysToTet(from: day(2027, 2, 5)) == 1 && Wits.daysToTet(from: day(2026, 11, 11)) == nil, "counts the days to Tet: \(String(describing: Wits.daysToTet(from: day(2026, 12, 30))))")
        once("before Tet", day(2027, 1, 27), .tet(10))
        date = day(2026, 11, 11); w.said = [:]; seen = []; w.came(forward: "com.google.android.studio"); tick(120); expect(seen == [.app("studio")], "Android Studio: \(seen)")
        seen = []; tick(9_000); expect(!seen.contains(.app("studio")), "says it twice")
        date = day(2026, 11, 12); seen = []; tick(200, idle: 100); expect(seen.isEmpty, "talks to an empty chair")
        w.windows(30); expect(seen == [.crowded(30)], "does not count windows")
    }

    static func reactions() {
        var all: [Wits.Moment] = [.shaken, .hammered, .mashed, .restless, .marathon, .offline, .online, .callEnded, .crowded(30), .lateNight, .lunch, .monday, .friday, .weekend, .yearEnd, .newYear, .tet(10)]
        all += Wits.quips.map { .app($0.key) }
        for moment in all { for pets in [[Species.corgi], [.cat], [.corgi, .cat]] {
            let w = World(pets: pets); w.run(3); w.said = []; w.director.sense(moment); w.run(3)
            expect(!w.said.isEmpty, "nobody reacts to \(moment) \(pets)"); w.run(20) { w.party.game == nil }
        } }
        // Shaken: they run to the cursor
        let w = World(); w.cursor = CGPoint(x: 300, y: 500); w.dog.place(at: CGPoint(x: 1300, y: 100)); w.run(1); w.director.sense(.shaken); w.run(3.5)
        expect(hypot(w.dog.position.x - 300, w.dog.position.y - 500) < 170, "does not come: \(w.dog.position)")
        // In a call and with a film: nothing at all
        let q = World(); q.director.presence.isInCall = true; q.run(20, directed: true); q.said = []; for moment in all { q.director.sense(moment) }; q.run(60, rate: 30, directed: true)
        expect(q.said.isEmpty && q.director.presence.state == .calling, "talks during a call: \(q.said.prefix(3))"); q.director.presence.isInCall = false; q.run(3, directed: true); expect(!q.director.presence.isQuiet, "quiet for ever")
        // Mischief while the user is out, and caught
        var caught = 0, wild = 0
        for _ in 0..<20 {
            let a = World(); a.run(30, rate: 30, directed: true); var out = 0.0
            a.run(900, rate: 30, directed: true) { out += 1 / 30.0; a.idle = 60 + out; return out > 150 && a.director.isBusy }
            guard a.director.isBusy else { continue }
            wild += 1; a.run(2, rate: 30, directed: true) { a.idle = 200 + out; return false }; guard a.director.isBusy else { continue }
            a.said = []; a.idle = 0.5; a.run(1, rate: 30, directed: true); if a.has("làm gì đâu") || a.has("dọn nhà") || a.has("can rồi") { caught += 1; expect(!a.director.isBusy, "goes on when caught") }
        }
        expect(wild > 12 && caught > 8, "mischief \(wild), caught \(caught) of 20")
        // Yawning is catching
        var yawns = 0, tries = 0
        for _ in 0..<60 where tries < 20 { let y = World(); y.run(22, rate: 30, directed: true); y.director.clear(); y.run(1, directed: true); guard y.cat.canPlay, y.dog.canPlay, y.director.presence.state != .away else { continue }; tries += 1; y.dog.run(.yawn); y.run(4, directed: true) { y.cat.trick == .yawn }; if y.cat.trick == .yawn { yawns += 1 } }
        expect(tries == 20 && yawns > 8, "only \(yawns) of \(tries) yawn as well")
        // Silly moments end by themselves
        for errand in [Errand.stare, .lag] { let world = World(); for p in [world.dog, world.cat] { p.run(errand); p.tick(dt: 1 / 60, cursor: .zero); let shown = p.anim, still = p.frame; var changed = 0; for _ in 0..<120 { p.tick(dt: 1 / 60, cursor: .zero); if errand == .lag, p.frame != still || p.anim != shown { changed += 1 } }; expect(changed == 0, "\(errand) moves"); for _ in 0..<600 { p.tick(dt: 1 / 60, cursor: .zero) }; expect(p.trick != .lag && p.trick != .stare, "\(errand) never ends: \(String(describing: p.trick))") } }
    }

    /// Short enough for a speech bubble.
    static func words() {
        var all: [String] = Wits.quips.flatMap { $0.dog + $0.cat }
        for moment in [Wits.Moment.shaken, .hammered, .mashed, .restless, .marathon, .offline, .online, .callEnded, .crowded(30), .lateNight, .lunch, .monday, .friday, .weekend, .yearEnd, .newYear, .tet(10)] { for s in [Species.corgi, .cat] { let l = Wits.lines(moment, for: s); expect(!l.isEmpty, "\(moment) has no words"); all += l } }
        for line in all where line.count > 52 { expect(false, "too long (\(line.count)): \(line)") }
        expect(Set(Wits.quips.flatMap(\.ids)).count == Wits.quips.flatMap(\.ids).count, "an app with two owners")
        print("\(all.count) remarks for \(Wits.quips.count) apps and 17 occasions")
    }
}

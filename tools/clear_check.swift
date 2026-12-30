// Headless check that nobody ever stays on a text field, whatever they are doing. Run: ./tools/check.sh
import Foundation

@main
enum ClearCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; if failures < 30 { print("FAIL \(what)") } } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)
    static let scales: [CGFloat] = [0.35, 0.5, 0.75, 1, 1.35, 1.8]
    /// A chat box at the bottom of a window, one across the whole window, a search page, an address bar, a form, a full-page editor.
    static let layouts: [(String, [Field])] = [
        ("chat", [Field(frame: CGRect(x: 380, y: 40, width: 760, height: 96), caret: CGPoint(x: 420, y: 90))]),
        ("wide chat", [Field(frame: CGRect(x: 0, y: 0, width: 1440, height: 130), caret: nil)]),
        ("chat on the right", [Field(frame: CGRect(x: 900, y: 0, width: 540, height: 160), caret: nil)]),
        ("search", [Field(frame: CGRect(x: 420, y: 420, width: 600, height: 60), caret: CGPoint(x: 460, y: 450))]),
        ("browser", [Field(frame: CGRect(x: 200, y: 800, width: 900, height: 44), caret: nil), Field(frame: CGRect(x: 380, y: 60, width: 700, height: 150), caret: nil)]),
        ("form", (0..<5).map { Field(frame: CGRect(x: 500, y: 200 + CGFloat($0) * 90, width: 440, height: 44), caret: nil) }),
        ("editor", [Field(frame: CGRect(x: 0, y: 0, width: 1440, height: 840), caret: CGPoint(x: 500, y: 430))])]

    final class World {
        let robot = RobotBrain(position: CGPoint(x: 800, y: 200)), dog = PetBrain(position: CGPoint(x: 300, y: 120)), cat = PetBrain(position: CGPoint(x: 1100, y: 140), species: .cat)
        let party: Party, battle: Battle, meet: Encounters, duo: Duo, director: Director
        let scale: CGFloat
        var said: [String] = [], t = 0.0, cursor = CGPoint(x: 720, y: 600), idle = 1.0
        /// Seconds without a break on a field, the longest so far, and all together.
        var covering = 0.0, longest = 0.0, total = 0.0, culprit = ""
        /// Set while they still have the right to be there, because the field has just appeared.
        var grace = 0.0

        init(scale: CGFloat) {
            self.scale = scale
            party = Party(robot: robot, pets: [dog, cat]); battle = Battle(robot: robot, pets: [dog, cat]); meet = Encounters(robot: robot, pets: [dog, cat]); duo = Duo(dog: dog, cat: cat)
            director = Director(encounters: meet, battle: battle, party: party)
            director.pets = [dog, cat]; director.duo = duo
            robot.scale = scale; robot.autoFoes = false
            robot.onSay = { [unowned self] in said.append("R:" + $0) }
            for p in [dog, cat] { p.scale = scale; p.isSmooth = scale <= 0.5; p.onSay = { [unowned self] in said.append("P:" + $0) } }
            clear([])
        }

        /// What the app does when the fields change.
        func clear(_ fields: [Field]) {
            let areas = Clearing.areas(screens: [screen], fields: fields, scale: scale)
            let kept = Clearing.kept(screens: [screen], fields: fields, scale: scale)
            robot.areas = areas; robot.screens = [screen]; robot.fields = kept
            for p in [dog, cat] { p.areas = areas; p.screens = [screen]; p.fields = kept }
            if [dog, cat].contains(where: { $0.inScene && $0.isMisplaced }) || (robot.inScene && robot.isMisplaced) { director.clear() }
            battle.rogue?.move(into: areas); robot.foe?.move(into: areas)
            grace = 1.2
        }

        @discardableResult
        func run(_ seconds: Double, rate: Double = 60, directed: Bool = false, _ each: () -> Bool = { false }) -> Double {
            var time = 0.0
            let dt = 1 / rate
            while time < seconds {
                time += dt; t += dt; grace -= dt
                if directed { director.tick(dt: dt, idle: idle, isFocusing: false, hasFullScreen: false) }
                duo.tick(dt: dt); meet.tick(dt: dt); battle.tick(dt: dt); party.tick(dt: dt, cursor: cursor)
                dog.tick(dt: dt, cursor: cursor); cat.tick(dt: dt, cursor: cursor); robot.tick(dt: dt, cursor: cursor)
                meet.settle(); battle.settle()
                for p in [dog, cat] { p.keepClear(dt: dt) }
                robot.keepClear(dt: dt)
                var who = [dog, cat].filter(\.isInTheWay).map { "\($0.mind.species) \($0.anim) \($0.trick.map { "\($0)" } ?? "") at \(Int($0.position.x)),\(Int($0.position.y))\($0.inScene ? " in a show" : "")\($0.isDodging ? " dodging" : "")" }
                if robot.isInTheWay { who.append("robot \(robot.form) \(robot.anim) at \(Int(robot.position.x)),\(Int(robot.position.y))\(robot.inScene ? " in a show" : "")") }
                if let r = battle.rogue, r.mood != .fleeing, r.mood != .gone, Clearing.isCovering(dog.fields, at: r.position, areas: dog.areas, scale: scale) { who.append("rogue \(r.mood)") }
                if who.isEmpty { covering = 0 } else if grace <= 0 { covering += dt; total += dt; if covering > longest { longest = covering; culprit = who.joined(separator: ", ") } }
                if each() { break }
            }
            return time
        }
    }

    static func main() {
        geometry()
        memory()
        typing()
        shows()
        hours()
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }

    static func geometry() {
        for scale in scales {
            for (name, fields) in layouts {
                let areas = Clearing.areas(screens: [screen], fields: fields, scale: scale)
                expect(!areas.isEmpty && areas != [screen], "\(name) x\(scale): nowhere to go")
                let bodies = areas.map { Clearing.feet(in: $0, scale: scale) }
                for r in bodies { for p in [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.midY)] {
                    expect(r.width >= 0 && r.height >= 0 && screen.contains(p), "\(name) x\(scale): \(r)")
                    if name != "editor" { expect(!fields.contains { $0.frame.insetBy(dx: 1, dy: 1).intersects(Clearing.body(at: p, scale: scale)) }, "\(name) x\(scale): on a field at \(p)") }
                } }
                expect(bodies.map { $0.width * $0.height }.reduce(0, +) > 60_000, "\(name) x\(scale): no room left")
            }
            // Any number of fields anywhere
            for _ in 0..<400 {
                let fields = (0..<Int.random(in: 1...7)).map { _ -> Field in
                    let w = CGFloat.random(in: 40...1500), h = CGFloat.random(in: 20...900)
                    return Field(frame: CGRect(x: .random(in: -200...1400), y: .random(in: -100...850), width: w, height: h), caret: nil)
                }
                let areas = Clearing.areas(screens: [screen, CGRect(x: 1440, y: 0, width: 1920, height: 1055)], fields: fields, scale: scale)
                expect(areas.contains { $0.minX < 1440 } && areas.contains { $0.minX >= 1440 }, "a screen without any place")
                expect(areas.allSatisfy { $0.width > 30 && $0.height > 30 }, "a part too small")
            }
        }
        expect(Clearing.areas(screens: [screen], fields: [], scale: 1) == [screen], "changes the screen without fields")
        // What a speech bubble keeps off: the fields, or the line being written where a page fills the screen.
        for (name, fields) in layouts {
            let kept = Clearing.kept(screens: [screen], fields: fields, scale: 0.5).map(\.frame), areas = Clearing.areas(screens: [screen], fields: fields, scale: 0.5)
            expect(kept.count == fields.count && !areas.contains { a in kept.contains { $0.insetBy(dx: 1, dy: 1).intersects(a) } }, "\(name): keeps \(kept)")
            expect(name == "editor" ? kept[0].height < 400 && kept[0].contains(CGPoint(x: 500, y: 430)) : kept == fields.map(\.frame), "\(name): keeps the wrong part \(kept)")
        }
        expect(Clearing.kept(screens: [screen], fields: [], scale: 1).isEmpty, "keeps something without fields")
    }

    static func memory() {
        let w = FieldMemory.Window(id: 1, frame: CGRect(x: 100, y: 100, width: 1000, height: 700)), back = FieldMemory.Window(id: 2, frame: CGRect(x: 0, y: 0, width: 1440, height: 800))
        // A click at the bottom of a chat and the first key
        var m = FieldMemory()
        m.click(at: CGPoint(x: 500, y: 150), isText: false, in: [w, back], now: 0)
        expect(m.fields(in: [w, back], now: 0).isEmpty, "every click counts as a field")
        m.type(1, in: [w, back], now: 1)
        var f = m.fields(in: [w, back], now: 1)
        expect(f.count == 1 && f[0].frame.contains(CGRect(x: 110, y: 110, width: 980, height: 60)) && f[0].frame.height < 160, "chat: \(f)")
        // The window moves and grows
        let moved = FieldMemory.Window(id: 1, frame: CGRect(x: 300, y: 40, width: 1100, height: 760)); f = m.fields(in: [moved], now: 2)
        expect(f.count == 1 && f[0].frame.minX == 300 && f[0].frame.maxX == 1400 && f[0].frame.minY == 40, "does not follow its window: \(f)")
        expect(m.fields(in: [back], now: 3).isEmpty && m.fields(in: [w], now: 4).isEmpty, "a closed window keeps its field")
        // With the pointer for text there is no need to wait for a key; somewhere in a page
        m = FieldMemory(); m.click(at: CGPoint(x: 600, y: 450), isText: true, in: [w], now: 0); f = m.fields(in: [w], now: 0)
        expect(f.count == 1 && f[0].frame.contains(CGPoint(x: 600, y: 450)) && f[0].frame.height < 200, "page: \(f)")
        expect(m.fields(in: [w], now: 200).isEmpty, "keeps a place nobody typed in")
        // Typed without a click
        m = FieldMemory(); m.type(3, in: [w, back], now: 0); f = m.fields(in: [w, back], now: 0)
        expect(f.count == 1 && f[0].frame.minY == 100 && f[0].frame.width == 1000, "typing without a click: \(f)")
        // What macOS says beats the guess and is not repeated
        let real = CGRect(x: 300, y: 120, width: 600, height: 70); m.saw(real, caret: CGPoint(x: 320, y: 150), in: [w, back], now: 1); f = m.fields(in: [w, back], now: 1)
        expect(f.map(\.frame) == [real] && f[0].caret == CGPoint(x: 320, y: 150), "certain: \(f)")
        m.click(at: CGPoint(x: 600, y: 600), isText: false, in: [w, back], now: 2); m.type(5, in: [w, back], now: 2); expect(m.fields(in: [w, back], now: 2).map(\.frame) == [real], "guesses although it knows")
        // Makes room before macOS has answered, and takes its word then
        m.click(at: CGPoint(x: 600, y: 600), isText: true, in: [w, back], now: 2); expect(m.fields(in: [w, back], now: 2).count == 2, "waits for macOS: \(m.fields(in: [w, back], now: 2))")
        m.isNoText(in: w.id); expect(m.fields(in: [w, back], now: 2).map(\.frame) == [real], "keeps a wrong guess")
        m.click(at: CGPoint(x: 600, y: 600), isText: true, in: [w, back], now: 2); m.saw(real, caret: nil, in: [w, back], now: 2); expect(m.fields(in: [w, back], now: 2).map(\.frame) == [real], "keeps a guess it can replace")
        // Typing where macOS sees nothing: the click tells, unless a few keys were shortcuts
        m.click(at: CGPoint(x: 600, y: 600), isText: false, in: [w, back], now: 2); m.type(1, in: [w, back], now: 2); m.typesUnseen(in: [w, back], now: 2); expect(m.fields(in: [w, back], now: 2).count == 1, "takes a shortcut for typing")
        m.type(3, in: [w, back], now: 2); m.typesUnseen(in: [w, back], now: 2); m.isNoText(in: w.id); m.typesUnseen(in: [w, back], now: 2)
        f = m.fields(in: [w, back], now: 2); expect(f.count == 2 && f.contains { $0.frame.contains(CGPoint(x: 600, y: 600)) }, "believes that nobody types: \(f)")
        m.saw(real, caret: nil, in: [w, back], now: 2); expect(m.fields(in: [w, back], now: 2).map(\.frame) == [real], "keeps an unseen field after macOS has named it")
        m.saw(CGRect(x: 300, y: 120, width: 600, height: 140), caret: nil, in: [w, back], now: 3); expect(m.fields(in: [w, back], now: 3).count == 1, "a growing field counts twice")
        // Covered by another window, and long ago
        expect(m.fields(in: [FieldMemory.Window(id: 3, frame: CGRect(x: 200, y: 50, width: 900, height: 400)), w], now: 4).isEmpty, "sees through windows"); expect(m.fields(in: [w], now: 900).isEmpty, "remembers for ever")
    }

    /// The user types while somebody stands on the field, sleeps on it, or is dropped there.
    static func typing() {
        for scale in scales { for (name, fields) in layouts where name != "editor" { for round in 0..<4 {
            let w = World(scale: scale), label = "\(name) x\(scale)", target = fields.last!.frame
            w.run(0.5)
            w.dog.place(at: CGPoint(x: target.midX - 60, y: max(target.minY, 10))); w.cat.place(at: CGPoint(x: target.midX + 60, y: max(target.minY, 10))); w.robot.place(at: CGPoint(x: target.midX, y: max(target.minY, 10)))
            if round == 1 { w.dog.perform(.sleep); w.run(1) }
            w.said = []
            w.clear(fields)
            for i in 0..<240 { w.run(0.1); if i % 2 == 0 { w.dog.react(to: .keys(1)); w.cat.react(to: .keys(1)) } }
            expect(w.longest < 0.05, "\(label): \(w.culprit) for \(w.longest) s"); expect(w.total < 0.5, "\(label): \(w.total) s in all")
            expect(!w.dog.isDodging && !w.cat.isDodging && !w.robot.isDodging, "\(label): never stops dodging")
            if round == 0 { expect(w.said.contains { $0.hasPrefix("P:") }, "\(label): goes without a word") }
        } } }
        // Dropped on the field by hand
        for scale in scales { for _ in 0..<12 {
            let w = World(scale: scale), field = layouts[0].1; w.clear(field); w.run(3); expect(w.longest < 0.05, "before the drop x\(scale): \(w.culprit) \(w.longest)")
            w.dog.pickUp(); for i in 0..<30 { w.cursor = CGPoint(x: 400 + CGFloat(i) * 10, y: 100); w.run(1 / 30.0) }
            var way: [String] = [], n = 0
            w.run(1); w.dog.letGo(); w.grace = 1.6; w.run(6) {
                n += 1; if n % 6 == 0, way.count < 40 { way.append("\(w.dog.anim)\(w.dog.isDodging ? "!" : "") \(Int(w.dog.position.x)),\(Int(w.dog.position.y))") }
                return false
            }
            expect(w.longest < 0.05, "dropped x\(scale): \(w.culprit) \(w.longest), the way: \(way.joined(separator: " > "))")
        } }
        // A search bar that unfolds under somebody already on the way out: a new way out at once
        for scale in scales { for round in 0..<6 {
            let w = World(scale: scale), middle = CGPoint(x: 600 + 40 * CGFloat(round), y: 500); w.dog.place(at: middle); w.run(0.1)
            for height in [60, 160, 300, 440] as [CGFloat] { w.clear([Field(frame: CGRect(x: 400, y: 700 - height, width: 640, height: height), caret: nil)]); w.run(0.2) }
            w.grace = 0.45; w.run(2); expect(w.longest < 0.05, "slow under a growing search bar x\(scale): \(w.culprit) \(w.longest)")
        } }
        // Interrupted on the way out: goes on leaving
        for scale in scales { for (what, interrupt) in [("keys", { $0.react(to: .keys(1)) }), ("a stroll", { $0.run(.stroll) }), ("a poke", { $0.perform(.poke) }), ("a greeting", { $0.greetReturn(after: 500) })] as [(String, (PetBrain) -> Void)] {
            let w = World(scale: scale); w.dog.place(at: CGPoint(x: 700, y: 60)); w.run(0.1); w.clear(layouts[0].1); w.run(0.15); interrupt(w.dog)
            w.grace = 0.7; w.run(3); expect(w.longest < 0.05, "\(what) in the middle of a leap x\(scale): \(w.culprit) \(w.longest)")
        } }
        // Nobody stays in the gap between two fields
        let gap = World(scale: 0.35); gap.dog.place(at: CGPoint(x: 667, y: 249)); gap.clear(layouts.first { $0.0 == "form" }!.1); gap.run(1.5); expect(!(480...960).contains(gap.dog.position.x) || !(190...610).contains(gap.dog.position.y), "stays in the gap: \(gap.dog.position)")
        // Runs its figure of eight beside a field, and not across it
        for scale in scales { for (name, fields) in layouts where name != "editor" { for x in stride(from: 100, to: 1400, by: 260) as StrideTo<CGFloat> {
            let w = World(scale: scale); w.clear(fields); w.run(1.5); let start = Clearing.exit(from: CGPoint(x: x, y: 170), fields: fields, areas: w.dog.areas, scale: scale) ?? CGPoint(x: x, y: 170)
            w.dog.place(at: start); w.dog.perform(.zoomies); w.grace = 0; w.run(4); expect(w.longest < 0.05, "zoomies by \(name) x\(scale) from \(start): \(w.culprit) \(w.longest)")
        } } }
        // Goes on sleeping next to the field
        var slept = 0
        for _ in 0..<10 {
            let w = World(scale: 0.5); w.dog.place(at: CGPoint(x: 700, y: 60)); w.dog.perform(.sleep); w.run(3); guard w.dog.anim == .sleep else { continue }
            w.clear(layouts[0].1); w.run(5); if w.dog.anim == .sleep || w.dog.trick == .lounge { slept += 1 }
            expect(!w.dog.isInTheWay, "sleeps on the field")
        }
        expect(slept >= 7, "wide awake after moving over: \(slept) of 10")
    }

    /// Every show with the user typing in the usual places.
    static func shows() {
        var all: [Director.Show] = Duo.Game.allCases.map { .duo($0) } + Encounters.Game.allCases.map { .meet($0) } + Party.Game.allCases.map { .party($0) }
        all += [.spar(.corgi), .spar(.cat), .rogue(.printer), .rogue(.vacuum), .rogue(.clock)]
        var worst = 0.0, played = 0, missed: [String: Int] = [:]
        for show in all { for (name, fields) in layouts { for scale in [0.35, 0.5, 1, 1.8] as [CGFloat] { for late in [false, true] {
            let w = World(scale: scale), label = "\(show.name) with \(name) x\(scale)\(late ? ", field appears later" : "")"
            if !late { w.clear(fields) }
            w.run(1.5)
            guard w.director.start(show) else { missed[show.name, default: 0] += 1; continue }
            played += 1
            if late { w.run(.random(in: 0.5...9)); w.clear(fields) }
            var typed = 0.0
            let time = w.run(75, rate: 30) { typed += 1 / 30.0; if typed > 6, typed < 9 { w.dog.react(to: .keys(1)); w.cat.react(to: .keys(1)) }; return !w.director.isBusy }
            expect(time < 74, "\(label) never ends")
            w.run(4, rate: 30)
            expect(w.longest < 0.35, "\(label): \(w.culprit) for \(w.longest) s")
            worst = max(worst, w.longest)
        } } } }
        print("\(played) shows next to text fields, longest cover \(String(format: "%.2f", worst)) s; not started:", missed)
        expect(played > all.count * 40, "only \(played) shows start next to a field")
    }

    /// Hours of life while fields come and go.
    static func hours() {
        for scale in [0.5, 1] as [CGFloat] {
            let w = World(scale: scale); var change = 0.0, kind = "", busy = 0.0
            w.robot.autoFoes = true
            w.run(2 * 3600, rate: 20, directed: true) {
                change -= 0.05
                if change <= 0 { change = .random(in: 8...90); let next = layouts.randomElement()!; kind = next.0; w.clear(Int.random(in: 0..<4) == 0 ? [] : next.1); w.cursor = CGPoint(x: .random(in: 50...1390), y: .random(in: 40...820)) }
                if Int(w.t) % 30 < 14, Int(w.t * 20) % 4 == 0 { w.director.presence.pressed(1); w.dog.react(to: .keys(1)); w.cat.react(to: .keys(1)) }
                if w.director.isBusy { busy += 0.05 }
                if Int(w.t * 20) % 24_000 == 0 { w.dog.mind.ate(); w.cat.mind.ate() }
                return false
            }
            print("2 h at x\(scale): on a field for \(String(format: "%.1f", w.total)) s, at most \(String(format: "%.2f", w.longest)) s at a time (\(w.culprit)), last \(kind), shows \(Int(busy / 72))% of the time")
            expect(w.longest < 0.5 && w.total < 20, "x\(scale): \(w.total) s on fields, \(w.longest) s at a time"); expect(busy > 200, "no shows any more")
        }
    }
}

// Headless check of PetBrain. Run: ./tools/check.sh
import Foundation

@main
enum PetsCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) {
        if !ok { failures += 1; print("FAIL \(what)") }
    }

    @MainActor static func main() {
        let far = CGPoint(x: 900, y: 500)
        for rate in [20.0, 60, 120] {
            for scale in [0.35, 0.5, 0.75, 1, 1.8] {
                for trick in Trick.menu + [.pawL, .pawR, .love, .dizzy, .poke] where trick != .sleep {
                    let label = "\(trick) @\(Int(rate))Hz x\(scale)"
                    let brain = PetBrain(position: far)
                    brain.scale = scale
                    brain.autoTricks = false
                    brain.roams = false
                    let cursor = CGPoint(x: far.x + 60 * scale, y: far.y)
                    brain.tick(dt: 1 / rate, cursor: cursor)
                    brain.perform(trick)
                    var time = 0.0, travelled: CGFloat = 0, particles = 0, highest: CGFloat = 0
                    while brain.trick != nil, time < 30 {
                        brain.tick(dt: 1 / rate, cursor: cursor)
                        time += 1 / rate
                        travelled = max(travelled, hypot(brain.position.x - far.x, brain.position.y - far.y))
                        particles = max(particles, brain.fx.particles.count)
                        highest = max(highest, brain.lift)
                        sane(brain, label)
                    }
                    expect(time < 15, "\(label) never ends")
                    expect(time > 0.3, "\(label) ends at once")
                    expect(travelled < 420 * scale, "\(label) wanders off \(travelled)")
                    expect(particles <= FX.limit, "\(label) too many particles")
                    if trick == .balloon { expect(highest > 80 * scale, "\(label) never flies") }
                    for _ in 0..<Int(rate * 5) { brain.tick(dt: 1 / rate, cursor: cursor) }
                    expect(brain.lift == 0 && abs(brain.squash - 1) < 0.01, "\(label) does not settle")
                    expect(!brain.isLively, "\(label) keeps the fast loop running")
                    if rate == 60, scale == 1 { print(String(format: "%-10@ %.1fs", trick.rawValue as NSString, time)) }
                }
            }
        }

        // Chasing: arrives next to the cursor and stops, even when a trick is interrupted mid-air.
        for trick in [nil, Trick.balloon, .zoomies, .tailChase, .playDead] {
            let brain = PetBrain(position: .zero)
            brain.autoTricks = false
            brain.roams = false
            brain.tick(dt: 1 / 60, cursor: CGPoint(x: 50, y: 0))
            if let trick { brain.perform(trick) }
            for _ in 0..<100 { brain.tick(dt: 1 / 60, cursor: CGPoint(x: 50, y: 0)) }
            let cursor = CGPoint(x: 1_500, y: 700)
            for _ in 0..<600 { brain.tick(dt: 1 / 60, cursor: cursor); sane(brain, "chase") }
            let d = hypot(cursor.x - brain.position.x, cursor.y - brain.position.y - 30)
            expect(d < 101 && !brain.isMoving && brain.lift == 0, "chase after \(String(describing: trick)) ends \(d) away")
        }

        // Petting: rubbing over the corgi starts .love, and it stops after the hand leaves.
        let brain = PetBrain(position: .zero)
        brain.autoTricks = false
        brain.roams = false
        var petted = false
        for i in 0..<180 {
            brain.tick(dt: 1 / 60, cursor: CGPoint(x: 28 * sin(Double(i) / 60 * 2 * .pi * 2.5), y: 40))
            petted = petted || brain.trick == .love
        }
        expect(petted, "petting is not recognised")
        for _ in 0..<240 { brain.tick(dt: 1 / 60, cursor: CGPoint(x: 70, y: 40)) }
        expect(brain.trick != .love, "petting never stops")

        // Two simulated hours with a wandering cursor and automatic tricks.
        let long = PetBrain(position: .zero)
        long.roams = false
        var seen = Set<Trick>(), cursor = CGPoint.zero
        for i in 0..<(7_200 * 30) {
            if i % 1_200 == 0 { cursor = CGPoint(x: .random(in: 0...2_500), y: .random(in: 0...1_400)) }
            if i % 977 == 0 { long.click(left: Bool.random()) }
            long.tick(dt: 1 / 30, cursor: cursor)
            if let trick = long.trick { seen.insert(trick) }
            sane(long, "long run")
        }
        expect(Trick.auto.allSatisfy(seen.contains), "never played: \(Trick.auto.filter { !seen.contains($0) })")

        reactions()
        roaming()
        duo()
        life()
        climbing()
        ball()
        watcher()

        let idle = PetBrain(position: .zero)
        idle.autoTricks = false
        idle.roams = false
        for _ in 0..<1_000 { idle.tick(dt: 1 / 20, cursor: CGPoint(x: 70, y: 0)) }
        expect(idle.anim == .sleep, "does not fall asleep")

        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES")
        exit(failures == 0 ? 0 : 1)
    }

    static func duo() {
        let screen = CGRect(x: 0, y: 60, width: 1_470, height: 860)
        func make(_ scale: CGFloat = 1, _ a: CGPoint = CGPoint(x: 300, y: 200), _ b: CGPoint = CGPoint(x: 1_200, y: 700)) -> Duo {
            let dog = PetBrain(position: a), cat = PetBrain(position: b, species: .cat)
            for pet in [dog, cat] { pet.scale = scale; pet.areas = [screen]; pet.autoTricks = false }
            return Duo(dog: dog, cat: cat)
        }
        func step(_ d: Duo, rate: Double = 60) {
            let before = [d.dog.position, d.cat.position]
            d.tick(dt: 1 / rate)
            for (pet, old) in zip([d.dog, d.cat], before) {
                pet.tick(dt: 1 / rate, cursor: CGPoint(x: 5, y: 5))
                sane(pet, "duo \(String(describing: d.game))")
                let jump = hypot(pet.position.x - old.x, pet.position.y - old.y)
                expect(jump < 75 * max(pet.scale, 1), "\(String(describing: d.game)) \(d.phase) jumps \(jump)")
                // Alone, a trick next to the edge may carry a pet a little outside; it walks back afterwards.
                guard d.game != nil || pet.trick == .thrown else { continue }
                expect(screen.insetBy(dx: -70 * max(pet.scale, 1), dy: -70 * max(pet.scale, 1)).contains(pet.position), "\(String(describing: d.game)) leaves the screen at \(pet.position)")
            }
        }

        // Every game from far apart and from close by: starts, plays, ends, both free and calm again.
        for scale in [0.35, 1, 1.8] {
            for game in Duo.Game.allCases {
                for near in [false, true] {
                    for _ in 0..<6 {
                        let d = make(scale, CGPoint(x: 300, y: 200), near ? CGPoint(x: 340, y: 210) : CGPoint(x: 1_200, y: 700))
                        var said = 0, time = 0.0
                        d.dog.onSay = { _ in said += 1 }
                        d.cat.onSay = { _ in said += 1 }
                        d.play(game)
                        while d.game != nil, time < 40 { step(d); time += 1 / 60 }
                        expect(time > 1.5 && time < 60, "\(game) x\(scale) lasts \(time)s")
                        expect(said >= 2, "\(game) is silent")
                        expect(!d.dog.inScene && !d.cat.inScene, "\(game) does not release the pets")
                        for _ in 0..<500 where !calm(d.dog) || !calm(d.cat) { step(d) }
                        expect(calm(d.dog) && calm(d.cat), "\(game) leaves someone stuck: \(String(describing: d.dog.trick)) \(String(describing: d.cat.trick))")
                    }
                }
            }
        }

        // The user can always step in.
        for game in Duo.Game.allCases {
            for after in [0.1, 1.5, 3.5] {
                let d = make(1, CGPoint(x: 600, y: 300), CGPoint(x: 700, y: 300))
                d.play(game)
                for _ in 0..<Int(after * 60) { step(d) }
                guard d.game != nil else { continue }
                d.cat.tick(dt: 0, cursor: CGPoint(x: d.cat.position.x, y: d.cat.position.y + 40))
                d.cat.pickUp()
                d.tick(dt: 1 / 60)
                expect(d.game == nil && !d.dog.inScene && d.cat.isHeld, "\(game) goes on without the cat")
            }
        }

        // Three hours on their own: they meet regularly, play everything, and still do other things.
        let d = make()
        d.dog.autoTricks = true
        d.cat.autoTricks = true
        var games: [String: Int] = [:], last: Duo.Game?, busy = 0
        for _ in 0..<(3 * 3_600 * 30) {
            step(d, rate: 30)
            if d.game != nil { busy += 1 }
            if last == nil, let g = d.game { games["\(g)", default: 0] += 1 }
            last = d.game
        }
        let total = games.values.reduce(0, +), share = Double(busy) / (3 * 3_600 * 30)
        print("three hours together:", games, String(format: "%.0f%% of the time", share * 100))
        expect(games.count == Duo.Game.allCases.count && total > 120, "too few games: \(games)")
        expect(share < 0.6, "never rest from each other: \(share)")
    }

    /// Eight hours with nobody around except one meal and some petting: needs stay healthy, everything gets done.
    static func life() {
        let screen = CGRect(x: 0, y: 60, width: 1_470, height: 860)
        for species in [Species.corgi, .cat] {
            let b = PetBrain(position: CGPoint(x: 700, y: 300), species: species)
            b.areas = [screen]
            b.ledges = [Ledge(id: 7, windowX: 300, from: 300, to: 1_000, y: 520)]
            var thoughts: [String: Int] = [:], low = Needs(food: 1, energy: 1, fun: 1, love: 1), slept = 0, perched = 0, tricks = Set<Trick>()
            let ticks = 8 * 3_600 * 20
            for i in 0..<ticks {
                b.mind.hour = (9 + i / 72_000) % 24
                b.tick(dt: 1 / 20, cursor: CGPoint(x: 5, y: 5))
                sane(b, "life")
                thoughts[b.mind.thought, default: 0] += 1
                let n = b.mind.needs
                low = Needs(food: min(low.food, n.food), energy: min(low.energy, n.energy), fun: min(low.fun, n.fun), love: min(low.love, n.love))
                if b.isAsleep { slept += 1 }
                if b.perch != nil { perched += 1; expect(abs(b.position.y - 520) < 1, "\(species) floats next to the window at \(b.position.y)") }
                if let t = b.trick { tricks.insert(t) }
            }
            print(species, "8h: low food \(pct(low.food)) energy \(pct(low.energy)) fun \(pct(low.fun)), asleep \(100 * slept / ticks)%, on window \(100 * perched / ticks)%, \(thoughts.count) thoughts")
            expect(low.food > 0.02 && low.energy > 0.05 && low.fun > 0.02, "\(species) is neglected: \(low)")
            expect(slept > ticks / 50 && slept < ticks * 6 / 10, "\(species) sleeps \(100 * slept / ticks)%")
            expect(perched > 0, "\(species) never climbs")
            for t in [Trick.groom, .lounge, .dig, .beg, .yawn, .stretch, .leap] { expect(tricks.contains(t), "\(species) never does \(t)") }
        }

        // Memory: avoids where it was carried away from, likes where it was put.
        let m = PetMind(species: .corgi)
        m.wasTaken(from: CGPoint(x: 100, y: 100))
        expect(m.rate(CGPoint(x: 120, y: 110), cursor: nil, reach: 180) < m.rate(CGPoint(x: 600, y: 110), cursor: nil, reach: 180), "forgets the bad spot")
        m.wasPut(at: CGPoint(x: 100, y: 100))
        expect(m.rate(CGPoint(x: 120, y: 110), cursor: nil, reach: 180) == 0 && m.favorite != nil, "being put somewhere does not make it good again")

        // Thrown again and again it sulks, and petting fixes that.
        let b = PetBrain(position: CGPoint(x: 700, y: 400))
        b.areas = [screen]
        var sulked = false
        for _ in 0..<5 where !sulked {
            for _ in 0..<600 where b.trick != nil { b.tick(dt: 1 / 60, cursor: CGPoint(x: 700, y: 430)) }
            b.pickUp()
            var hand = CGPoint(x: 700, y: 430)
            for _ in 0..<8 { hand.x += 50; b.tick(dt: 1 / 60, cursor: hand) }
            b.letGo()
            for _ in 0..<600 { b.tick(dt: 1 / 60, cursor: CGPoint(x: 5, y: 5)); if b.trick == .sulk { sulked = true; break } }
        }
        expect(sulked, "never sulks")
        for i in 0..<180 where b.trick == .sulk { b.tick(dt: 1 / 60, cursor: CGPoint(x: b.position.x + 28 * sin(Double(i) / 60 * 2 * .pi * 2.5), y: b.position.y + 40)) }
        expect(b.trick == .love, "petting does not end the sulk: \(String(describing: b.trick))")
    }

    static func calm(_ b: PetBrain) -> Bool { b.trick == nil || b.trick!.isCalm || b.isAsleep }
    static func pct(_ x: Double) -> String { "\(Int(x * 100))%" }

    static func climbing() {
        // Covered edges are not offered.
        let back = CGRect(x: 0, y: 0, width: 1_000, height: 500), front = CGRect(x: 300, y: 300, width: 400, height: 400)
        let l = Ledge.visible(windows: [(1, front), (2, back)], minimum: 130)
        expect(l == [Ledge(id: 1, windowX: 300, from: 300, to: 700, y: 700), Ledge(id: 2, windowX: 0, from: 0, to: 300, y: 500)], "ledges: \(l)")
        expect(Ledge.visible(windows: [(1, CGRect(x: 0, y: 0, width: 1_200, height: 700)), (2, back)], minimum: 130).count == 1, "hidden edge offered")

        let screen = CGRect(x: 0, y: 60, width: 1_470, height: 860)
        func seated(_ species: Species) -> PetBrain {
            for _ in 0..<60 {
                let b = PetBrain(position: CGPoint(x: 650, y: 300), species: species)
                b.areas = [screen]
                b.ledges = [Ledge(id: 7, windowX: 300, from: 300, to: 1_000, y: 520)]
                for _ in 0..<(60 * 240) { b.tick(dt: 1 / 60, cursor: CGPoint(x: 5, y: 5)); if b.perch == 7 && b.trick == nil && !b.isMoving { return b } }
            }
            expect(false, "\(species) never sits on the window")
            return PetBrain(position: .zero)
        }
        for species in [Species.corgi, .cat] {
            // Rides along when the window moves.
            let b = seated(species), x = b.position.x
            for i in 1...10 { b.ledges = [Ledge(id: 7, windowX: 300 + CGFloat(i) * 8, from: 300 + CGFloat(i) * 8, to: 1_000 + CGFloat(i) * 8, y: 520 + CGFloat(i) * 3)] }
            expect(b.perch == 7 && abs(b.position.x - x - 80) < 1 && abs(b.position.y - 550) < 1, "\(species) does not ride the window")
            // Falls when it closes, and lands on the floor.
            b.ledges = []
            expect(b.trick == .fall && b.perch == nil, "\(species) keeps sitting on nothing")
            var landed = false
            for _ in 0..<240 { b.tick(dt: 1 / 60, cursor: CGPoint(x: 5, y: 5)); sane(b, "fall"); if b.trick != .fall { landed = true; expect(species == .cat ? b.trick != .dizzy : b.trick == .dizzy, "\(species) lands wrong: \(String(describing: b.trick))"); break } }
            expect(landed && b.position.y < 130, "\(species) hangs in the air at \(b.position.y)")
            // Can be taken off by hand.
            let c = seated(species)
            c.tick(dt: 1 / 60, cursor: CGPoint(x: c.position.x, y: c.position.y + 40))
            c.pickUp()
            expect(c.isHeld && c.perch == nil, "\(species) cannot be taken off the window")
        }
    }

    static func ball() {
        let screen = CGRect(x: 0, y: 60, width: 1_470, height: 860), user = CGPoint(x: 300, y: 500)
        for scale in [0.35, 1, 1.8] {
            for who in [[Species.corgi], [.cat], [.corgi, .cat]] {
                var brought = 0, batted = 0
                for round in 0..<12 {
                    let pets = who.enumerated().map { i, s -> PetBrain in
                        let b = PetBrain(position: CGPoint(x: 500 + 300 * CGFloat(i), y: 200), species: s)
                        b.scale = scale; b.areas = [screen]; b.autoTricks = false
                        return b
                    }
                    let ball = Ball(position: CGPoint(x: 900, y: 400))
                    ball.scale = scale; ball.areas = [screen]
                    let play = Playtime(ball: ball, pets: pets)
                    ball.toss(CGVector(dx: round % 2 == 0 ? 800 : -900, dy: 200), up: 500)
                    var t = 0.0
                    while ball.isLive || play.isPlaying, t < 40 {
                        play.tick(dt: 1 / 60, cursor: user)
                        for p in pets { p.tick(dt: 1 / 60, cursor: user); sane(p, "ball") }
                        expect(screen.insetBy(dx: -40, dy: -40).contains(ball.position) && ball.height < 900 && ball.height >= 0, "ball escapes to \(ball.position) \(ball.height)")
                        t += 1 / 60
                    }
                    expect(t < 40 && !ball.inMouth && pets.allSatisfy { !$0.inScene && $0.mouthful == nil }, "\(who) x\(scale): play does not end cleanly")
                    if hypot(ball.position.x - user.x, ball.position.y - user.y) < 260 * max(scale, 0.7) { brought += 1 }
                    if pets.contains(where: { $0.mind.species == .cat && $0.mind.needs.fun > 0.7 }) { batted += 1 }
                }
                if who == [.corgi] { expect(brought >= 10, "corgi x\(scale) brings the ball back only \(brought)/12 times") }
                if who == [.cat] { expect(batted >= 9, "cat x\(scale) plays only \(batted)/12 times") }
            }
        }
        // Picking up the corgi with the ball in its mouth drops the ball.
        let b = PetBrain(position: CGPoint(x: 900, y: 380))
        b.areas = [screen]
        let ball = Ball(position: CGPoint(x: 960, y: 400))
        ball.areas = [screen]
        let play = Playtime(ball: ball, pets: [b])
        ball.toss(.zero, up: 100)
        for _ in 0..<600 where !ball.inMouth { play.tick(dt: 1 / 60, cursor: user); b.tick(dt: 1 / 60, cursor: user) }
        expect(b.prop?.kind == .ball, "does not carry the ball")
        b.pickUp()
        play.tick(dt: 1 / 60, cursor: user)
        expect(!ball.inMouth && b.mouthful == nil && b.isHeld, "keeps the ball when picked up")
    }

    static func roaming() {
        let screen = CGRect(x: 0, y: 60, width: 1_470, height: 860), second = CGRect(x: 1_470, y: 0, width: 1_920, height: 1_050)
        func inside(_ b: PetBrain, _ margin: CGFloat = 1) -> Bool { b.areas.contains { $0.insetBy(dx: -margin, dy: -margin).contains(b.position) } }

        // An hour alone: explores, stays on screen, runs, naps, and rests part of the time.
        for scale in [0.35, 1, 1.8] {
            let b = PetBrain(position: CGPoint(x: 5_000, y: 5_000))   // starts lost, must find its way back
            b.scale = scale
            b.areas = [screen, second]
            var minX = CGFloat.infinity, maxX = -CGFloat.infinity, moving = 0, slept = 0, ran = 0, outside = 0
            let ticks = 3_600 * 30
            for i in 0..<ticks {
                b.tick(dt: 1 / 30, cursor: CGPoint(x: 10, y: 1_000))
                sane(b, "roam")
                guard i > 30 * 40 else { continue }
                minX = min(minX, b.position.x); maxX = max(maxX, b.position.x)
                if b.isMoving { moving += 1 }
                if b.anim == .sleep { slept += 1 }
                if b.anim == .run { ran += 1 }
                if !inside(b, 260 * scale) { outside += 1 }
            }
            let share = Double(moving) / Double(ticks)
            expect(maxX - minX > 1_400, "x\(scale) hardly explores: \(minX)...\(maxX)")
            expect(share > 0.1 && share < 0.8, "x\(scale) moves \(share) of the time")
            expect(slept > 0 && ran > 0, "x\(scale) never naps or runs")
            expect(outside == 0, "x\(scale) leaves the screen for \(outside) ticks")
        }

        func make() -> PetBrain {
            let b = PetBrain(position: CGPoint(x: 700, y: 400))
            b.autoTricks = false
            b.areas = [screen]
            b.tick(dt: 1 / 60, cursor: CGPoint(x: 700, y: 430))
            return b
        }
        // Moving the mouse around does not make it follow.
        let free = make()
        for i in 0..<60 { free.tick(dt: 1 / 60, cursor: CGPoint(x: 700 + i * 10, y: 430)) }
        expect(!free.isMoving && free.position == CGPoint(x: 700, y: 400), "still follows the mouse")

        // Pick up, carry slowly, put down: ends below the cursor and stays there for a while.
        for busy in [nil, Trick.balloon, .sleep, .zoomies] {
            let b = make()
            if let busy { b.perform(busy); for _ in 0..<120 { b.tick(dt: 1 / 60, cursor: CGPoint(x: 700, y: 430)) } }
            b.pickUp()
            var hand = CGPoint(x: 700, y: 430)
            for _ in 0..<120 { hand.x += 4; hand.y += 1; b.tick(dt: 1 / 60, cursor: hand); sane(b, "held") }
            expect(b.anim == .held && b.isHeld, "is not held")
            for _ in 0..<60 { b.tick(dt: 1 / 60, cursor: hand) }
            b.letGo()
            for _ in 0..<300 { b.tick(dt: 1 / 60, cursor: hand); sane(b, "dropped") }
            let off = hypot(b.position.x - hand.x, b.position.y + 84 + 24 - hand.y)
            expect(off < 25, "\(String(describing: busy)): lands \(off) away from the hand")
            expect(!b.isMoving && b.trick == nil && b.lift == 0 && !b.isHeld, "does not stay where it was put")
        }

        // A fast release throws it; it bounces off the edges and never leaves the screen.
        for (dx, dy) in [(60.0, 0.0), (-60, 5), (0, 50), (20, -50)] {
            let b = make()
            b.pickUp()
            var hand = CGPoint(x: 700, y: 560)
            for _ in 0..<8 { hand.x += dx; hand.y += dy; b.tick(dt: 1 / 60, cursor: hand) }
            b.letGo()
            expect(b.trick == .thrown, "is not thrown")
            var dizzy = false
            for _ in 0..<600 { b.tick(dt: 1 / 60, cursor: hand); sane(b, "thrown"); dizzy = dizzy || b.trick == .dizzy; expect(inside(b, 60), "flies off to \(b.position)") }
            expect(dizzy && b.trick != .thrown, "never lands")
        }

        // A file drag calls it over; afterwards it is free again.
        let helper = make(), far = CGPoint(x: 1_300, y: 800)
        helper.react(to: .dragStarted(files: true))
        expect(helper.prop == nil || helper.isCarrying, "file state")
        for _ in 0..<240 { helper.tick(dt: 1 / 60, cursor: far) }
        expect(helper.prop?.kind == .file && hypot(helper.position.x - far.x, helper.position.y - far.y) < 160, "does not fetch the file")
        helper.react(to: .dragEnded(files: true))
        for _ in 0..<120 { helper.tick(dt: 1 / 60, cursor: CGPoint(x: 100, y: 100)) }
        expect(hypot(helper.position.x - far.x, helper.position.y - far.y) < 200, "keeps following after the drop")

        // Reactions interrupt a stroll at once.
        let walker = PetBrain(position: CGPoint(x: 700, y: 400))
        walker.autoTricks = false
        walker.areas = [screen]
        for _ in 0..<2_000 where !walker.isMoving { walker.tick(dt: 1 / 60, cursor: .zero) }
        walker.react(to: .pluggedIn)
        for _ in 0..<5 { walker.tick(dt: 1 / 60, cursor: .zero) }
        expect(walker.trick == .zoomies, "a stroll delays reactions")
    }

    static func reactions() {
        let near = CGPoint(x: 60, y: 0), away = CGPoint(x: 1_200, y: 500)
        func make() -> PetBrain {
            let b = PetBrain(position: .zero)
            b.autoTricks = false
            b.roams = false
            b.tick(dt: 1 / 60, cursor: near)
            return b
        }
        func run(_ b: PetBrain, _ seconds: Double, to cursor: CGPoint, _ each: () -> Void = {}) {
            for _ in 0..<Int(seconds * 60) { b.tick(dt: 1 / 60, cursor: cursor); sane(b, "reaction"); each() }
        }

        let drag = make()
        drag.react(to: .dragStarted(files: true))
        var alwaysHeld = true
        run(drag, 3, to: away) { alwaysHeld = alwaysHeld && drag.prop?.kind == .file }
        expect(alwaysHeld, "the file is not carried all the way")
        drag.react(to: .dragEnded(files: true))
        expect(drag.prop == nil, "the file stays in the mouth after the drop")
        run(drag, 0.2, to: away)
        expect(drag.trick == .love, "no reaction to the drop")
        run(drag, 6, to: away)
        expect(!drag.isLively, "does not calm down after a drag")

        let text = make()
        text.react(to: .dragStarted(files: false))
        expect(!text.isCarrying, "carries something that is not a file")

        let typing = make()
        var left = false, right = false
        for _ in 0..<40 {
            typing.react(to: .keys(1))
            run(typing, 0.15, to: near) { left = left || typing.trick == .pawL; right = right || typing.trick == .pawR }
        }
        expect(left && right && typing.prop?.kind == .keyboard, "does not drum on the keyboard")
        run(typing, 5, to: near)              // sits down in the fourth second
        expect(typing.prop == nil && !typing.isLively, "keyboard stays after typing")

        let events: [Happening] = [.scrolledWildly, .busyMachine, .appOpened(.music, "Spotify"), .appOpened(.other, "Notes"), .appClosed("Notes"),
                                   .diskAdded("USB"), .diskRemoved, .pluggedIn, .unplugged, .batteryLow, .wokeUp]
        for event in events {
            let b = make()
            var said = 0
            b.onSay = { _ in said += 1 }
            // Arrives while the corgi is running: must wait, then happen.
            run(b, 0.3, to: away)
            b.react(to: event)
            run(b, 12, to: away)
            expect(said > 0 || event == .diskRemoved, "\(event) gets no reaction")
            expect(!b.isLively, "\(event) does not calm down")
        }
    }

    @MainActor static func watcher() {
        var down = false, dragChange = 5, files = true, copies = 1, keys = 100
        let w = SystemWatcher(signals: .init(isMouseDown: { down }, dragChange: { dragChange }, dragHasFiles: { files },
                                             copyChange: { copies }, keyCount: { keys }))
        var log: [Happening] = [], now = 0.0
        w.onEvent = { log.append($0) }
        func poll() { now += 0.5; w.poll(now: now) }
        func check(_ expected: [Happening], _ what: String) { expect(log == expected, "\(what): \(log)"); log = [] }

        poll(); check([], "quiet start")
        down = true; poll(); poll(); check([], "plain press")
        dragChange += 1; poll(); poll(); check([.dragStarted(files: true)], "file drag")
        down = false; poll(); poll(); check([.dragEnded(files: true)], "drop")
        down = true; poll(); check([], "press after an old drag")
        files = false; dragChange += 2; poll(); down = false; poll()
        check([.dragStarted(files: false), .dragEnded(files: false)], "text drag")
        copies += 1; poll(); poll(); check([.copied], "copy")
        keys += 3; poll(); poll(); check([.keys(3)], "typing")
        for i in 0..<20 { w.scroll(600, now: 100 + Double(i) * 0.05) }
        for i in 0..<20 { w.scroll(600, now: 103 + Double(i) * 0.05) }
        check([.scrolledWildly], "scrolling")
        for (id, name, kind) in [("com.spotify.client", "Spotify", AppKind.music), ("com.agilebits.onepassword7", "1Password", .other),
                                 ("com.microsoft.VSCode", "Code", .code), ("com.google.Chrome", "Google Chrome", .browser), ("com.vng.zalo", "Zalo", .chat)] {
            expect(SystemWatcher.kind(of: id, name: name) == kind, "wrong kind for \(name)")
        }
    }

    static func sane(_ b: PetBrain, _ label: String) {
        let finite = [b.position.x, b.position.y, b.lift, b.squash, b.lean].allSatisfy(\.isFinite)
        let inside = b.frame >= 0 && b.frame < b.anim.frames && (0..<16).contains(b.direction)
        if !finite || !inside || b.lift < 0 { expect(false, "\(label): bad state \(b.anim) frame \(b.frame) lift \(b.lift)") }
    }
}

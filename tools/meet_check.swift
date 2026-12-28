// Headless check of what happens between the robot and the pets. Run: ./tools/check.sh
import Foundation

@main
enum MeetCheck {
    static var failures = 0
    static func expect(_ ok: Bool, _ what: String) { if !ok { failures += 1; if failures < 40 { print("FAIL \(what)") } } }
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 860)

    final class World {
        let robot = RobotBrain(position: CGPoint(x: 700, y: 200)), dog = PetBrain(position: CGPoint(x: 300, y: 120)), cat = PetBrain(position: CGPoint(x: 1100, y: 140), species: .cat)
        let meet: Encounters, duo: Duo
        var said: [String] = [], t = 0.0
        var cursor: CGPoint?
        init(scale: CGFloat = 1, pets: Int = 2) {
            meet = Encounters(robot: robot, pets: pets == 2 ? [dog, cat] : pets == 1 ? [dog] : [])
            duo = Duo(dog: dog, cat: cat)
            robot.areas = [screen]; robot.scale = scale; robot.autoFoes = false
            robot.onSay = { [unowned self] in said.append("R:" + $0) }
            for p in [dog, cat] { p.areas = [screen]; p.scale = scale; p.onSay = { [unowned self] in said.append("P:" + $0) } }
        }
        func run(_ seconds: Double, rate: Double = 60, duoToo: Bool = false, _ each: () -> Bool = { false }) {
            for _ in 0..<Int(seconds * rate) {
                t += 1 / rate
                let c = cursor ?? CGPoint(x: 720 + 500 * cos(t / 3), y: 700 + 100 * sin(t))
                if duoToo { duo.tick(dt: 1 / rate) }
                meet.tick(dt: 1 / rate)
                dog.tick(dt: 1 / rate, cursor: c); cat.tick(dt: 1 / rate, cursor: c); robot.tick(dt: 1 / rate, cursor: c)
                meet.settle()
                sane()
                if each() { return }
            }
        }
        func sane() {
            for p in [dog, cat] { expect(p.position.x.isFinite && p.position.y.isFinite && p.lift.isFinite && p.frame < p.anim.frames, "pet broken") }
            expect(robot.position.x.isFinite && robot.frame < robot.anim.frames(robot.form) && (robot.form == .spark || [.idle, .move, .act].contains(robot.anim)), "robot broken \(robot.form) \(robot.anim)")
        }
    }

    static func main() {
        // He walks past: a shock, then dizzy, then back to normal; not again at once
        for scale in [0.35, 1, 1.8] as [CGFloat] { for species in [Species.corgi, .cat] {
            let w = World(scale: scale), pet = species == .cat ? w.cat : w.dog
            w.meet.pets = [pet]                 // the other one roams about
            pet.roams = false; w.cursor = CGPoint(x: 700, y: 130); w.dog.place(at: CGPoint(x: species == .cat ? 60 : 700, y: 100)); w.cat.place(at: CGPoint(x: species == .cat ? 700 : 60, y: 100))
            w.robot.place(at: CGPoint(x: 700 - 260 * scale, y: 100)); w.run(0.3); w.robot.run(to: CGPoint(x: 700 + 260 * scale, y: 100), speed: 260 * scale)
            var zapped = false, dizzy = false; w.run(9) { if pet.trick == .zapped { zapped = true }; if zapped, pet.trick == .dizzy { dizzy = true }; return false }
            expect(zapped && dizzy, "\(species) x\(scale) no shock"); expect(w.meet.shocks == 1, "\(species) x\(scale) \(w.meet.shocks) shocks from one pass"); expect(pet.trick != .zapped && pet.lift == 0, "still shaking")
        } }
        // Far apart, standing still, asleep or switched off: no shock
        let calm = World(); calm.dog.roams = false; calm.cursor = CGPoint(x: 700, y: 130); calm.dog.place(at: CGPoint(x: 700, y: 100)); calm.robot.place(at: CGPoint(x: 720, y: 100)); calm.robot.isInsulated = true; calm.run(3); expect(calm.meet.shocks == 0, "shock without power")
        let off = World(); off.meet.isOn = false; off.run(1200, rate: 20); expect(off.meet.shocks == 0 && off.meet.game == nil, "active although switched off")
        // Every game at every size begins, does its thing and ends with everybody free
        for scale in [0.35, 1, 1.8] as [CGFloat] { for game in Encounters.Game.allCases { for _ in 0..<6 {
            let w = World(scale: scale); w.robot.autoForms = false; w.run(1); w.meet.play(game); let label = "\(game) x\(scale)"
            expect(w.meet.game == game, "\(label) does not start")
            var time = 0.0, highest: CGFloat = 0, rode = false, forms = Set<RobotForm>(), loved = false
            w.run(45) { time += 1 / 60.0; highest = max(highest, w.dog.lift, w.cat.lift); forms.insert(w.robot.form); if w.meet.isRiding, w.robot.position == w.dog.position, w.robot.lift > 20 * scale { rode = true }; if w.dog.anim == .love || w.cat.anim == .love { loved = true }; return w.meet.game == nil }
            expect(w.meet.game == nil && time > 1.5, "\(label) lasted \(time)")
            if game == .levitate { expect(highest > 80 * scale && forms.contains(.mage), "\(label) did not fly \(highest)") }
            if game == .ride { expect(rode, "\(label) nobody rode") }
            if game == .pat { expect(loved, "\(label) no stroking") }
            if game == .concert { expect(forms.contains(.drums), "\(label) no drums") }
            if game == .pounce { expect(w.meet.shocks == 1 && w.cat.trick == .zapped, "\(label) cat got away") }
            w.meet.isOn = false; w.run(12)
            expect(!w.dog.inScene && !w.cat.inScene && !w.robot.inScene && !w.robot.isInsulated, "\(label) somebody stuck"); expect(w.dog.lift == 0 || w.dog.trick != nil || w.dog.anim == .run, "\(label) hangs in the air")
            // Zoomies swing 62 points past the start.
            for (n, p) in [("robot", w.robot.position), ("dog", w.dog.position), ("cat", w.cat.position)] { expect(screen.insetBy(dx: -40, dy: -40 - 62 * scale).contains(p), "\(label) \(n) off screen \(p)") }
        } } }
        // Interference: picking either one up, news, deleting text, removing a pet
        for game in Encounters.Game.allCases { for what in 0..<5 {
            let w = World(); w.meet.pets = [game == .pounce ? w.cat : w.dog]; w.run(1); w.meet.play(game); w.run(.random(in: 0.5...5)); guard w.meet.game != nil else { continue }
            let pet = game == .pounce ? w.cat : w.dog, zalo = RobotBrain.News(id: "z", app: "Zalo", count: 2)
            switch what {
            case 0: pet.pickUp(); w.run(0.5); pet.letGo()
            case 1: w.robot.pickUp(); w.run(0.5); w.robot.letGo()
            case 2: w.robot.update(unread: [zalo], fresh: [zalo])
            case 3: w.robot.shoot(at: CGPoint(x: 900, y: 700), big: false)
            default: w.meet.pets = []
            }
            var ended = false; w.run(1) { if w.meet.game == nil { ended = true }; return ended }
            expect(ended, "\(game) goes on after \(what)"); if what == 2 { w.run(12); expect(w.said.contains { $0.contains("Zalo") }, "news lost in \(game)") }
            w.meet.isOn = false; w.run(12); expect(!w.dog.inScene && !w.cat.inScene && !w.robot.inScene, "\(game) stuck after \(what)")
        } }
        // An hour together, with the pets' own games as well
        let w = World(); var played: [String: Int] = [:], last: Encounters.Game?, busy = 0.0
        w.run(3600, rate: 30, duoToo: true) { if w.meet.game != last { last = w.meet.game; if let g = last { played["\(g)", default: 0] += 1 } }; if last != nil { busy += 1 / 30.0 }; expect(!(w.duo.game != nil && last != nil && w.dog.inScene && w.meet.game == .ride && w.duo.phase == .fight), "two scenes at once"); return false }
        print("an hour together: \(played.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")), \(w.meet.shocks) shocks, \(Int(busy / 36))% of the time in scenes")
        expect(played.count >= 5, "few games"); expect((4...150).contains(w.meet.shocks), "\(w.meet.shocks) shocks in an hour")
        // Bugs: the pets comment
        let g = World(); g.robot.onFoe = { _ in g.meet.bugAppeared() }; g.robot.onWin = { g.meet.bugBeaten() }; g.run(1); g.robot.releaseFoe(); g.run(60); expect(g.robot.foe == nil && g.said.contains { $0.hasPrefix("P:") }, "pets ignore the bug")
        print(failures == 0 ? "ALL OK" : "\(failures) FAILURES"); exit(failures == 0 ? 0 : 1)
    }
}

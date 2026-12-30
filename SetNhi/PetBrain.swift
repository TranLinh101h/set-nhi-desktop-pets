import Foundation

enum Trick: String, CaseIterable {
    case twerk, dance, howl, moonwalk, zoomies
    case tailChase, balloon, playDead, scoot, sneeze
    case fart, roll, tumble, eat, sleep
    // Reactions, not offered in the control panel.
    case pawL, pawR, love, dizzy, poke, thrown, act
    // Everyday life, chosen by PetMind.
    case stretch, yawn, groom, lounge, dig, beg, sulk, leap, fall, stare, lag
    // Touched by someone full of electricity.
    case zapped

    static let menu: [Trick] = [.dance, .twerk, .howl, .moonwalk, .zoomies,
                                .tailChase, .balloon, .playDead, .scoot, .sneeze,
                                .fart, .roll, .tumble, .eat, .sleep]
    /// What the corgi may do on its own when bored.
    static let auto: [Trick] = menu.filter { $0 != .sleep }

    var title: String {
        switch self {
        case .twerk: return "Lắc mông"
        case .dance: return "Quẩy"
        case .howl: return "Karaoke"
        case .moonwalk: return "Moonwalk"
        case .zoomies: return "Chạy loạn"
        case .tailChase: return "Đuổi đuôi"
        case .balloon: return "Bơm hơi"
        case .playDead: return "Giả chết"
        case .scoot: return "Lết mông"
        case .sneeze: return "Hắt xì"
        case .fart: return "Xì hơi"
        case .roll: return "Ăn vạ"
        case .tumble: return "Lộn nhào"
        case .eat: return "Cho ăn"
        case .sleep: return "Đi ngủ"
        case .pawL, .pawR, .love, .dizzy, .poke, .thrown, .act: return ""
        case .stretch, .yawn, .groom, .lounge, .dig, .beg, .sulk, .leap, .fall, .stare, .lag, .zapped: return ""
        }
    }

    /// Sheet, view row and still frame that represent the trick in the control panel.
    var preview: (anim: Anim, row: Int, still: Int) {
        switch self {
        case .twerk: return (.twerk, 0, 2)
        case .dance: return (.dance, 0, 4)
        case .howl: return (.howl, 0, 5)
        case .moonwalk: return (.walk, 4, 2)
        case .zoomies: return (.run, 2, 0)
        case .tailChase: return (.run, 6, 0)
        case .balloon: return (.balloon, 0, 9)
        case .playDead: return (.dead, 0, 10)
        case .scoot: return (.scoot, 0, 2)
        case .sneeze: return (.sneeze, 0, 8)
        case .fart, .poke, .zapped: return (.shock, 0, 4)
        case .roll: return (.roll, 0, 7)
        case .tumble, .thrown: return (.tumble, 0, 5)
        case .eat: return (.eat, 0, 2)
        case .sleep: return (.sleep, 2, 0)
        case .pawL: return (.pawL, 0, 2)
        case .pawR: return (.pawR, 0, 2)
        case .love, .act: return (.love, 0, 2)
        case .dizzy: return (.dizzy, 0, 2)
        case .stretch: return (.stretch, 0, 4)
        case .yawn: return (.yawn, 0, 5)
        case .groom: return (.groom, 0, 2)
        case .lounge, .sulk: return (.lounge, 0, 2)
        case .dig: return (.dig, 0, 2)
        case .beg: return (.beg, 0, 2)
        case .leap, .fall: return (.held, 0, 2)
        case .stare: return (.sit, 6, 0)
        case .lag: return (.walk, 2, 3)
        }
    }

    /// Quiet pastimes that anything more interesting may interrupt.
    var isCalm: Bool { [.groom, .lounge, .dig, .beg, .yawn, .stretch, .stare].contains(self) }
}

/// Something drawn with the corgi: a file in its mouth or a keyboard under its paws.
struct Prop { var kind: FXKind; var position: CGPoint; var size: CGFloat; var angle: CGFloat; var behind: Bool }

/// Movement and behaviour of one pet, corgi or cat. No AppKit here: feed it the cursor, read back what to draw.
final class PetBrain {
    // Output
    private(set) var position: CGPoint          // feet, in global screen points (y up)
    private(set) var lift: CGFloat = 0          // height above the ground
    /// Vertical stretch around the feet, 1 = none. Breathes while it watches the cursor.
    var squash: CGFloat { anim == .look ? elastic * (1 + 0.007 * sin(CGFloat(now) * 2.3)) : elastic }
    private(set) var turn: CGFloat = 1          // width multiplier while it spins into its other form
    private(set) var lean: CGFloat = 0          // radians, counter-clockwise
    private(set) var anim: Anim = .idle
    private(set) var frame = 0
    private(set) var direction = 0              // 0...15, 0 = towards the viewer, 4 = screen-right
    private(set) var trickMirrored = false
    private(set) var isMoving = false
    private(set) var trick: Trick? {
        // Whatever interrupts a leap ends it.
        didSet { if oldValue == .leap, trick != .leap { leap = nil; isDodging = false } }
    }
    private(set) var isCarrying = false         // following a file drag
    private(set) var isHeld = false             // picked up with the mouse
    let fx = FX()

    /// A scene with somebody else is running; its director decides what happens.
    private(set) var inScene = false {
        didSet {
            guard oldValue, !inScene else { return }
            sceneLift = nil
            curtain = nil
            hearts = nil
            push = .zero
            undress()
        }
    }
    /// The superhero form only exists within a scene.
    private(set) var isHero = false
    private var morph: (toHero: Bool, time: Double)?
    /// Grows with every flash, so that its window can draw a ring for each.
    private(set) var flashes = 0
    var hearts: Hearts?
    /// Everything below this height is hidden, as if it stood behind a window.
    var curtain: CGFloat?
    /// Silent and out of the way: the user concentrates or watches something in full screen.
    var isQuiet = false { didSet { if isQuiet != oldValue { calmDown() } } }
    /// Where the other pet stands, to walk around it.
    var neighbours: [CGPoint] = []
    /// Sitting down and lying down are drawn out; their sheets are too big for the large sizes.
    var isSmooth = true
    let lines: Lines
    let mind: PetMind
    /// Carried in the mouth instead of a dragged file, e.g. the ball.
    var mouthful: FXKind?

    // Settings
    var scale: CGFloat = 1
    var autoTricks = true
    /// Free: strolls around `areas` by itself. Otherwise it chases the cursor.
    var roams = true { didSet { if roams != oldValue { goal = nil; if isMoving { halt() } } } }
    var areas: [CGRect] = []                    // usable parts of the screens
    var screens: [CGRect] = []                  // what they are parts of
    /// Where the user types. `areas` already leaves them out; see keepClear.
    var fields: [Field] = []
    /// Jumping off a text field, shown faintly on the way.
    private(set) var isDodging = false
    var ledges: [Ledge] = [] { didSet { followLedge(from: oldValue) } }
    private(set) var perch: Int?                // id of the window it sits on
    var onSay: (String) -> Void = { _ in }
    var onHush: () -> Void = {}                 // take the speech bubble away

    private var velocity = CGVector.zero
    private var clock = 0.0                     // time inside the current animation, in frames
    private var holds = false                   // plays the animation once and stops at its end
    private var still: Int?                     // the only picture shown, as in a photograph
    private var passage: (then: Anim, reversed: Bool, rate: Double)?    // between standing, sitting and lying
    private var gaze = CGPoint.zero             // where the head points, in degrees
    private var looksLeft = false
    private var blinkAt = 3.0
    private var flickAt = 5.0
    private var push = CGVector.zero
    private var stride = 0                      // left or right half of a walking step
    private var nextDream = 0.0
    private var turnClock = 0.0
    private var restTime = 0.0
    private var nextTrick = Double.random(in: 8...16)
    private var lastAuto: Trick?
    private var nextSnore = 0.0
    private var peakSpeed: CGFloat = 0
    private var windUp = 0.0
    private var dustClock = 0.0
    private var clickTimes: [Double] = []
    private var now = 0.0
    private var elastic: CGFloat = 1
    private var squashVelocity: CGFloat = 0
    private var leanVelocity: CGFloat = 0
    private var fallSpeed: CGFloat = 0

    // Roaming
    private var goal: CGPoint?
    private var onArrival: Arrival?
    private var gait = Gait.normal
    private var bend: CGFloat = 0               // how far the path swings out, in radians
    private var pauseAt: CGFloat?               // stops to look around when this close to the goal
    private var unfinished: (goal: CGPoint, speed: CGFloat, gait: Gait, then: Arrival?)?
    private var trickLength = 0.0
    // An errand of several steps. An interruption does not end it, unless it takes too long.
    private var plan: [Step] = []
    private var planUntil = 0.0
    private var current: Step?
    private var leap: (from: CGPoint, to: CGPoint, height: CGFloat, length: Double, then: Arrival?)?
    private var fallTo: CGFloat = 0
    private var goalGap: CGFloat = 0            // stop this far from the goal
    private var topSpeed: CGFloat = 2_000
    private var nextWalk = Double.random(in: 2...4)
    private var napUntil = 0.0

    // Held by the mouse
    private var grip = CGVector.zero            // from the cursor to the scruff, shrinks to zero
    private var handVelocity = CGVector.zero

    // Current trick
    private var trickTime = 0.0
    private var trickOrigin = CGPoint.zero
    private var trickCursor = CGPoint.zero
    private var trickPhase = 0                  // one-shot steps already done
    private var fxClock = 0.0
    private var popLift: CGFloat = 0

    // Reactions to the machine
    private var pending: (event: Happening, until: Double)?
    private var lastSaid: [String: Double] = [:]
    private var typingUntil = -10.0
    private var typingSince = 0.0
    private var keyCount = 0
    private var dodges: [Double] = []
    private var sleepsAgain: Double?             // until when, after jumping aside in its sleep
    private var isTakingSeat = false
    private var leftPawNext = true
    private var isSniffing = false
    private var hasFile = false                 // reached the cursor and took the file

    // Cursor watching
    private var cursor = CGPoint.zero
    private var cursorMovedAt = -10.0
    private var strokeDirection: CGFloat = 0
    private var strokeLength: CGFloat = 0
    private var strokes: [Double] = []

    private var stopRadius: CGFloat { 62 * scale }
    private var startRadius: CGFloat { 100 * scale }
    enum Gait { case normal, crawl }
    private enum Arrival { case sleep, lounge, jump(Int), beg }
    private enum Step {
        case go(CGPoint, speed: CGFloat, gait: Gait)
        case pass(Trick, String, Double)
        case say([String])
        case wonder, treasure, bury, unearth
    }
    /// Nothing going on that must not be interrupted.
    private var isFree: Bool { trick == nil || trick == .pawL || trick == .pawR || trick!.isCalm }

    private var follows: Bool { !roams || isCarrying }
    private var side: CGFloat { trickMirrored ? -1 : 1 }
    private var head: CGPoint { CGPoint(x: position.x, y: position.y + lift + 62 * scale) }

    /// True while something moves smoothly; otherwise a slow tick is enough.
    var isLively: Bool {
        isMoving || passage != nil || (trick != nil && trick != .lounge && trick != .sulk) || isCarrying || isHeld || inScene || now < typingUntil || lift > 0 || !fx.particles.isEmpty || now - cursorMovedAt < 0.4
            || abs(elastic - 1) > 0.004 || abs(squashVelocity) > 0.05 || abs(lean) > 0.003 || abs(leanVelocity) > 0.03
    }

    init(position: CGPoint, species: Species = .corgi) {
        lines = species == .cat ? .cat : .corgi
        mind = PetMind(species: species)
        self.position = position
        cursor = position
    }

    /// Puts the pet somewhere without walking there.
    func place(at point: CGPoint) { position = point; perch = nil }

    // MARK: Input

    func click(left: Bool) {
        guard !isCarrying, !isHeld, !inScene else { return }
        // A free corgi only cares about clicks close by.
        if roams, hypot(cursor.x - position.x, cursor.y - position.y) > 200 * scale { return }
        clickTimes = clickTimes.filter { now - $0 < 1.6 } + [now]
        if clickTimes.count >= 7 {
            clickTimes.removeAll()
            say(lines.spamClick)
            perform(Bool.random() ? .playDead : .poke, silent: true)
            return
        }
        guard !isMoving else { return }
        if isFree, hypot(cursor.x - position.x, cursor.y - position.y - 34 * scale) < 38 * scale {
            say(lines.poke)
            perform(.poke, silent: true)
            return
        }
        guard isFree, perch == nil else { return }
        restTime = 0
        if direction > 4 && direction < 12 { direction = direction <= 8 ? 2 : 14 }
        start(left ? .pawL : .pawR)
        if Int.random(in: 0..<14) == 0 { say(lines.click) }
    }

    func greet(hour: Int) {
        say(hour < 5 ? lines.night : hour < 11 ? lines.morning : hour < 14 ? lines.noon : hour < 22 ? lines.hello : lines.night)
        kick(3)
        burst(.sparkle, count: 5, speed: 90, size: 16)
    }

    func perform(_ next: Trick, silent: Bool = false) {
        isMoving = false
        velocity = .zero
        goal = nil
        if perch != nil, next != .poke, next != .sleep { perch = nil }
        inScene = false
        mind.think(next.title.isEmpty ? mind.thought : "Đang diễn trò: \(next.title)")
        if next == .sleep {
            endTrick()
            restTime = 1_000
            napUntil = .infinity
            return
        }
        restTime = 5
        trickMirrored = direction == 0 || direction == 8 ? Bool.random() : direction > 8
        start(next)
        if Trick.auto.contains(next) { mind.performed(next.rawValue) }
        if !silent, let lines = lines.trick[next] { say(lines) }
    }

    /// From the control panel: an errand right now.
    func run(_ errand: Errand) {
        guard roams, !isHeld, !isCarrying, let home else { return }
        if inScene { inScene = false }
        if trick != nil { endTrick() }
        halt()
        unfinished = nil
        plan = []
        nextWalk = 0.2
        carryOut(errand, home: home)
    }

    // MARK: Picking up

    /// Whether a point is on the corgi, for the mouse.
    func isTouching(_ point: CGPoint) -> Bool {
        let x = (point.x - position.x) / max(46 * scale, 20), y = (point.y - position.y - lift - 36 * scale) / max(44 * scale, 20)
        return x * x + y * y < 1
    }

    /// Clicked on directly (without dragging).
    func poke() {
        guard !isHeld, !isCarrying, trick != .leap, trick != .fall else { return }
        if trick == .sulk { say(lines.sulk); kick(-2); return }
        if anim == .sleep { say(lines.wake) } else { say(lines.poke) }
        perform(.poke, silent: true)
    }

    func pickUp() {
        guard !isHeld, !isCarrying else { return }
        // Taken out of the way; remember not to come back here for a while.
        if !inScene { mind.wasTaken(from: position) }
        endTrick()
        halt()
        perch = nil
        leap = nil
        isDodging = false
        sleepsAgain = nil
        unfinished = nil
        dropPlan()
        inScene = false
        isHeld = true
        mind.think("Đang bị xách đi")
        restTime = 0
        fallSpeed = 0
        handVelocity = .zero
        grip = CGVector(dx: position.x - cursor.x, dy: position.y + lift + Self.scruff * scale - cursor.y)
        lift = 0
        play(.held)
        kick(5)
        talk(lines.held, "held", every: 5)
    }

    func letGo() {
        guard isHeld else { return }
        isHeld = false
        restTime = 0
        nextWalk = .random(in: 10...18)         // stay for a while where it was put
        let speed = hypot(handVelocity.dx, handVelocity.dy)
        if speed > 1_300 {
            let limit = min(1, 2_600 / speed)
            trickMirrored = handVelocity.dx < 0
            start(.thrown)
            velocity = CGVector(dx: handVelocity.dx * limit, dy: handVelocity.dy * limit)
            say(lines.thrown)
            sulksAfterThrow = mind.wasThrown()
            mind.think("Đang bay")
            return
        }
        mind.wasPut(at: CGPoint(x: position.x, y: position.y - 24 * scale))
        mind.think("Ngắm chỗ mới")
        // Dangling feet are a little above the ground.
        lift = 24 * scale
        position.y -= lift
        play(.idle)
        talk(lines.putDown, "putDown", every: 8)
    }

    /// Height of the point where the cursor holds the corgi.
    private static let scruff: CGFloat = 84

    private func hang(dt: Double, from before: CGPoint) {
        let step = CGFloat(dt)
        if step > 0 {
            let blend = CGFloat(1 - exp(-dt * 18))
            handVelocity.dx += ((cursor.x - before.x) / step - handVelocity.dx) * blend
            handVelocity.dy += ((cursor.y - before.y) / step - handVelocity.dy) * blend
        }
        let fade = CGFloat(exp(-dt * 14))
        grip.dx *= fade
        grip.dy *= fade
        // The scruff stays at the cursor while the body swings below it.
        let length = Self.scruff * scale
        position = CGPoint(x: cursor.x + grip.dx + sin(lean) * length, y: cursor.y + grip.dy - cos(lean) * length)
    }

    // MARK: Roaming

    private func usable(_ area: CGRect) -> CGRect {
        Clearing.feet(in: area, scale: scale)
    }

    private var home: CGRect? {
        areas.map(usable).min { Self.gap($0, position) < Self.gap($1, position) }
    }

    /// For tricks that move it without a goal.
    private func stayInside() {
        guard perch == nil, let home else { return }
        position.x = min(max(position.x, home.minX), home.maxX)
    }

    private static func gap(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
    }

    /// Counts down to the next decision.
    private func decide(dt: Double) {
        guard roams, !isCarrying, let home else { return }
        if perch == nil, Self.gap(home, position) > 1 {
            // Off the screen, e.g. after a display was unplugged: come back first.
            nextWalk = min(nextWalk, 1) - dt
            if nextWalk <= 0 { nextWalk = 3; set(goal: spot(in: home), speed: 700 * max(scale, 0.7)) }
            return
        }
        nextWalk -= dt
        guard nextWalk <= 0 else { return }
        if isQuiet { return keepStill(home) }
        if let left = unfinished {
            // Looked around long enough, walk on.
            unfinished = nil
            set(goal: left.goal, speed: left.speed, gait: left.gait, then: left.then)
            return
        }
        if carryOn() { return }
        nextWalk = .random(in: 1.5...5)
        if let perch, let ledge = ledges.first(where: { $0.id == perch }) { return liveOn(ledge, home: home) }
        carryOut(mind.choose(mayPlayTricks: autoTricks, hasLedges: !reachableLedges.isEmpty), home: home)
    }

    private func carryOut(_ errand: Errand, home: CGRect) {
        let unit = max(scale, 0.7), slow = max(scale, 0.5)
        let tired = mind.needs.energy < 0.35
        switch errand {
        case .stroll:
            mind.think(tired ? "Lững thững vì mệt" : "Đang đi dạo")
            set(goal: spot(in: home, within: max(480 * scale, 300)), speed: .random(in: tired ? 60...85 : 90...160) * slow, wanders: true)
        case .sprint:
            mind.think("Đang chạy cho đã chân")
            let area = areas.count > 1 && Int.random(in: 0..<4) == 0 ? usable(areas.randomElement()!) : home
            set(goal: spot(in: area), speed: .random(in: 480...820) * unit, wanders: true)
        case .sniff:
            mind.think(mind.species == .cat ? "Đang rình cái gì đó" : "Đang lần theo mùi lạ")
            set(goal: spot(in: home, within: max(360 * scale, 240)), speed: .random(in: 55...80) * slow, gait: .crawl, wanders: true)
        case .patrol:
            mind.think("Đi tuần quanh màn hình")
            let x = position.x < home.midX ? home.maxX : home.minX
            set(goal: CGPoint(x: x, y: home.minY + .random(in: 0...20)), speed: 230 * unit)
        case .perch:
            guard let ledge = reachableLedges.randomElement() else { return }
            mind.think("Muốn leo lên cửa sổ")
            let x = min(max(position.x, ledge.from + 50 * scale), ledge.to - 50 * scale)
            let below = CGPoint(x: min(max(x, home.minX), home.maxX), y: max(home.minY, ledge.y - .random(in: 90...190) * scale))
            set(goal: below, speed: 260 * unit, then: .jump(ledge.id))
        case .goHome:
            guard let favorite = mind.favorite, Self.gap(home, favorite) < 1 else { return }
            mind.think("Về chỗ quen")
            set(goal: favorite, speed: .random(in: 110...170) * slow, then: .lounge, wanders: true)
        case .nap:
            mind.think("Tìm chỗ ngủ")
            var bed = CGPoint(x: position.x < home.midX ? home.minX : home.maxX, y: home.minY)
            if let favorite = mind.favorite, Self.gap(home, favorite) < 1, mind.rate(favorite, cursor: activeCursor, reach: 180 * unit) > -0.4 { bed = favorite }
            set(goal: bed, speed: .random(in: 80...120) * slow, then: .sleep)
        case .yawn: pass(.yawn, "Buồn ngủ quá")
        case .lounge: pass(.lounge, "Nằm chơi", for: .random(in: 7...18))
        case .groom: pass(.groom, mind.species == .cat ? "Liếm lông cho đẹp" : "Ngứa tai quá", for: .random(in: 2.5...5))
        case .dig: pass(.dig, mind.species == .cat ? "Đang nhồi bột" : "Đang đào kho báu", for: .random(in: 2.5...4.5))
        case .beg:
            mind.think("Đói bụng, đang xin ăn")
            say(lines.hungry)
            pass(.beg, mind.thought, for: 5)
        case .snack:
            // Nobody feeds it, so it looks after itself.
            findsSnack = true
            pass(.dig, "Tự đi kiếm đồ ăn", for: 3)
        case .trick:
            // Whatever went down well is shown more often.
            let options = Trick.auto.filter { $0 != lastAuto && $0 != .eat && $0 != .zoomies }.map(\.rawValue)
            let next = mind.pickTrick(from: options).flatMap(Trick.init) ?? .dance
            lastAuto = next
            perform(next)
        case .zoomies: perform(.zoomies)
        case .chat:
            say(mind.needs.food < 0.3 ? lines.hungry : mind.needs.fun < 0.3 ? lines.bored : mind.needs.energy < 0.3 ? lines.sleepy : lines.idle)
            kick(2)
        case .stare: pass(.stare, "Nhìn chằm chằm vào góc trống")
        case .lag: pass(.lag, "Đang tải...")
        case .investigate:
            mind.think("Có gì đó lạ lạ")
            let there = spot(in: home, within: max(620 * scale, 420))
            begin([.wonder, .go(there, speed: 210 * unit, gait: .normal), .go(CGPoint(x: there.x + (there.x > home.midX ? -46 : 46) * scale, y: there.y), speed: 60 * slow, gait: .crawl),
                   .say(lines.curious), .pass(.dig, "Đào thử coi", 1.8), .treasure])
        case .visit:
            mind.think("Qua chỗ sếp chơi")
            let side: CGFloat = cursor.x > home.midX ? -1 : 1
            let beside = CGPoint(x: min(max(cursor.x + side * 130 * unit, home.minX), home.maxX), y: min(max(cursor.y - 70 * unit, home.minY), home.maxY))
            begin([.go(beside, speed: 170 * unit, gait: .normal), .say(lines.visit), .pass(.beg, "Chờ sếp vuốt", 3.5), .pass(.lounge, "Nằm cạnh sếp", .random(in: 8...16))])
        case .bury:
            mind.think("Giấu cục xương cho mai")
            mouthful = .bone
            let corner = CGPoint(x: .random(in: 0...1) < 0.5 ? home.minX + .random(in: 0...90) * scale : home.maxX - .random(in: 0...90) * scale, y: home.minY + .random(in: 0...60) * scale)
            begin([.go(corner, speed: 190 * unit, gait: .normal), .wonder, .bury])
        case .digUp:
            guard let stash = mind.stash else { return }
            mind.think("Nhớ ra chỗ giấu xương")
            let there = CGPoint(x: min(max(stash.point.x, home.minX), home.maxX), y: min(max(stash.point.y, home.minY), home.maxY))
            begin([.say(lines.remembers), .go(there, speed: 260 * unit, gait: .normal), .pass(.dig, "Đào chỗ cũ", 2.4), .unearth])
        }
    }

    /// The user is back at the computer.
    func greetReturn(after seconds: Double) {
        guard canGreet, !inScene, let home else { return }
        if trick != nil { endTrick() }
        halt()
        unfinished = nil
        restTime = 0
        mind.think("Sếp về rồi!")
        let unit = max(scale, 0.7), side: CGFloat = position.x < cursor.x ? -1 : 1
        let beside = CGPoint(x: min(max(cursor.x + side * 110 * unit, home.minX), home.maxX), y: min(max(cursor.y - 60 * unit, home.minY), home.maxY))
        begin([.say(seconds > 3_600 ? lines.missed : lines.wokeUp), .go(beside, speed: (mind.traits.clingy > 0.5 ? 620 : 260) * unit, gait: .normal), .pass(mind.species == .cat ? .groom : .beg, "Mừng sếp về", 3)])
    }

    /// Hurries to the cursor.
    func come(running: Bool, _ words: [String], then next: Trick) {
        guard canGreet, !inScene, let home else { return }
        if trick != nil { endTrick() }
        halt()
        unfinished = nil
        restTime = 0
        mind.think("Chạy tới chỗ sếp")
        let unit = max(scale, 0.7), side: CGFloat = position.x < cursor.x ? -1 : 1
        let beside = CGPoint(x: min(max(cursor.x + side * 80 * unit, home.minX), home.maxX), y: min(max(cursor.y - 50 * unit, home.minY), home.maxY))
        begin((words.isEmpty ? [] : [.say(words)]) + [.go(beside, speed: (running ? 760 : 260) * unit, gait: .normal), .pass(next, "Tìm thấy con trỏ rồi", 2)])
    }

    /// Caught in the act: a start, and then the most innocent face.
    func lookInnocent() {
        if trick != nil { endTrick() }
        halt()
        dropPlan()
        restTime = 0
        kick(-6)
        burst(.drop, count: 4, speed: 120, size: 13, gravity: 320)
        begin([.pass(.poke, "Bị bắt quả tang", 0.8), .pass(.groom, "Giả bộ chải lông", 3)])
    }

    // MARK: Errands of several steps

    private func begin(_ steps: [Step]) {
        plan = steps
        planUntil = now + 75
        current = nil
        nextWalk = 0.1
    }

    private func dropPlan() {
        plan = []
        current = nil
        if mouthful == .bone { mouthful = nil }
    }

    /// Next step of the plan. False when there is none.
    private func carryOn() -> Bool {
        if case .go(let point, let speed, let gait)? = current, perch == nil, hypot(point.x - position.x, point.y - position.y) > 60 * scale, now < planUntil {
            // Somebody got in the way before it was there.
            current = nil
            set(goal: point, speed: speed, gait: gait)
            return true
        }
        guard !plan.isEmpty, perch == nil, now < planUntil, mind.needs.energy > 0.08 else { dropPlan(); return false }
        let step = plan.removeFirst()
        current = step
        nextWalk = .random(in: 0.15...0.5)
        switch step {
        case .go(let point, let speed, let gait): set(goal: point, speed: speed, gait: gait)
        case .pass(let trick, let thought, let seconds): pass(trick, thought, for: seconds)
        case .say(let lines): say(lines); kick(2)
        case .wonder: wonder()
        case .treasure:
            if Int.random(in: 0..<3) == 0 { perform(.sneeze) } else {
                burst(.star, count: 5, speed: 110, size: 17)
                kick(4)
                say(lines.found)
                mind.hadFun(0.05)
            }
        case .bury:
            mouthful = nil
            pass(.dig, "Đang chôn xương", for: 2.2)
            buries = true
        case .unearth:
            let isThere = Int.random(in: 0..<6) != 0
            mind.stash = nil
            if isThere { start(.eat); say(lines.unearthed) } else { say(lines.stolen); pass(.sulk, "Ai lấy xương của em?"); trickTime = 13 }
        }
        return true
    }

    // MARK: Quiet times

    private func calmDown() {
        guard isQuiet else { nextWalk = .random(in: 0.5...2); return }
        onHush()
        dropPlan()
        unfinished = nil
        pending = nil
        nextWalk = 0.3
        if isMoving, !inScene, !isCarrying { halt() }
    }

    /// Off to a corner, and there it stays.
    private func keepStill(_ home: CGRect) {
        mind.think("Nằm im cho sếp tập trung")
        let corner = CGPoint(x: position.x < home.midX ? home.minX : home.maxX, y: home.minY)
        if perch == nil, hypot(corner.x - position.x, corner.y - position.y) > 70 * scale {
            nextWalk = 0.2
            return set(goal: corner, speed: 150 * max(scale, 0.7), then: .lounge)
        }
        nextWalk = 0.4
        pass(.lounge, mind.thought, for: .random(in: 40...80))
    }

    /// Life on top of a window.
    private func liveOn(_ ledge: Ledge, home: CGRect) {
        switch Int.random(in: 0..<13) {
        case 0..<3:
            mind.think("Đi trên mép cửa sổ")
            let edge = 44 * scale
            set(goal: CGPoint(x: .random(in: ledge.from + edge...max(ledge.from + edge, ledge.to - edge)), y: ledge.y), speed: .random(in: 60...110) * max(scale, 0.5))
        case 3..<5: pass(.lounge, "Nằm trên cao ngắm cảnh", for: .random(in: 8...16))
        case 5: pass(.groom, "Chải chuốt trên cao", for: 3)
        case 6:
            say(lines.perched)
            kick(2)
        case 7 where mind.needs.energy < 0.5:
            restTime = 46
            napUntil = now + .random(in: 15...30)
            mind.think("Ngủ trên cửa sổ")
        default: jumpDown(home: home)
        }
    }

    private func jumpDown(home: CGRect) {
        mind.think("Nhảy xuống")
        let side: CGFloat = Bool.random() ? 1 : -1
        let to = CGPoint(x: min(max(position.x + side * .random(in: 60...150) * scale, home.minX), home.maxX),
                         y: max(home.minY, position.y - .random(in: 110...260) * scale))
        hop(to: to, height: 34 * scale)
    }

    /// Windows high enough to sit on with room for the pet above, and not too narrow.
    private var reachableLedges: [Ledge] {
        guard let home else { return [] }
        return ledges.filter { $0.y < home.maxY && $0.y > home.minY + 60 * scale && $0.to - $0.from > 120 * scale && $0.to > home.minX && $0.from < home.maxX }
    }

    /// Keeps a perched pet on its window when the window moves, and drops it when the window is gone.
    private func followLedge(from old: [Ledge]) {
        guard let perch, trick != .leap, !isHeld else { return }
        guard let ledge = ledges.first(where: { $0.id == perch }) else { return drop() }
        if let before = old.first(where: { $0.id == perch }) {
            let dx = ledge.windowX - before.windowX, dy = ledge.y - before.y
            position.x += dx
            if let g = goal { goal = CGPoint(x: g.x + dx, y: ledge.y) }
            if hypot(dx, dy) > 1 {
                velocity = .zero
                leanVelocity += min(max(dx / (60 * scale), -1), 1) * 2.2
                // Pulled away too fast to hold on.
                if hypot(dx, dy) > 260 * scale { return drop() }
                if hypot(dx, dy) > 12 * scale { talk(lines.ride, "ride", every: 12) }
            }
        }
        position.y = ledge.y
        if position.x < ledge.from - 10 * scale || position.x > ledge.to + 10 * scale {
            // Another window covers this part now.
            if inScene { return }
            if let home { jumpDown(home: home) } else { drop() }
        }
    }

    private func drop() {
        guard !inScene else { perch = nil; return }
        if trick != nil { endTrick() }
        halt()
        perch = nil
        unfinished = nil
        restTime = 0
        let floor = home?.minY ?? position.y - 300
        fallTo = min(position.y, floor + .random(in: 0...50) * scale)
        fallSpeed = 0
        start(.fall)
        say(lines.falling)
        mind.think("Té rồi!")
    }

    private func keepFalling(dt: Double) {
        fallSpeed += 2_300 * scale * CGFloat(dt)
        position.y -= fallSpeed * CGFloat(dt)
        guard position.y <= fallTo else { return }
        position.y = fallTo
        dust(count: 6)
        let hard = fallSpeed > 500 * scale
        fallSpeed = 0
        kick(hard ? -9 : -5)
        if mind.species == .cat || !hard {
            // Cats land on their feet.
            endTrick()
            say(mind.species == .cat ? lines.landed : lines.putDown)
        } else {
            start(.dizzy)
        }
        nextWalk = .random(in: 2...4)
    }

    /// Jumps in an arc.
    private func hop(to point: CGPoint, height: CGFloat, within limit: Double = .infinity, then: Arrival? = nil) {
        let d = hypot(point.x - position.x, point.y - position.y)
        if trick != nil { endTrick() }
        halt()
        perch = nil
        leap = (position, point, height, min(limit, 0.34 + Double(d / scale) / 900), then)
        direction = Self.direction(dx: point.x - position.x, dy: (point.y - position.y) * 0.4)
        kick(-5)
        start(.leap)
    }

    private func flyOn() {
        guard let leap else { return endTrick() }
        let p = CGFloat(min(trickTime / leap.length, 1))
        position = CGPoint(x: leap.from.x + (leap.to.x - leap.from.x) * p, y: leap.from.y + (leap.to.y - leap.from.y) * p)
        lift = leap.height * 4 * p * (1 - p)
        guard p >= 1 else { return }
        self.leap = nil
        isDodging = false
        lift = 0
        endTrick()
        kick(-7)
        dust(count: 4)
        if let until = sleepsAgain { sleepsAgain = nil; restTime = until == .infinity ? 1_000 : 45.5; napUntil = max(until, now + .random(in: 20...40)) }
        nextWalk = .random(in: 1.5...3)
        if case .jump(let id)? = leap.then, let ledge = ledges.first(where: { $0.id == id }), abs(ledge.y - position.y) < 40 * scale {
            perch = id
            position.y = ledge.y
            restTime = 0
            nextWalk = .random(in: 3...6)
            mind.think("Ngồi trên cửa sổ")
            talk(lines.perched, "perched", every: 40)
            mind.hadFun(0.05)
        }
    }

    /// The best of a few random places: not where the user works, not where it was carried away from.
    private func spot(in area: CGRect, within reach: CGFloat = .infinity) -> CGPoint {
        var best = position, bestScore = -CGFloat.infinity
        for _ in 0..<7 {
            let y = Bool.random() ? area.minY + .random(in: 0...min(70, area.height)) : .random(in: area.minY...area.maxY)
            var p = CGPoint(x: .random(in: area.minX...area.maxX), y: y)
            let d = hypot(p.x - position.x, p.y - position.y)
            if d > reach { p = CGPoint(x: position.x + (p.x - position.x) * reach / d, y: position.y + (p.y - position.y) * reach / d) }
            var score = mind.rate(p, cursor: activeCursor, reach: 180 * max(scale, 0.7)) + .random(in: 0...0.6)
            if !fields.isEmpty { score += 1.6 * Clearing.calm(at: p, fields: fields, scale: scale) }
            if score > bestScore { best = p; bestScore = score }
        }
        return best
    }

    /// The cursor, while the user is actually using it.
    private var activeCursor: CGPoint? { now - cursorMovedAt < 6 ? cursor : nil }

    private func set(goal point: CGPoint, speed: CGFloat, gait next: Gait = .normal, then: Arrival? = nil, wanders: Bool = false) {
        goal = point
        goalGap = 0
        topSpeed = speed
        gait = next
        onArrival = then
        // The mood shows in how it walks.
        if speed < 300 * max(scale, 0.7) { topSpeed = speed * CGFloat(mind.pace) }
        let d = hypot(point.x - position.x, point.y - position.y)
        bend = wanders ? .random(in: -0.85...0.85) : 0
        pauseAt = wanders && speed < 300 * max(scale, 0.7) && d > 160 * scale && Int.random(in: 0..<5) < 2 ? d * .random(in: 0.35...0.6) : nil
    }

    /// Spends some time on a quiet activity.
    private func pass(_ next: Trick, _ thought: String, for seconds: Double = 0) {
        mind.think(thought)
        trickMirrored = direction == 0 || direction == 8 ? Bool.random() : direction > 8
        start(next)
        trickLength = seconds
    }

    private func arrive() {
        guard let then = onArrival else { return }
        onArrival = nil
        switch then {
        case .sleep:
            pass(.yawn, "Sắp ngủ")
            sleepsNext = true
        case .lounge: pass(.lounge, "Nằm ở chỗ quen", for: .random(in: 9...20))
        case .beg: pass(.beg, "Đang xin ăn", for: 5)
        case .jump(let id):
            guard let ledge = ledges.first(where: { $0.id == id }), ledge.to - ledge.from > 90 * scale else { return }
            let x = min(max(position.x, ledge.from + 44 * scale), ledge.to - 44 * scale)
            hop(to: CGPoint(x: x, y: ledge.y), height: 46 * scale, then: .jump(id))
        }
    }

    private var sleepsNext = false
    private var findsSnack = false
    private var buries = false
    private var sulksAfterThrow = false
    private var sulksNext = false

    private func halt() {
        isMoving = false
        goal = nil
        onArrival = nil
        pauseAt = nil
        velocity = .zero
        windUp = 0
        if trick == nil { play(standing) }
    }

    private var standing: Anim { isHero ? .heroIdle : .idle }

    // MARK: Out of the way of the user's typing

    /// Whether it covers a text field right now.
    var isInTheWay: Bool { !isHeld && curtain == nil && Clearing.isCovering(fields, at: position, lift: lift, areas: areas, scale: scale) }

    /// The same, or cut off by them, such as in a narrow gap.
    var isMisplaced: Bool { !isHeld && curtain == nil && perch == nil && Clearing.exit(from: position, lift: lift, fields: fields, areas: areas, scale: scale, screens: screens, slack: 24 * max(scale, 0.7)) != nil }

    /// Call after everything that moves it. Whatever it is doing: it never stays on a text field.
    func keepClear(dt: Double) {
        // On its way out already, unless a field has just appeared where it wants to land.
        let isLeaving = isDodging && leap.map { !Clearing.isCovering(fields, at: $0.to, areas: areas, scale: scale) } ?? false
        guard !fields.isEmpty, !isHeld, curtain == nil, !isLeaving,
              let out = Clearing.exit(from: position, lift: lift, fields: fields, areas: areas, scale: scale, screens: inScene || perch != nil || leap != nil ? [] : screens) else {
            if isDodging, leap == nil { isDodging = false }
            return
        }
        let d = hypot(out.x - position.x, out.y - position.y), unit = max(scale, 0.7)
        // Brushing against the edge: it just does not get in. The same goes for whoever has no hold on itself.
        if d < 24 * unit || inScene || isCarrying || trick == .thrown || trick == .fall || trick == .zapped || !roams {
            let step = min(1, (isMoving ? 1_900 : 1_100) * unit * CGFloat(dt) / max(d, 1))
            position = CGPoint(x: position.x + (out.x - position.x) * step, y: position.y + (out.y - position.y) * step)
            if isMoving, let g = goal, Clearing.isCovering(fields, at: g, areas: areas, scale: scale) { goal = nil; halt() }
            return
        }
        dodge(to: out, distance: d)
    }

    private func dodge(to out: CGPoint, distance d: CGFloat) {
        let wasAsleep = anim == .sleep
        unfinished = nil
        dropPlan()
        // A little further than necessary, and back to sleep if it was asleep.
        var to = out
        if let area = areas.map(usable).min(by: { Clearing.gap($0, out) < Clearing.gap($1, out) }) {
            let extra = 46 * scale, d = max(d, 1)
            to = Clearing.clamp(CGPoint(x: out.x + (out.x - position.x) / d * extra, y: out.y + (out.y - position.y) / d * extra), to: area)
        }
        let isNews = !isDodging
        hop(to: to, height: 26 * scale, within: 0.55)
        isDodging = true
        restTime = 0
        guard isNews else { return }
        dodges.append(now)
        dodges.removeAll { now - $0 > 150 }
        mind.think("Né chỗ sếp gõ")
        if wasAsleep { sleepsAgain = napUntil }
        if isQuiet { return }
        if wasAsleep { say(lines.dodgedAsleep) }
        else if dodges.count > 3 { talk(lines.dodgedOften, "dodgedOften", every: 40) }
        else { talk(lines.dodged, "dodged", every: 9) }
    }

    /// A place to watch the typing from, without being in the way.
    private func seat() -> CGPoint? {
        guard let home else { return nil }
        return (0..<14).map { _ in CGPoint(x: .random(in: home.minX...home.maxX), y: .random(in: home.minY...home.maxY)) }
            .max { rateSeat($0) < rateSeat($1) }
    }
    private func rateSeat(_ p: CGPoint) -> CGFloat {
        1.4 * Clearing.calm(at: p, fields: fields, scale: scale) - hypot(p.x - position.x, p.y - position.y) / (900 * max(scale, 0.7))
    }

    // MARK: Scenes with the others

    /// Awake, free and not busy with the user.
    var canPlay: Bool { roams && !isQuiet && !isHeld && !isCarrying && !inScene && perch == nil && (trick == nil || trick!.isCalm) && anim != .sleep && now >= typingUntil && pending == nil }
    /// On the floor and awake enough to run after a ball, even if it was just lying around.
    var canFetch: Bool { canPlay && mind.needs.energy > 0.12 }
    var isAsleep: Bool { anim == .sleep }
    /// Drops everything for a returning user, except what the user is doing with it.
    var canGreet: Bool { roams && !isQuiet && !isHeld && !isCarrying && perch == nil }
    /// Where the pet may walk on its current screen.
    var playground: CGRect? { home }

    func enterScene() {
        if trick != nil { endTrick() }
        halt()
        perch = nil
        unfinished = nil
        if mouthful == .bone { dropPlan() }
        inScene = true
        restTime = 0
    }

    func leaveScene() {
        guard inScene else { return }
        inScene = false
        sceneLift = nil
        if trick == .act { endTrick() }
        halt()
        nextWalk = .random(in: 2...5)
    }

    /// Walks or runs to a point; call again to change it on the way.
    func go(to point: CGPoint, speed: CGFloat, gap: CGFloat = 0, gait next: Gait = .normal) {
        if trick == .act { trick = nil; play(standing) }
        holds = false
        goal = point
        goalGap = gap
        topSpeed = speed
        gait = next
        bend = 0
        pauseAt = nil
        onArrival = nil
    }

    /// Plays an animation on the spot until told otherwise.
    func act(_ next: Anim, facingRight: Bool, at point: CGPoint? = nil) {
        // A show does not go across a text field either.
        if let point { position = curtain == nil ? Clearing.beside(point, lift: lift, fields: fields, areas: areas, scale: scale) : point }
        if isMoving { halt() }
        trickMirrored = !facingRight
        if next.isDirectional { direction = facingRight ? 2 : 14 }
        if trick != .act { start(.act) }
        holds = false
        still = nil
        switchTo(next)
    }

    /// Plays an animation once from its beginning and keeps its last picture.
    func perform(once next: Anim, facingRight: Bool) {
        if isMoving { halt() }
        trickMirrored = !facingRight
        if next.isDirectional { direction = facingRight ? 2 : 14 }
        if trick != .act { start(.act) }
        play(next)
        holds = true
    }

    /// Does not move a hair: one picture of an animation, seen from any side.
    func freeze(_ next: Anim, at picture: Int, way: Int = 2) {
        act(next, facingRight: way < 8)
        if next.isDirectional { direction = way }
        still = min(picture, next.frames - 1)
        frame = still!
    }

    /// The animation that plays once has come to its end.
    var isDone: Bool { holds && clock >= Double(anim.frames) }

    /// Stands with its back to the viewer, or looks any other way.
    func face(_ way: Int, _ next: Anim = .idle) {
        act(next, facingRight: way < 8)
        direction = way
    }

    // MARK: The superhero

    var isMorphing: Bool { morph != nil }

    /// Spins into its other form, with a lot of lightning on the way to the superhero.
    func transform(hero: Bool) {
        guard inScene, isHero != hero, morph == nil else { return }
        if isMoving { halt() }
        if trick != .act { start(.act) }
        holds = false
        morph = (hero, 0)
        if hero {
            mind.discharge()
            play(.shock)
            kick(-7)
        }
    }

    private static let shaking = 0.45, spinning = 0.6, posing = 0.75

    private func keepMorphing(dt: Double) {
        guard var m = morph else { return }
        let before = m.time
        m.time += dt
        morph = m
        let start = m.toHero ? Self.shaking : 0, length = m.toHero ? Self.spinning : 0.36, swap = start + length / 2
        if m.time < start {
            position.x += (Int(m.time * 30) % 2 == 0 ? 1 : -1) * 80 * scale * CGFloat(dt)
            every(0.05, dt: dt) { self.spark() }
            return
        }
        let p = CGFloat(min((m.time - start) / length, 1))
        turn = max(0.05, abs(cos(p * .pi * 3)))
        sceneLift = sin(p * .pi) * 26 * scale
        if before < swap, m.time >= swap {
            isHero = m.toHero
            play(standing)
            flashes += 1
            for _ in 0..<(m.toHero ? 9 : 0) { spark() }
            if !m.toHero { smoke() }
        }
        guard p >= 1 else { return }
        turn = 1
        if before < start + length {
            sceneLift = nil
            kick(-6)
            dust(count: 6)
            if m.toHero { flashes += 1; play(.heroWin) }
        }
        if !m.toHero || m.time >= start + length + Self.posing { morph = nil; play(standing) }
    }

    private func undress() {
        guard isHero || morph != nil || anim.isCostume else { return }
        if isHero || anim.isCostume { smoke() }
        isHero = false
        morph = nil
        turn = 1
        if anim.isCostume || anim == .shock { play(.idle) }
    }

    private func spark() {
        let a = CGFloat.random(in: 0...(2 * .pi)), v = CGFloat.random(in: 80...200) * scale
        fx.emit(Bool.random() ? .bolt : .sparkle, at: CGPoint(x: position.x, y: position.y + lift + 36 * scale), velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v),
                life: 0.45, size: .random(in: 13...22) * scale, spin: 4)
    }

    private func smoke() {
        for i in 0..<7 {
            let a = CGFloat(i) / 7 * 2 * .pi
            fx.emit(.dust, at: CGPoint(x: position.x + cos(a) * 14 * scale, y: position.y + (34 + sin(a) * 18) * scale), velocity: CGVector(dx: cos(a) * 60 * scale, dy: sin(a) * 40 * scale),
                    life: 0.5, size: .random(in: 34...52) * scale, grow: 1.4, front: true)
        }
    }

    func shove(_ impulse: CGVector) { push = impulse }
    /// A ring of light around it.
    func flash() { flashes += 1 }

    /// Knocks the pet away; it slides, bounces and ends up dizzy.
    func launch(_ impulse: CGVector) {
        inScene = false
        sceneLift = nil
        halt()
        trickMirrored = impulse.dx < 0
        start(.thrown)
        velocity = impulse
        nextWalk = .random(in: 3...6)
    }

    func jolt(_ impulse: CGFloat) { kick(impulse) }

    /// Gets an electric shock. False when it cannot right now.
    @discardableResult
    func zap() -> Bool {
        guard !isHeld, !isCarrying, !isQuiet, !isHero, morph == nil, trick != .zapped, trick != .leap, trick != .fall, trick != .thrown else { return false }
        inScene = false
        sceneLift = nil
        if trick != nil { endTrick() }
        halt()
        unfinished = nil
        restTime = 0
        trickMirrored = direction > 8
        start(.zapped)
        mind.store(1 / 3.0)
        mind.think(mind.isCharged ? "Tích đủ điện rồi!" : "Tê rần vì bị giật điện")
        return true
    }

    /// Held up in the air by somebody's magic; falls when it ends.
    var sceneLift: CGFloat?

    /// Slides, bounces off the screen edges and ends up dizzy.
    private func slide(dt: Double) {
        let step = CGFloat(dt), drag = CGFloat(exp(-dt * 2.4))
        velocity.dx *= drag
        velocity.dy *= drag
        position.x += velocity.dx * step
        position.y += velocity.dy * step
        if let home {
            if position.x < home.minX && velocity.dx < 0 || position.x > home.maxX && velocity.dx > 0 { velocity.dx *= -0.7; bump() }
            if position.y < home.minY && velocity.dy < 0 || position.y > home.maxY && velocity.dy > 0 { velocity.dy *= -0.7; bump() }
        }
        trail(dt: dt, every: 0.06)
        if hypot(velocity.dx, velocity.dy) < 120 || trickTime > 3 {
            velocity = .zero
            kick(-5)
            dust(count: 5)
            start(.dizzy)
            sulksNext = sulksAfterThrow
            sulksAfterThrow = false
        }
    }

    private func bump() {
        kick(-6)
        fx.emit(.bang, at: CGPoint(x: position.x, y: position.y + 36 * scale), life: 0.35, size: 44 * scale, grow: 1.2)
    }

    // MARK: Reactions

    /// Shown together with the corgi, in world coordinates.
    var prop: Prop? {
        if mouthful != nil || (isCarrying && hasFile) {
            // Follow the mouth of the walking sprite as it turns (projection of the 3D model).
            let a = CGFloat(direction) * .pi / 8
            let bob = isMoving ? sin(CGFloat(clock) / CGFloat(anim.frames) * 2 * .pi) * 2.5 : 0
            return Prop(kind: mouthful ?? .file, position: CGPoint(x: position.x + sin(a) * 45 * scale, y: position.y + lift + (29 - 15 * cos(a) + bob) * scale),
                        size: 34 * scale, angle: -sin(a) * 0.35 + bob * 0.04, behind: cos(a) < -0.3)
        }
        if now < typingUntil, !isMoving, perch == nil, trick == nil || trick == .pawL || trick == .pawR {
            return Prop(kind: .keyboard, position: CGPoint(x: position.x + (direction > 8 ? -8 : 8) * scale, y: position.y - 9 * scale),
                        size: 58 * scale, angle: 0, behind: false)
        }
        return nil
    }

    func react(to event: Happening) {
        switch event {
        case .dragStarted(let files):
            guard !isHeld else { return }
            guard files else { talk(lines.dragOther, "dragOther", every: 60); return }
            if trick != nil { endTrick() }
            lift = 0
            leap = nil
            perch = nil
            unfinished = nil
            restTime = 0
            inScene = false
            isCarrying = true
            mind.think("Tha file giùm sếp")
            hasFile = hypot(cursor.x - position.x, cursor.y - position.y) < 150 * scale
            goal = nil
            topSpeed = 2_000
            nextWalk = .random(in: 5...9)
            kick(5)
            talk(lines.carry, "carry", every: 6)
        case .dragEnded(let files):
            guard files, isCarrying else { return }
            if let p = prop {
                fx.emit(.file, at: p.position, velocity: CGVector(dx: 0, dy: 60 * scale), gravity: 420 * scale, life: 0.5, size: p.size, grow: 0.6, spin: 5)
            }
            isCarrying = false
            if hasFile { pending = (event, now + 4) } else { talk(lines.tooLate, "tooLate", every: 8) }
            if roams { halt() }
        case .keys(let count): if !isQuiet { type(count) }
        case .copied:
            guard !isQuiet else { return }
            fx.emit(.file, at: CGPoint(x: head.x + 26 * scale, y: head.y), velocity: CGVector(dx: -14 * scale, dy: 30 * scale), life: 0.8, size: 22 * scale, grow: 0.5)
            kick(3)
            talk(lines.copied, "copied", every: 45)
        default: if !isQuiet { pending = (event, now + 8) }
        }
    }

    /// Larger reactions wait until the corgi has stopped running and finished its trick.
    private func handlePending() {
        guard let (event, until) = pending else { return }
        if now > until { pending = nil; return }
        guard !inScene else { return }
        guard perch == nil else { return }
        if roams, isMoving, !isCarrying { halt() }
        guard !isMoving, !isCarrying, !isHeld, isFree else { return }
        pending = nil
        restTime = 0
        switch event {
        case .dragEnded:
            perform(.love, silent: true)
            talk(lines.delivered, "delivered", every: 4)
        case .scrolledWildly:
            perform(.tailChase, silent: true)
            say(lines.scroll)
        case .busyMachine:
            burst(.drop, count: 6, speed: 110, size: 14, gravity: 260)
            kick(-4)
            say(lines.busy)
        case .appOpened(let kind, let name): opened(kind, name)
        case .appClosed(let name):
            perform(Bool.random() ? .pawL : .pawR, silent: true)
            onSay(["Tạm biệt \(name)!", "\(name) đi ngủ rồi.", "Bái bai \(name)."].randomElement()!)
        case .diskAdded(let name):
            isSniffing = true
            perform(.eat, silent: true)
            onSay("Ổ \(name) hả? Để em ngửi thử.")
        case .diskRemoved:
            perform(.sneeze, silent: true)
        case .pluggedIn:
            burst(.bolt, count: 6, speed: 130, size: 20)
            perform(.zoomies, silent: true)
            say(lines.plugged)
        case .unplugged:
            kick(-5)
            say(lines.unplugged)
        case .batteryLow:
            perform(.playDead, silent: true)
            say(lines.batteryLow)
        case .wokeUp:
            perform(.dance, silent: true)
            say(lines.wokeUp)
        case .dragStarted, .keys, .copied: break
        }
    }

    private func opened(_ kind: AppKind, _ name: String) {
        switch kind {
        case .music:
            perform(.dance, silent: true)
            say(lines.openMusic)
        case .game:
            perform(.zoomies, silent: true)
            say(lines.openGame)
        case .code:
            perform(.howl, silent: true)
            say(lines.openCode)
        case .chat:
            perform(.twerk, silent: true)
            say(lines.openChat)
        case .browser:
            perform(.moonwalk, silent: true)
            say(lines.openBrowser)
        case .art:
            burst(.sparkle, count: 7, speed: 120, size: 18)
            kick(5)
            say(lines.openArt)
        case .office:
            perform(.roll, silent: true)
            say(lines.openOffice)
        case .other:
            burst(.star, count: 4, speed: 100, size: 16)
            kick(5)
            onSay(["Mở \(name) hả sếp?", "\(name) kìa!", "Ồ, \(name)."].randomElement()!)
        }
    }

    /// Drums on a little keyboard, one paw per key press.
    private func type(_ count: Int) {
        guard count > 0, !inScene, perch == nil else { return }
        if now >= typingUntil { typingSince = now; keyCount = 0 }
        keyCount += count
        typingUntil = now + 1.4
        restTime = 0
        // First aside, then it types along.
        if roams, !fields.isEmpty, !isCarrying, !isHeld, isFree, !isInTheWay {
            if isMoving, isTakingSeat { return }
            if Clearing.calm(at: position, fields: fields, scale: scale) < 0.45, let seat = seat(), rateSeat(seat) > rateSeat(position) + 0.15 {
                if trick != nil { endTrick() }
                unfinished = nil
                isTakingSeat = true
                mind.think("Né sang bên cho sếp gõ")
                return set(goal: seat, speed: 330 * max(scale, 0.7))
            }
        }
        if roams, isMoving, !isCarrying { halt() }
        guard !isMoving, !isCarrying, !isHeld, isFree, trick != .beg else { return }
        isTakingSeat = false
        mind.think("Gõ phím phụ sếp")
        if direction > 3 && direction < 13 { direction = direction <= 8 ? 1 : 15 }
        start(leftPawNext ? .pawL : .pawR)
        clock = 3                               // skip the wind-up, land the paw at once
        frame = 3
        leftPawNext.toggle()
        kick(-0.8)
        let seconds = now - typingSince
        if seconds > 4, Double(keyCount) / seconds > 6 { talk(lines.typeFast, "typeFast", every: 60) }
        else if keyCount > 250 { talk(lines.typeLong, "typeLong", every: 300) }
    }

    /// Says something unless the same topic came up moments ago.
    private func talk(_ lines: [String], _ topic: String, every interval: Double) {
        if let last = lastSaid[topic], now - last < interval { return }
        lastSaid[topic] = now
        say(lines)
    }

    private func start(_ next: Trick) {
        fx.remove(.bone)
        fx.remove(.disk)
        if next != .eat { isSniffing = false }
        trick = next
        trickTime = 0
        trickPhase = 0
        fxClock = 0
        trickOrigin = position
        trickCursor = cursor
        switch next {
        case .zoomies, .tailChase: play(.run)
        case .moonwalk:
            play(.walk)
            direction = trickMirrored ? 12 : 4
        case .fart:
            play(.shock)
            let tail = CGPoint(x: position.x - side * 26 * scale, y: position.y + 24 * scale)
            for i in 0..<4 {
                fx.emit(.stink, at: tail, velocity: CGVector(dx: -side * CGFloat(24 + i * 16) * scale, dy: CGFloat(10 + i * 13) * scale),
                        life: 1.1 + Double(i) * 0.2, size: CGFloat(18 + i * 4) * scale, grow: 1.5, sway: 3)
            }
            kick(5)
        case .poke:
            play(.shock)
            burst(.drop, count: 5, speed: 130, size: 14, gravity: 320)
            kick(-5)
        case .playDead:
            play(.dead)
            fx.emit(.bang, at: CGPoint(x: position.x + side * 30 * scale, y: position.y + 58 * scale), life: 0.45, size: 46 * scale, grow: 1.2)
        case .eat:
            play(.eat)
            fx.emit(isSniffing ? .disk : .bone, at: CGPoint(x: position.x + side * 36 * scale, y: position.y + 4 * scale), life: 3.1, size: 34 * scale, grow: 0.25)
        case .zapped:
            play(.shock)
            kick(-7)
        case .thrown: play(.tumble)
        case .leap:
            play(.run)
        case .fall: play(.held)
        case .stretch: play(.stretch)
        case .yawn: play(.yawn)
        case .groom: play(.groom)
        case .lounge: play(.lounge)
        case .dig: play(.dig)
        case .beg: play(.beg)
        case .sulk:
            play(.idle)
            direction = 8
        case .stare:
            // Into the corner where nobody is.
            play(.sit)
            let isLeft = home.map { position.x > $0.midX } ?? false
            direction = isLeft ? 10 : 6
        case .lag:
            play(.walk)
            if direction == 0 || direction == 8 { direction = 2 }
            still = 4
            frame = 4
            say(lines.lags)
        case .act: break
        case .tumble:
            play(.tumble)
            dust(count: 4)
        case .balloon: play(.balloon)
        case .twerk: play(.twerk)
        case .dance: play(.dance)
        case .howl: play(.howl)
        case .scoot: play(.scoot)
        case .sneeze: play(.sneeze)
        case .roll: play(.roll)
        case .love: play(.love)
        case .dizzy: play(.dizzy)
        case .pawL: play(.pawL)
        case .pawR: play(.pawR)
        case .sleep: break
        }
    }

    private func endTrick() {
        if buries, trick == .dig, trickTime < trickLength { buries = false }
        fx.remove(.bone)
        fx.remove(.disk)
        isSniffing = false
        trick = nil
        holds = false
        velocity = .zero
        play(isHero ? .heroIdle : restTime > 3.5 ? .sit : .idle)
    }

    // MARK: Tick

    func tick(dt rawDt: Double, cursor next: CGPoint) {
        let dt = min(max(rawDt, 0), 0.1)
        now += dt
        mind.tick(dt: dt, doing: anim == .sleep ? .sleeping : inScene ? .playing : anim == .run ? .running : isMoving ? .walking : .resting)
        let before = cursor
        watch(next)
        if isHeld {
            hang(dt: dt, from: before)
            advanceFrame(dt: dt)
            settle(dt: dt)
            fx.tick(dt: dt)
            return
        }
        let dx = cursor.x - position.x
        let dy = cursor.y - (position.y + 30 * scale)
        let distance = hypot(dx, dy)
        handlePending()

        if isCarrying, !hasFile, distance < 150 * scale {
            hasFile = true
            burst(.sparkle, count: 3, speed: 80, size: 13)
            kick(4)
        }
        if !follows {
            if let goal, !isMoving, trick == nil || (inScene && trick == .act) {
                isMoving = true
                standUp()
                peakSpeed = 0
                windUp = !isHero && topSpeed > 300 && hypot(goal.x - position.x, goal.y - position.y) > 480 * scale ? 0.24 : 0
            }
        } else if !isMoving, distance > startRadius, mayLeave(distance: distance) {
            if anim == .sleep, Bool.random() { say(lines.wake) }
            if trick != nil { endTrick() }
            isMoving = true
            standUp()
            peakSpeed = 0
            windUp = distance > 480 * scale ? 0.24 : 0
        }
        if isMoving {
            if follows {
                move(dt: dt, dx: dx, dy: dy, distance: distance, stop: stopRadius, top: 2_000)
            } else if let goal {
                let gx = goal.x - position.x, gy = goal.y - position.y
                let d = hypot(gx, gy)
                // Swing out to one side and straighten up on the way, but never off the screen.
                if bend != 0, let home, Self.gap(home, position) > 0 { bend = 0 }
                let a = bend * min(1, d / (380 * scale)) + detour(gx, gy, d)
                move(dt: dt, dx: gx * cos(a) - gy * sin(a), dy: gx * sin(a) + gy * cos(a), distance: d, stop: goalGap, top: topSpeed)
                if let stopHere = pauseAt, isMoving, d < stopHere { lookAround() }
            } else {
                halt()
            }
        } else if let trick {
            update(trick, dt: dt)
        } else {
            rest(dt: dt)
        }
        advanceFrame(dt: dt)
        settle(dt: dt)
        fx.tick(dt: dt)
    }

    /// A trick is only abandoned when the cursor really goes somewhere else.
    private func mayLeave(distance: CGFloat) -> Bool {
        guard let trick else { return true }
        if trick == .pawL || trick == .pawR || trick == .love { return distance > startRadius * 1.3 }
        return distance > startRadius * 2.5 && hypot(cursor.x - trickCursor.x, cursor.y - trickCursor.y) > startRadius * 2.5
    }

    /// Rubbing the cursor back and forth over the corgi counts as petting.
    private func watch(_ next: CGPoint) {
        let dx = next.x - cursor.x
        if abs(dx) + abs(next.y - cursor.y) > 0.5 { cursorMovedAt = now }
        cursor = next
        strokes.removeAll { now - $0 > 1.4 }
        guard !isMoving, abs(next.x - position.x) < 62 * scale, abs(next.y - position.y - 40 * scale) < 56 * scale else {
            strokeLength = 0
            return
        }
        if dx * strokeDirection < 0 {
            if strokeLength > 9 * scale { strokes.append(now) }
            strokeLength = 0
        }
        if dx != 0 { strokeDirection = dx }
        strokeLength += abs(dx)
        if strokes.count >= 3, trick == nil || trick!.isCalm || trick == .sulk, !isCarrying, !inScene {
            restTime = 0
            trickMirrored = direction > 8
            if trick == .sulk { say(lines.forgive) } else { say(lines.love) }
            mind.wasPetted()
            mind.think("Được vuốt ve, sướng ghê")
            start(.love)
        }
    }

    private func move(dt: Double, dx: CGFloat, dy: CGFloat, distance: CGFloat, stop: CGFloat, top: CGFloat) {
        restTime = 0
        // Up on its feet first.
        if passage != nil { velocity = .zero; return }
        let target = Self.direction(dx: dx, dy: dy)
        if windUp > 0 {
            // Cartoon start: legs spin on the spot before the corgi takes off.
            windUp -= dt
            switchTo(.run)
            velocity = .zero
            turn(towards: target, dt: dt, stepTime: 0.012)
            trail(dt: dt, every: 0.05)
            if windUp <= 0 { kick(-4) }
            return
        }
        let gap = distance - stop
        if gap <= 1 {
            let wasSprinting = peakSpeed > (follows ? 900 : 600)
            isMoving = false
            goal = nil
            velocity = .zero
            defer { if trick == nil, !inScene { arrive() } }
            if wasSprinting { dust(count: 6) }
            kick(wasSprinting ? -5 : -2)
            play(standing)
            if isHero { trickMirrored = direction > 8 }
            if wasSprinting, !isCarrying, !inScene, onArrival == nil, Int.random(in: 0..<3) == 0 {
                trickMirrored = direction > 8
                start(.tumble)
                say(lines.tumble)
            }
            return
        }
        let speed = min(max(gap * 5, 70), top)
        let blend = CGFloat(1 - exp(-dt * 12))
        velocity.dx += (dx / distance * speed - velocity.dx) * blend
        velocity.dy += (dy / distance * speed - velocity.dy) * blend
        // Never step past the stop radius, whatever the frame time was.
        let step = hypot(velocity.dx, velocity.dy) * CGFloat(dt)
        let clamp = step > gap ? gap / step : 1
        position.x += velocity.dx * CGFloat(dt) * clamp
        position.y += velocity.dy * CGFloat(dt) * clamp

        let current = hypot(velocity.dx, velocity.dy)
        peakSpeed = max(peakSpeed, current)
        // Hysteresis so the gait does not flicker around the threshold.
        let running = anim == .run ? current > 190 : current > 270
        switchTo(isHero ? .heroFly : gait == .crawl && !follows ? .crawl : running ? .run : .walk)
        // In high spirits every step is a little hop.
        if anim == .walk, frame / 6 != stride {
            stride = frame / 6
            if mind.isMerry, !inScene, !isCarrying { kick(1.6) }
        }
        turn(towards: target, dt: dt, stepTime: 0.022)
        if isHero { every(0.09, dt: dt) { self.fx.emit(.sparkle, at: CGPoint(x: self.position.x, y: self.position.y + 34 * self.scale), life: 0.5, size: 14 * self.scale, grow: 0.5) } }
        else if current > 520 { trail(dt: dt, every: 0.07) }
    }

    /// Steers around the other pet instead of walking through it; radians to add to the course.
    private func detour(_ gx: CGFloat, _ gy: CGFloat, _ d: CGFloat) -> CGFloat {
        guard !inScene, d > 1 else { return 0 }
        let reach = 135 * scale
        for other in neighbours {
            let ox = other.x - position.x, oy = (other.y - position.y) * 1.6, away = hypot(ox, oy)
            guard away < reach, away > 1, d > away else { continue }
            let ahead = (gx * ox + gy * oy) / (d * away)
            guard ahead > 0.2 else { continue }
            let left = gx * oy - gy * ox > 0
            return (left ? -1 : 1) * min(1.3, 2.6 * ahead * (1 - away / reach))
        }
        return 0
    }

    /// Gets up before it walks off, if it was sitting.
    private func standUp() {
        guard isSmooth, !inScene, !isCarrying, anim.isSeated || anim == .sitDown || anim == .lieDown else { return }
        let down = anim == .sitDown ? (passage?.reversed == true ? 6 - clock : clock) : 6
        play(.sitDown)
        passage = (.idle, true, 1.7)
        clock = max(0, 6 - down)
    }

    /// Changes between standing, sitting and lying without a jump.
    private func settle(into next: Anim) {
        if let p = passage {
            // Finishes that first.
            if p.then.isSeated && next.isSeated { passage?.then = next }
            return
        }
        guard anim != next else { return }
        let was = anim
        play(next)
        guard isSmooth, !inScene else { return }
        if was == .idle, next.isSeated { play(.sitDown); passage = (next, false, 1) }
        else if was.isSeated, next == .idle { play(.sitDown); passage = (next, true, 1) }
        else if was.isSeated, next == .sleep { play(.lieDown); passage = (next, false, 1) }
        else if was == .idle, next == .sleep { play(.sitDown); passage = (.sit, false, 1.3) }
    }

    /// The head follows the cursor, a little behind it.
    private func watchCursor(dt: Double) {
        let far = 300 * max(scale, 0.7), dx = cursor.x - position.x, dy = cursor.y - position.y - 62 * scale
        let blend = CGFloat(1 - exp(-dt * 9))
        gaze.x += (min(max(dx / far, -1), 1) * 82 - gaze.x) * blend
        gaze.y += (min(max(dy / far, -1), 1) - gaze.y) * blend
        if looksLeft ? gaze.x > 34 : gaze.x < -34 { looksLeft.toggle() }
        direction = looksLeft ? 15 : 1
    }

    /// Row and column of the "look" sheet.
    private var glance: (row: Int, column: Int) {
        let yaw = looksLeft ? -gaze.x : gaze.x
        return (min(max(Int(((yaw + 40) / 15).rounded()), 0), 8), gaze.y > 0.34 ? 0 : gaze.y < -0.34 ? 2 : 1)
    }

    private func rest(dt: Double) {
        restTime = isCarrying || inScene ? 0 : restTime + dt
        if restTime > 45, roams, now > napUntil {
            // Only a nap: get up again and walk on.
            restTime = 0
            nextWalk = 1
            say(lines.nap)
            pass(.stretch, "Vươn vai")
            return
        }
        if restTime > 45 {
            if anim != .sleep, passage?.then != .sleep {
                nextSnore = 1
                nextDream = .random(in: 5...9)
                settle(into: .sleep)
                if perch == nil { mind.think("Đang ngủ") }
            }
            if passage != nil { return }
            nextDream -= dt
            if nextDream <= 0 { nextDream = .random(in: 9...16); dream() }
            // Sleeps until rested, unless told to stay in bed.
            if napUntil.isFinite, mind.needs.energy < 0.8 { napUntil = max(napUntil, now + 1) }
            nextSnore -= dt
            if nextSnore <= 0 {
                fx.emit(.zzz, at: CGPoint(x: head.x + 24 * scale, y: head.y - 14 * scale), velocity: CGVector(dx: 10 * scale, dy: 24 * scale),
                        life: 2, size: 18 * scale, grow: 1.5, sway: 5 * scale)
                nextSnore = 1.5
            }
            return
        }
        let watches = now - cursorMovedAt < 2.5
        settle(into: isHero ? .heroIdle : restTime > 3.5 ? (watches && !isCarrying && now >= typingUntil ? .look : .sit) : .idle)
        if anim == .look { watchCursor(dt: dt) } else {
        // Keep an eye on the cursor, but never turn the back to the viewer.
        gaze = .zero
        var target = Self.direction(dx: cursor.x - position.x, dy: cursor.y - position.y - 30 * scale)
        if target > 3 && target <= 8 { target = 3 } else if target > 8 && target < 13 { target = 13 }
        if now - cursorMovedAt > 2.5 { target = direction <= 8 ? 1 : 15 }
        turn(towards: target, dt: dt, stepTime: 0.06)
        looksLeft = direction > 8
        }

        guard !isCarrying, !inScene, now >= typingUntil else { return }
        if roams { return decide(dt: dt) }
        guard autoTricks, !isQuiet else { return }
        nextTrick -= dt
        if nextTrick <= 0 {
            nextTrick = Double.random(in: 11...24)
            if Int.random(in: 0..<4) == 0 {
                say(lines.idle)
                kick(2)
            } else {
                let rested = restTime
                let next = Trick.auto.filter { $0 != lastAuto }.randomElement()!
                lastAuto = next
                perform(next)
                restTime = rested
            }
        }
    }

    // MARK: Tricks

    private func update(_ trick: Trick, dt: Double) {
        trickTime += dt
        let t = CGFloat(trickTime), step = CGFloat(dt)
        switch trick {
        case .zoomies:
            // Two laps of a figure of eight.
            let length: CGFloat = 3.2, phase = min(t / length, 1) * 4 * .pi
            var next = CGPoint(x: trickOrigin.x + side * sin(phase) * 190 * scale, y: trickOrigin.y + sin(phase * 2) * 62 * scale)
            if let home {
                // Runs along the edge of the screen instead of over it.
                next.x = min(max(next.x, min(home.minX, trickOrigin.x)), max(home.maxX, trickOrigin.x))
                next.y = min(max(next.y, min(home.minY, trickOrigin.y)), max(home.maxY, trickOrigin.y))
            }
            // The same goes for text fields.
            next = Clearing.beside(next, fields: fields, areas: areas, scale: scale)
            if step > 0 { velocity = CGVector(dx: (next.x - position.x) / step, dy: (next.y - position.y) / step) }
            if hypot(velocity.dx, velocity.dy) > 1 { direction = Self.direction(dx: velocity.dx, dy: velocity.dy) }
            position = next
            trail(dt: dt, every: 0.05)
            if t >= length {
                velocity = .zero
                trickMirrored = direction > 8
                start(.tumble)
                say(lines.zoomiesEnd)
            }
        case .tailChase:
            let length: CGFloat = 2.6, p = min(t / length, 1)
            let turns = 6 * p * p * (1.6 - 0.6 * p)
            direction = Int(turns * 16) % 16
            velocity = CGVector(dx: 700 * scale, dy: 0)
            position = CGPoint(x: trickOrigin.x + (cos(turns * 2 * .pi) - 1) * 10 * scale, y: trickOrigin.y + sin(turns * 2 * .pi) * 5 * scale)
            trail(dt: dt, every: 0.12)
            if p >= 1 {
                position = trickOrigin
                start(.dizzy)
                say(lines.dizzy)
            }
        case .moonwalk:
            velocity = CGVector(dx: 190 * scale, dy: 0)
            position.x -= side * 58 * scale * step
            stayInside()
            every(0.3, dt: dt) { self.floatUp(.note, x: .random(in: -34...34), size: 20) }
            if t > 3.2 {
                burst(.sparkle, count: 7, speed: 120, size: 18)
                kick(4)
                endTrick()
            }
        case .balloon: updateBalloon(t: t, dt: dt)
        case .thrown: slide(dt: dt)
        case .act:
            if morph != nil { keepMorphing(dt: dt) }
            if push != .zero {
                position.x += push.dx * step
                position.y += push.dy * step
                let drag = CGFloat(exp(-dt * 5))
                push = hypot(push.dx, push.dy) < 20 ? .zero : CGVector(dx: push.dx * drag, dy: push.dy * drag)
                if let home { position = CGPoint(x: min(max(position.x, home.minX), home.maxX), y: min(max(position.y, home.minY), home.maxY)) }
            }
        case .leap: flyOn()
        case .zapped:
            // Trembles and sparks, then sees stars.
            position.x += (Int(t * 30) % 2 == 0 ? 1 : -1) * 90 * scale * step
            every(0.09, dt: dt) {
                let a = CGFloat.random(in: 0...(2 * .pi)), v = CGFloat.random(in: 70...170) * self.scale
                self.fx.emit(Bool.random() ? .bolt : .sparkle, at: CGPoint(x: self.position.x, y: self.position.y + self.lift + 34 * self.scale),
                             velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v), life: 0.4, size: .random(in: 12...20) * self.scale, spin: 4)
                self.kick(.random(in: -3...3))
            }
            if t > 1.1 {
                for i in 0..<3 {
                    fx.emit(.dust, at: CGPoint(x: head.x + CGFloat(i - 1) * 14 * scale, y: head.y), velocity: CGVector(dx: 0, dy: 34 * scale), life: 1.1, size: 20 * scale, grow: 1.8, sway: 5 * scale, front: true)
                }
                start(.dizzy)
            }
        case .fall: keepFalling(dt: dt)
        case .stretch: finish(afterLoops: 1)
        case .yawn:
            guard clock >= Double(anim.frames) else { break }
            endTrick()
            if sleepsNext {
                sleepsNext = false
                restTime = 46
                napUntil = now + .random(in: 20...40)
            }
        case .groom, .lounge, .beg:
            if t >= trickLength { endTrick() }
        case .stare:
            if trickPhase == 0, t > 3 { trickPhase = 1; say(lines.stares) }
            if trickPhase == 1, t > 5.4 {
                // Or is there?
                trickPhase = 2
                let away: CGFloat = direction > 8 ? -1 : 1
                fx.emit(.ghost, at: CGPoint(x: position.x + away * 120 * scale, y: position.y + 80 * scale), velocity: CGVector(dx: away * 14 * scale, dy: 14 * scale), life: 1.6, size: 34 * scale, sway: 6 * scale)
            }
            if t > 7.4 { endTrick() }
        case .lag:
            every(0.5, dt: dt) { self.fx.emit(.swirl, at: CGPoint(x: self.position.x, y: self.position.y + 108 * self.scale), life: 0.55, size: 24 * self.scale, spin: 9, front: true) }
            if t > 3.6 {
                endTrick()
                kick(-6)
                say(lines.lagged)
            }
        case .dig:
            if mind.species == .corgi { every(0.14, dt: dt) { self.throwDirt() } }
            if t >= trickLength {
                let hasBuried = buries
                buries = false
                endTrick()
                if hasBuried {
                    mind.stash = Stash(point: position, date: mind.today())
                    fx.emit(.mound, at: CGPoint(x: position.x + side * 34 * scale, y: position.y + 8 * scale), life: 6, size: 40 * scale)
                    say(lines.buried)
                    mind.think("Giấu xong, mai đào")
                }
                if findsSnack {
                    findsSnack = false
                    start(.eat)
                    say(lines.snack)
                    mind.think("Ăn đồ tự kiếm")
                }
            }
        case .sulk:
            every(2.2, dt: dt) { self.fx.emit(.stink, at: CGPoint(x: self.head.x, y: self.head.y + 14 * self.scale), velocity: CGVector(dx: 0, dy: 16 * self.scale), life: 1, size: 15 * self.scale, grow: 1.4) }
            if t > 20 { endTrick() }
        case .playDead:
            if trickPhase == 0, t > 0.9 {
                trickPhase = 1
                fx.emit(.ghost, at: CGPoint(x: head.x, y: head.y - 24 * scale), velocity: CGVector(dx: 0, dy: 26 * scale), life: 2.4, size: 38 * scale, grow: 1.1, sway: 9 * scale)
            }
            if t > 4.4 {
                say(lines.alive)
                kick(5)
                endTrick()
            }
        case .scoot:
            position.x += side * max(0, sin(CGFloat(clock) / 12 * 2 * .pi)) * 80 * scale * step
            stayInside()
            trail(dt: dt, every: 0.16)
            finish(afterLoops: 4)
        case .sneeze:
            if trickPhase == 0, frame >= 8 {
                trickPhase = 1
                say(lines.sneeze)
                kick(-6)
                for i in 0..<8 {
                    fx.emit(.drop, at: CGPoint(x: position.x + side * 36 * scale, y: position.y + 34 * scale),
                            velocity: CGVector(dx: side * CGFloat.random(in: 90...230) * scale, dy: CGFloat(i * 16 - 30) * scale),
                            gravity: 260 * scale, life: 0.7, size: CGFloat.random(in: 8...15) * scale, grow: 0.6)
                }
            }
            if frame >= 8, frame < 11 { position.x -= side * 70 * scale * step }
            finish(afterLoops: 1)
        case .love:
            every(0.22, dt: dt) { self.floatUp(.heart, x: .random(in: -30...30), size: .random(in: 14...24)) }
            let petted = strokes.last.map { now - $0 < 0.8 } ?? false
            if !petted { finish(afterLoops: 1) }
        case .dizzy:
            every(0.16, dt: dt) {
                let a = CGFloat(self.trickTime) * 7
                self.fx.emit(Int(self.trickTime * 6) % 3 == 0 ? .swirl : .star,
                             at: CGPoint(x: self.head.x + cos(a) * 32 * self.scale, y: self.head.y + (18 + sin(a) * 8) * self.scale),
                             life: 0.55, size: 16 * self.scale, grow: 0.7, spin: 4)
            }
            finish(afterLoops: 2)
            if self.trick == nil, sulksNext {
                sulksNext = false
                start(.sulk)
                say(lines.sulk)
                mind.think("Đang dỗi, cần vuốt ve")
            }
        case .howl:
            every(0.28, dt: dt) { self.floatUp(.note, x: self.side * .random(in: 10...44), size: .random(in: 16...24)) }
            finish(afterLoops: 2)
        case .dance:
            every(0.34, dt: dt) { self.floatUp(Bool.random() ? .note : .sparkle, x: .random(in: -48...48), size: 19) }
            finish(afterLoops: 5)
        case .eat:
            every(0.3, dt: dt) {
                self.fx.emit(.dust, at: CGPoint(x: self.position.x + self.side * 34 * self.scale, y: self.position.y + 8 * self.scale),
                             velocity: CGVector(dx: .random(in: -50...50) * self.scale, dy: 70 * self.scale), gravity: 260 * self.scale, life: 0.5, size: 8 * self.scale)
            }
            if clock >= Double(anim.frames) * 3 {
                burst(.heart, count: 5, speed: 80, size: 18)
                say(isSniffing ? lines.sniffed : lines.fed)
                if !isSniffing { if mind.thought == "Ăn đồ tự kiếm" { mind.nibbled() } else { mind.ate() } }
                kick(4)
                endTrick()
            }
        case .twerk: finish(afterLoops: 4)
        default: finish(afterLoops: 1)
        }
    }

    /// Puffs up, drifts off the ground, bursts and whizzes back down.
    private func updateBalloon(t: CGFloat, dt: Double) {
        let float: CGFloat = 0.9, pop: CGFloat = 3.6, land: CGFloat = 4.6
        if t < float { return }
        if t < pop {
            let p = (t - float) / (pop - float)
            lift = max(0, 96 * scale * p * p * (3 - 2 * p) + 3 * scale * sin(t * 4) * p)
            popLift = lift
            fallSpeed = 0
            return
        }
        if trickPhase == 0 {
            trickPhase = 1
            fx.emit(.bang, at: CGPoint(x: position.x, y: position.y + lift + 40 * scale), life: 0.4, size: 74 * scale, grow: 1.3)
            say(lines.pop)
        }
        if t < land {
            let p = (t - pop) / (land - pop)
            lift = popLift * (1 - p * p) + 34 * scale * abs(sin(p * 3 * .pi)) * (1 - p)
            position.x += side * cos(p * 3 * .pi) * 330 * scale * CGFloat(dt)
            every(0.06, dt: dt) {
                self.fx.emit(.stink, at: CGPoint(x: self.position.x, y: self.position.y + self.lift + 26 * self.scale),
                             life: 0.6, size: 18 * self.scale, grow: 1.5, spin: 2)
            }
            return
        }
        lift = 0
        dust(count: 6)
        kick(-7)
        start(.dizzy)
    }

    private func finish(afterLoops loops: Int) {
        if clock >= Double(anim.frames * loops) { endTrick() }
    }

    // MARK: Animation

    private func advanceFrame(dt: Double) {
        var rate = anim.fps
        if let p = passage {
            clock += dt * rate * p.rate
            if clock >= Double(anim.frames) { play(p.then) } else { frame = p.reversed ? anim.frames - 1 - Int(clock) : Int(clock); return }
        }
        if anim == .walk || anim == .run {
            let speed = Double(hypot(velocity.dx, velocity.dy) / scale)
            rate *= anim == .walk ? min(max(speed / 150, 0.6), 1.5) : min(max(speed / 600, 0.8), 1.5)
        }
        clock += dt * rate
        switch trick {
        case .balloon:
            // 0-7 inflate, 8-15 float (loop), 16-23 deflate spin (loop)
            let t = trickTime
            frame = t < 0.9 ? min(Int(t / 0.9 * 8), 7) : t < 3.6 ? 8 + Int((t - 0.9) * 8) % 8 : 16 + min(Int((t - 3.6) * 16), 15) % 8
        case .leap: frame = 0                   // stretched out in the middle of a gallop
        case .playDead:
            // 0-7 drop, hold (one leg twitches), 17-19 peek
            let t = trickTime
            frame = t < 0.65 ? min(Int(t * 12), 7) : t < 3.3 ? 8 + Int((t - 0.65) * 4) % 8 : min(17 + Int((t - 3.3) * 3), 19)
        default: frame = still ?? (holds ? min(Int(clock), anim.frames - 1) : Int(clock) % anim.frames)
        }
        if anim == .look { frame = glance.column }
        if still == nil, anim == .idle || anim == .sit { liven() }
    }

    /// Blinks and flicks an ear at odd moments instead of once per loop.
    private func liven() {
        let blink = anim == .idle ? 9 : 2
        if now >= blinkAt + 0.14 { blinkAt = now + (Int.random(in: 0..<6) == 0 ? 0.12 : .random(in: 2...6)) }
        if now >= flickAt + 0.24 { flickAt = now + .random(in: 4...11) }
        if now >= blinkAt { frame = blink; return }
        if frame == blink { frame -= 1 }
        guard anim == .idle else { return }
        if now >= flickAt { frame = now < flickAt + 0.14 ? 4 : 5 } else if frame == 4 { frame = 3 } else if frame == 5 { frame = 6 }
    }

    /// Springs for squash and lean, and gravity for a corgi that was interrupted in the air.
    private func settle(dt: Double) {
        var left = CGFloat(dt)
        while left > 0 {
            let h = min(left, 1.0 / 120)
            left -= h
            squashVelocity += (-420 * (elastic - 1) - 17 * squashVelocity) * h
            elastic += squashVelocity * h
            if isHeld {
                // Loose pendulum: the feet trail behind the hand.
                let target = -min(max(handVelocity.dx / 1_600, -1), 1) * 0.75
                leanVelocity += (110 * (target - lean) - 5 * leanVelocity) * h
            } else {
                let target = isMoving ? -min(max(velocity.dx / 2_000, -1), 1) * 0.17 : 0
                leanVelocity += (260 * (target - lean) - 20 * leanVelocity) * h
            }
            lean += leanVelocity * h
        }
        elastic = min(max(elastic, 0.72), 1.28)
        if let sceneLift, inScene {
            lift = sceneLift
            fallSpeed = 0
        } else if lift > 0, trick != .balloon, trick != .leap {
            fallSpeed += 1_600 * scale * CGFloat(dt)
            lift = max(0, lift - fallSpeed * CGFloat(dt))
            if lift == 0 { kick(-6); dust(count: 4); fallSpeed = 0 }
        }
    }

    private func kick(_ impulse: CGFloat) { squashVelocity += impulse }
    private func play(_ next: Anim) { anim = next; clock = 0; frame = 0; passage = nil; holds = false; still = nil }
    private func switchTo(_ next: Anim) { if anim != next { play(next) } }

    private func turn(towards target: Int, dt: Double, stepTime: Double) {
        turnClock += dt
        guard turnClock >= stepTime else { return }
        let steps = Int(turnClock / stepTime)
        turnClock -= Double(steps) * stepTime
        for _ in 0..<steps where direction != target {
            let clockwise = (target - direction + 16) % 16
            direction = (direction + (clockwise <= 8 ? 1 : 15)) % 16
        }
    }

    static func direction(dx: CGFloat, dy: CGFloat) -> Int {
        let sector = Int((atan2(dx, -dy) / (.pi / 8)).rounded())
        return (sector + 16) % 16
    }

    /// Halfway there something catches its eye.
    private func lookAround() {
        guard let goal else { return }
        let rest = (goal, topSpeed, gait, onArrival)
        halt()
        unfinished = rest
        nextWalk = .random(in: 1.0...2.4)
        restTime = 0
        if Int.random(in: 0..<2) == 0 { wonder() }
    }

    private func wonder() {
        fx.emit(.question, at: CGPoint(x: head.x + 14 * scale, y: head.y + 16 * scale), velocity: CGVector(dx: 0, dy: 12 * scale), life: 1.1, size: 22 * scale)
    }

    /// A little cloud with what it dreams of.
    private func dream() {
        let at = CGPoint(x: head.x - 4 * scale, y: head.y + 12 * scale), up = CGVector(dx: 2 * scale, dy: 7 * scale)
        let dreams: [FXKind] = mind.needs.food < 0.4 ? [mind.species == .cat ? .fish : .bone] : mind.species == .cat ? [.fish, .ball, .heart, .cup] : [.bone, .ball, .heart, .bolt]
        fx.emit(.dream, at: at, velocity: up, life: 3, size: 50 * scale)
        fx.emit(dreams.randomElement()!, at: CGPoint(x: at.x, y: at.y + 5 * scale), velocity: up, life: 3, size: 23 * scale)
    }

    private func throwDirt() {
        fx.emit(.dust, at: CGPoint(x: position.x - side * 22 * scale, y: position.y + 8 * scale),
                velocity: CGVector(dx: -side * .random(in: 60...150) * scale, dy: .random(in: 90...170) * scale), gravity: 480 * scale, life: 0.55, size: .random(in: 9...16) * scale)
    }

    // MARK: Effects

    private func say(_ lines: [String]) { if !isQuiet { onSay(lines.randomElement()!) } }

    private func every(_ interval: Double, dt: Double, _ action: () -> Void) {
        fxClock += dt
        if fxClock >= interval { fxClock = 0; action() }
    }

    private func floatUp(_ kind: FXKind, x: CGFloat, size: CGFloat) {
        fx.emit(kind, at: CGPoint(x: head.x + x * scale, y: head.y), velocity: CGVector(dx: x * 0.4 * scale, dy: 44 * scale),
                life: 1.3, size: size * scale, angle: .random(in: -0.25...0.25), sway: 5 * scale)
    }

    private func burst(_ kind: FXKind, count: Int, speed: CGFloat, size: CGFloat, gravity: CGFloat = 60) {
        for i in 0..<count {
            let a = CGFloat.pi * (0.1 + 0.8 * (CGFloat(i) + 0.5) / CGFloat(count))
            fx.emit(kind, at: CGPoint(x: head.x, y: head.y - 12 * scale), velocity: CGVector(dx: cos(a) * speed * scale, dy: sin(a) * speed * scale),
                    gravity: gravity * scale, life: 0.9, size: size * scale, grow: 0.7, spin: .random(in: -3...3))
        }
    }

    private func dust(count: Int) {
        for i in 0..<count {
            let s: CGFloat = i % 2 == 0 ? 1 : -1
            fx.emit(.dust, at: CGPoint(x: position.x + s * 16 * scale, y: position.y + 2 * scale),
                    velocity: CGVector(dx: s * .random(in: 30...100) * scale, dy: .random(in: 8...40) * scale),
                    life: .random(in: 0.35...0.6), size: .random(in: 14...24) * scale, grow: 1.5)
        }
    }

    private func trail(dt: Double, every interval: Double) {
        dustClock += dt
        guard dustClock >= interval else { return }
        dustClock = 0
        let back = CGFloat(direction) * .pi / 8
        fx.emit(.dust, at: CGPoint(x: position.x - sin(back) * 28 * scale, y: position.y + (4 + cos(back) * 10) * scale),
                velocity: CGVector(dx: -sin(back) * 36 * scale, dy: 22 * scale), life: 0.45, size: .random(in: 12...20) * scale, grow: 1.7)
    }
}

extension PetBrain: Drawable {
    var cell: SpriteCell {
        let mirrored = anim.isDirectional ? direction > 8 : trickMirrored
        // A mirrored view swaps the paws, so take the opposite sheet to raise the correct one.
        let source: Anim = !mirrored ? anim : anim == .pawL ? .pawR : anim == .pawR ? .pawL : anim
        return SpriteCell(sheet: source.rawValue, frames: anim.frames, rows: anim.rows,
                          row: anim == .look ? glance.row : anim.isDirectional ? (direction > 8 ? 16 - direction : direction) : 0, frame: frame, mirrored: mirrored)
    }
}

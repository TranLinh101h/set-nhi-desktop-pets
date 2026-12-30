import Foundation

/// How a pet feels, 0 = empty, 1 = full.
struct Needs: Codable, Equatable {
    var food = 0.75, energy = 0.85, fun = 0.6, love = 0.5

    fileprivate mutating func clamp() {
        food = min(max(food, 0), 1); energy = min(max(energy, 0), 1); fun = min(max(fun, 0), 1); love = min(max(love, 0), 1)
    }
}

/// Things a free pet can decide to do.
enum Errand: String, CaseIterable {
    case stroll, sprint, sniff, patrol, perch, goHome
    case nap, yawn, lounge, groom, dig, beg, snack
    case trick, zoomies, chat
    // Several steps in a row, see PetBrain.plan.
    case investigate, visit, bury, digUp
    // Just being silly.
    case stare, lag
}

/// Character, 0...1 each. Drifts slowly with what a pet lives through, so that no two stay alike.
struct Traits: Codable, Equatable {
    var playful: Double, lazy: Double, clingy: Double, brave: Double

    static func typical(of species: Species) -> Traits {
        species == .cat ? Traits(playful: 0.5, lazy: 0.68, clingy: 0.32, brave: 0.62) : Traits(playful: 0.68, lazy: 0.36, clingy: 0.72, brave: 0.45)
    }

    /// Moves one side of it a little towards 0 or 1; the closer it already is, the smaller the step.
    mutating func drift(_ side: WritableKeyPath<Traits, Double>, _ step: Double) {
        let now = self[keyPath: side]
        self[keyPath: side] = min(max(now + step * (step > 0 ? 1 - now : now) * 2, 0.08), 0.92)
    }

    /// In a word, for the control panel.
    var title: String {
        let all: [(String, Double)] = [("ham chơi", playful), ("lười", lazy), ("quấn người", clingy), ("gan dạ", brave)]
        return all.max { $0.1 < $1.1 }!.0
    }
}

/// A bone in the ground, to be remembered on another day.
struct Stash: Codable, Equatable { var point: CGPoint; var date: Date }

/// Needs, memory and choices of one pet. Decides what to do; PetBrain does it.
final class PetMind {
    let species: Species
    var needs = Needs()
    /// Where the user last put the pet down; it likes to come back here.
    var favorite: CGPoint?
    var hour = 12
    private(set) var thought = "Đang ngó nghiêng"

    var traits: Traits
    /// How the user liked each trick so far, by its raw value: 1 = never judged, up to 3 loved, down to 0.15 hated.
    var tricks: [String: Double] = [:]
    var stash: Stash?
    /// The calendar, replaceable in tests.
    var today: () -> Date = { Date() }
    /// Electricity stored from shocks, 0...1. When it is full, the next one makes it a superhero.
    private(set) var power = 0.0

    private var badSpots: [(point: CGPoint, until: Double)] = []
    private var recent: [Errand] = []
    private var readyAt: [Errand: Double] = [:]
    private var throwTimes: [Double] = []
    private var now = 0.0

    init(species: Species) { self.species = species; traits = .typical(of: species) }

    private var isCat: Bool { species == .cat }
    /// 1 = as usual. Tired, hungry or unloved it drags its feet, in high spirits it skips.
    var pace: Double { needs.energy < 0.25 || needs.love < 0.22 ? 0.72 : needs.food < 0.2 ? 0.82 : isMerry ? 1.12 : 1 }
    var isMerry: Bool { needs.fun > 0.62 && needs.energy > 0.5 && needs.food > 0.3 && needs.love > 0.4 }
    var isNight: Bool { hour >= 22 || hour < 6 }

    /// What the pet is up to right now, which decides how its needs change.
    enum Doing { case resting, walking, running, playing, sleeping }

    func tick(dt: Double, doing: Doing) {
        now += dt
        let minutes = dt / 60
        needs.food -= minutes / (doing == .running ? 25 : doing == .sleeping ? 90 : 50)
        switch doing {
        case .sleeping: needs.energy += minutes / 3
        case .resting: needs.energy -= minutes / (isNight ? 45 : 90)
        case .walking: needs.energy -= minutes / (isNight ? 20 : 35)
        case .running, .playing: needs.energy -= minutes / 7
        }
        needs.fun += doing == .playing ? minutes / 1.5 : -minutes / 24
        // Affection drifts back to neutral, bad memories fade.
        needs.love += (0.5 - needs.love) * minutes / 40
        needs.clamp()
        badSpots.removeAll { now > $0.until }
    }

    /// Time passes while the app is closed, but nobody starves.
    func catchUp(hours: Double) {
        guard hours > 0 else { return }
        needs.food = max(min(needs.food, 0.3), needs.food - hours * 0.08)
        needs.energy += hours * 0.3
        needs.fun = max(min(needs.fun, 0.3), needs.fun - hours * 0.1)
        needs.clamp()
    }

    // MARK: Things that happen to the pet

    func ate() { needs.food += 0.45; needs.love += 0.05; needs.clamp(); store(0.06); judge(0.25) }
    func nibbled() { needs.food += 0.3; needs.clamp() }
    func wasPetted() { needs.love += 0.10; needs.fun += 0.04; throwTimes.removeAll(); needs.clamp(); store(0.05); judge(0.45); traits.drift(\.clingy, 0.006) }
    func hadFun(_ amount: Double) { needs.fun += amount; needs.clamp() }

    // MARK: Electricity

    var isCharged: Bool { power >= 0.999 }
    func store(_ amount: Double) { power = min(1, power + amount) }
    func discharge() { power = 0 }
    /// What a fight costs.
    func wasHero(won: Bool) {
        needs.food -= 0.18; needs.energy -= 0.22; needs.fun += won ? 0.22 : 0.1; needs.clamp()
        traits.drift(\.brave, won ? 0.03 : -0.015)
    }

    // MARK: Learning which tricks are liked

    private var judged: (trick: String, until: Double)?
    /// Whatever the user does in the next seconds is taken as applause, or not.
    func performed(_ trick: String) { judged = (trick, now + 8) }
    func judge(_ step: Double) {
        guard let shown = judged, now < shown.until else { return }
        if step > 0 { judged = nil }
        tricks[shown.trick] = min(max((tricks[shown.trick] ?? 1) + step, 0.15), 3)
    }
    var favoriteTrick: String? { tricks.filter { $0.value > 1.4 }.max { $0.value < $1.value }?.key }

    /// Any of the options, liked ones more often.
    func pickTrick(from options: [String]) -> String? {
        let weights = options.map { tricks[$0] ?? 1 }
        var ticket = Double.random(in: 0..<max(weights.reduce(0, +), 0.001))
        for (option, weight) in zip(options, weights) { ticket -= weight; if ticket < 0 { return option } }
        return options.last
    }

    // MARK: A bone for later

    /// Buried long enough ago to be a find.
    var isStashRipe: Bool { stash.map { today().timeIntervalSince($0.date) > 6 * 3_600 } ?? false }

    // MARK: Being moved

    /// Being carried away means it was in the way there.
    func wasTaken(from point: CGPoint) {
        judge(-0.35)
        badSpots.append((point, now + 600))
        if badSpots.count > 6 { badSpots.removeFirst() }
        if let f = favorite, hypot(f.x - point.x, f.y - point.y) < 160 { favorite = nil }
    }

    func wasPut(at point: CGPoint) {
        favorite = point
        badSpots.removeAll { hypot($0.point.x - point.x, $0.point.y - point.y) < 160 }
    }

    /// True when it has been thrown once too often and now sulks.
    func wasThrown() -> Bool {
        throwTimes = throwTimes.filter { now - $0 < 180 } + [now]
        needs.love -= 0.09
        needs.clamp()
        traits.drift(\.clingy, -0.01)
        return throwTimes.count >= 3 || needs.love < 0.2
    }

    // MARK: Choosing

    /// How much the pet would like to stand somewhere; higher is better.
    func rate(_ point: CGPoint, cursor: CGPoint?, reach: CGFloat) -> CGFloat {
        var score: CGFloat = 0
        for spot in badSpots where hypot(spot.point.x - point.x, spot.point.y - point.y) < reach { score -= 3 }
        if let cursor {
            // Stay out of the area the user is working in.
            let d = hypot(cursor.x - point.x, cursor.y - point.y)
            if d < reach * 1.6 { score -= 2 * (1 - d / (reach * 1.6)) + 0.5 }
        }
        return score
    }

    func score(_ errand: Errand, mayPlayTricks: Bool, hasLedges: Bool) -> Double {
        let n = needs, t = traits
        switch errand {
        case .stroll: return 0.7 + 0.2 * (1 - t.lazy)
        case .sprint: return n.energy < 0.35 ? 0 : (0.4 * n.energy + 0.3 * (1 - n.fun)) * (0.4 + 1.3 * t.playful)
        case .sniff: return isCat ? 0.45 : 0.65
        case .patrol: return n.energy < 0.4 ? 0 : 0.3
        case .perch: return !hasLedges || n.energy < 0.2 ? 0 : isCat ? 0.9 : 0.4
        case .goHome: return favorite == nil ? 0 : 0.35 + 0.4 * (1 - n.energy)
        case .nap: return n.energy > (isNight ? 0.75 : 0.42) ? 0 : 2.4 * pow(1 - n.energy, 1.3) + (isNight ? 0.4 : 0) + (isCat ? 0.2 : 0)
        case .yawn: return n.energy < 0.45 ? 0.7 : 0
        case .lounge: return (0.45 + 0.5 * (1 - n.energy)) * (0.45 + 1.2 * t.lazy)
        case .groom: return isCat ? 0.65 : 0.35
        case .dig: return n.energy < 0.3 ? 0 : isCat ? 0.35 : 0.45
        case .beg: return n.food > 0.4 ? 0 : 1.5 * (1 - n.food)
        case .snack: return n.food > 0.18 ? 0 : 1.3
        case .trick: return mayPlayTricks ? 0.5 + 0.8 * (1 - n.fun) : 0
        case .zoomies: return mayPlayTricks && n.energy > 0.7 && n.fun < 0.6 ? 0.9 : 0
        case .chat: return 0.3 + 0.25 * t.clingy
        case .investigate: return 0.5
        case .stare: return mayPlayTricks ? (isCat ? 0.6 : 0.3) : 0
        case .lag: return mayPlayTricks ? 0.4 : 0
        case .visit: return 0.2 + 0.6 * t.clingy * (1.2 - n.love)
        case .bury: return isCat || stash != nil || n.food < 0.55 || n.energy < 0.3 ? 0 : 0.5
        case .digUp: return !isStashRipe ? 0 : n.food < 0.6 ? 1.6 : 0.6
        }
    }

    func choose(mayPlayTricks: Bool, hasLedges: Bool) -> Errand {
        var best = Errand.stroll, bestScore = -1.0
        for errand in Errand.allCases where now >= readyAt[errand] ?? 0 {
            var s = score(errand, mayPlayTricks: mayPlayTricks, hasLedges: hasLedges) * .random(in: 0.5...1.5)
            if recent.contains(errand) { s *= 0.35 }
            if s > bestScore { best = errand; bestScore = s }
        }
        recent = (recent + [best]).suffix(3)
        // Entertains itself a little, though company is better.
        let amusement: [Errand: Double] = [.sprint: 0.05, .sniff: 0.03, .perch: 0.05, .dig: 0.05, .trick: 0.09, .zoomies: 0.12, .patrol: 0.03, .stroll: 0.015, .groom: 0.02,
                                           .investigate: 0.05, .visit: 0.04, .bury: 0.08, .digUp: 0.12, .stare: 0.03, .lag: 0.04]
        hadFun((amusement[best] ?? 0) * 0.42)
        // Things that would get annoying when repeated.
        let wait: [Errand: Double] = [.beg: 45, .chat: 25, .yawn: 30, .perch: 45, .goHome: 60, .snack: 60, .zoomies: 60, .investigate: 90, .visit: 150, .bury: 900, .digUp: 60, .stare: 240, .lag: 420]
        if let wait = wait[best] { readyAt[best] = now + wait }
        return best
    }

    func think(_ text: String) { thought = text }
}

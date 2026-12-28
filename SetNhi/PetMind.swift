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
}

/// Needs, memory and choices of one pet. Decides what to do; PetBrain does it.
final class PetMind {
    let species: Species
    var needs = Needs()
    /// Where the user last put the pet down; it likes to come back here.
    var favorite: CGPoint?
    var hour = 12
    private(set) var thought = "Đang ngó nghiêng"

    private var badSpots: [(point: CGPoint, until: Double)] = []
    private var recent: [Errand] = []
    private var readyAt: [Errand: Double] = [:]
    private var throwTimes: [Double] = []
    private var now = 0.0

    init(species: Species) { self.species = species }

    private var isCat: Bool { species == .cat }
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

    func ate() { needs.food += 0.45; needs.love += 0.05; needs.clamp() }
    func nibbled() { needs.food += 0.3; needs.clamp() }
    func wasPetted() { needs.love += 0.10; needs.fun += 0.04; throwTimes.removeAll(); needs.clamp() }
    func hadFun(_ amount: Double) { needs.fun += amount; needs.clamp() }

    /// Being carried away means it was in the way there.
    func wasTaken(from point: CGPoint) {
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
        let n = needs
        switch errand {
        case .stroll: return 0.8
        case .sprint: return n.energy < 0.35 ? 0 : (0.4 * n.energy + 0.3 * (1 - n.fun)) * (isCat ? 0.8 : 1.3)
        case .sniff: return isCat ? 0.45 : 0.65
        case .patrol: return n.energy < 0.4 ? 0 : 0.3
        case .perch: return !hasLedges || n.energy < 0.2 ? 0 : isCat ? 0.9 : 0.4
        case .goHome: return favorite == nil ? 0 : 0.35 + 0.4 * (1 - n.energy)
        case .nap: return n.energy > (isNight ? 0.75 : 0.42) ? 0 : 2.4 * pow(1 - n.energy, 1.3) + (isNight ? 0.4 : 0) + (isCat ? 0.2 : 0)
        case .yawn: return n.energy < 0.45 ? 0.7 : 0
        case .lounge: return (0.45 + 0.5 * (1 - n.energy)) * (isCat ? 1.3 : 0.9)
        case .groom: return isCat ? 0.65 : 0.35
        case .dig: return n.energy < 0.3 ? 0 : isCat ? 0.35 : 0.45
        case .beg: return n.food > 0.4 ? 0 : 1.5 * (1 - n.food)
        case .snack: return n.food > 0.18 ? 0 : 1.3
        case .trick: return mayPlayTricks ? 0.5 + 0.8 * (1 - n.fun) : 0
        case .zoomies: return mayPlayTricks && n.energy > 0.7 && n.fun < 0.6 ? 0.9 : 0
        case .chat: return 0.45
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
        let amusement: [Errand: Double] = [.sprint: 0.05, .sniff: 0.03, .perch: 0.05, .dig: 0.05, .trick: 0.09, .zoomies: 0.12, .patrol: 0.03, .stroll: 0.015, .groom: 0.02]
        hadFun((amusement[best] ?? 0) * 0.42)
        // Things that would get annoying when repeated.
        let wait: [Errand: Double] = [.beg: 45, .chat: 25, .yawn: 30, .perch: 45, .goHome: 60, .snack: 60, .zoomies: 60]
        if let wait = wait[best] { readyAt[best] = now + wait }
        return best
    }

    func think(_ text: String) { thought = text }
}

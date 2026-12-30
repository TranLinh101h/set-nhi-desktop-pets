import Foundation

/// Plans the day for everybody on the desktop: what is played next, when, and when to leave the user alone.
/// One clock for all games instead of one for each pair, so that shows never pile up.
final class Director {
    enum Show: Equatable {
        case duo(Duo.Game), meet(Encounters.Game), party(Party.Game), spar(Species), rogue(Rogue.Kind)

        var name: String {
            switch self {
            case .duo(let g): return "duo.\(g)"
            case .meet(let g): return "meet.\(g)"
            case .party(let g): return "party.\(g)"
            case .spar: return "spar"
            case .rogue: return "rogue"
            }
        }
    }

    let presence = Presence()
    var habits = Habits()
    var duo: Duo? { didSet { duo?.isAutomatic = false } }
    let encounters: Encounters
    let battle: Battle
    let party: Party
    var pets: [PetBrain] = []
    var hasRobot = true
    var allowsRogues = true
    /// Now and the calendar, replaceable in tests.
    var today: () -> Date = { Date() }
    private(set) var log: [String] = []         // latest shows, newest last

    private var pause = Double.random(in: 8...15)
    private var rogueIn = Double.random(in: 200...420)
    /// Day of the last boss, so that it comes once a day at most.
    var bossDay = -1
    private var sparIn = 300.0
    private var checkIn = 0.0
    private var remarkedSlot = -1
    private var quietly = false
    private var now = 0.0
    private var yawnIn: Double?, yawnReady = 20.0
    private weak var yawner: PetBrain?
    private var gladIn: (wait: Double, away: Double)?

    init(encounters: Encounters, battle: Battle, party: Party) {
        self.encounters = encounters
        self.battle = battle
        self.party = party
        encounters.isAutomatic = false
        encounters.onFull = { [weak self] pet in self?.charged(pet) ?? false }
        presence.onReturn = { [weak self] seconds in self?.welcome(after: seconds) }
    }

    var isBusy: Bool { battle.isOn || party.game != nil || encounters.game != nil || duo?.game != nil }

    /// The ball is not one of the shows, but it has to go as well.
    var onClear: () -> Void = {}

    /// Ends whatever is going on, before something else begins.
    func clear() {
        onClear()
        duo?.stop()
        encounters.stop()
        party.stop()
        battle.stop()
    }

    // MARK: Tick

    func tick(dt: Double, idle: Double, isFocusing: Bool, hasFullScreen: Bool) {
        let wasAway = presence.state == .away
        now += dt
        presence.tick(dt: dt, idle: idle, isFocusing: isFocusing, hasFullScreen: hasFullScreen)
        // The cat's away... or rather the user.
        if presence.state == .away, !wasAway { pause = min(pause, .random(in: 4...12)) }
        if presence.isQuiet != quietly {
            quietly = presence.isQuiet
            if quietly { clear() }
            pets.forEach { $0.isQuiet = quietly }
            pause = max(pause, 6)
        }
        // He stands guard as he does when the user concentrates.
        if encounters.robot.isFocusing != quietly {
            encounters.robot.isFocusing = quietly
        }
        for pet in pets { pet.neighbours = pets.filter { $0 !== pet }.map(\.position) }
        checkIn -= dt
        if checkIn <= 0 {
            checkIn = 60
            let slot = currentSlot
            if idle < 60 { habits.note(1, slot: slot) }
            remark(slot)
        }
        guard !quietly else { return }
        spreadYawns(dt: dt)
        if let glad = gladIn {
            gladIn = glad.wait > dt ? (glad.wait - dt, glad.away) : nil
            if gladIn == nil { greet(after: glad.away) }
        }
        sparIn -= dt
        if !hasRobot { rogueIn -= dt }          // otherwise Sét Nhí keeps the time, see foeTime()
        guard !isBusy else { return }
        pause -= dt
        guard pause <= 0 else { return }
        pause = 1.5
        if !hasRobot, allowsRogues, rogueIn <= 0, presence.state == .relaxed || presence.state == .idle, let kind = nextRogue() {
            clear()
            guard battle.release(kind) else { return }
            rogueIn = .random(in: 400...800)
            return note(.rogue(kind))
        }
        guard let show = choose(), start(show) else { return }
        note(show)
    }

    private func note(_ show: Show) {
        log = (log + [show.name]).suffix(6)
        // The busier the user, the longer the breaks.
        let calm: ClosedRange<Double> = presence.state == .typing ? 50...110 : presence.state == .away && !isAlone ? 60...140 : 18...46
        pause = .random(in: calm)
    }

    private var currentSlot: Int {
        let parts = Calendar.current.dateComponents([.weekday, .hour], from: today())
        return Habits.slot(weekday: parts.weekday ?? 1, hour: parts.hour ?? 0)
    }

    // MARK: Choosing

    /// The days around the lunar new year: from the 23rd of the last month to the 10th of the first.
    static func isTet(_ date: Date) -> Bool {
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        let day = lunar.dateComponents([.month, .day], from: date)
        return (day.month == 1 && (day.day ?? 99) <= 10) || (day.month == 12 && (day.day ?? 0) >= 23)
    }

    /// Everything possible right now with how much sense it makes.
    func options() -> [(show: Show, appeal: Double)] {
        let free = pets.filter(\.canPlay)
        guard !free.isEmpty else { return [] }
        let state = presence.state, tired = free.map(\.mind.needs.energy).min() ?? 1
        var list: [(Show, Double)] = []
        if let duo, duo.dog.canPlay, duo.cat.canPlay { list += Duo.Game.allCases.map { (.duo($0), duo.appeal($0)) } }
        if hasRobot, robotIsFree { list += Encounters.Game.allCases.map { (.meet($0), encounters.appeal($0)) } }
        for game in Party.Game.allCases where party.canPlay(game) && game.suits(corgi: free.contains { $0.mind.species == .corgi }, cat: free.contains { $0.mind.species == .cat }, robot: hasRobot && robotIsFree) {
            var appeal: Double
            switch game {
            case .lion: appeal = Self.isTet(today()) ? 1.6 : 0
            case .laser, .conga, .tug: appeal = tired < 0.3 ? 0 : 0.85
            case .hide: appeal = tired < 0.25 ? 0 : 0.95
            case .cup: appeal = 0.8
            case .box: appeal = 0.85
            case .skip, .statue: appeal = tired < 0.3 ? 0 : 0.9
            case .meeting, .photo, .banana, .cloud, .magic, .copycat: appeal = tired < 0.15 ? 0 : 0.8
            case .hiccup: appeal = 0.6
            case .cool: appeal = 0.55
            // The less they were petted, the worse they faint.
            case .drama: appeal = 0.35 + 0.6 * (1 - (free.map(\.mind.needs.love).min() ?? 1))
            // Only when somebody has been sitting for too long, see sense().
            case .gym: appeal = 0
            }
            list.append((.party(game), appeal))
        }
        if hasRobot, robotIsFree, sparIn <= 0 {
            for pet in free where battle.canSpar(pet) && pet.mind.needs.energy > 0.4 && pet.mind.power > 0.6 { list.append((.spar(pet.mind.species), 0.7 + pet.mind.power)) }
        }
        return list.map { show, appeal in
            var weight = appeal
            if log.last == show.name { weight = 0 } else if log.contains(show.name) { weight *= 0.3 }
            switch state {
            case .typing: weight *= Self.isCalm(show) ? 0.9 : 0.12
            case .away where isAlone: weight *= Self.isCalm(show) ? 0.5 : 1.3
            case .away, .idle: weight *= Self.isCalm(show) ? 1.3 : state == .away ? 0.15 : 0.8
            default: break
            }
            return (show, weight)
        }
    }

    /// Nothing that races across the screen.
    static func isCalm(_ show: Show) -> Bool {
        switch show {
        case .duo(let g): return g == .hug || g == .cuddle
        case .meet(let g): return g == .pat || g == .levitate
        case .party(let g): return [.cup, .box, .meeting, .photo, .hiccup, .copycat, .drama, .cool].contains(g)
        case .spar, .rogue: return false
        }
    }

    /// Nobody is looking: time for mischief, until even that gets boring.
    private var isAlone: Bool { presence.state == .away && presence.awayFor < 900 }

    private var robotIsFree: Bool { encounters.isOn && encounters.robot.canPlay }

    func choose() -> Show? {
        // Not every chance is taken: they have a life of their own.
        guard Int.random(in: 0..<4) != 0 else { return nil }
        return options().map { ($0.show, $0.appeal * .random(in: 0.35...1)) }.filter { $0.1 > 0.12 }.max { $0.1 < $1.1 }?.0
    }

    @discardableResult
    func start(_ show: Show) -> Bool {
        switch show {
        case .duo(let game): duo?.play(game); return duo?.game != nil
        case .meet(let game): encounters.play(game); return encounters.game != nil
        case .party(let game): party.play(game); return party.game != nil
        case .spar(let species):
            guard let pet = pets.first(where: { $0.mind.species == species }), battle.spar(pet) else { return false }
            sparIn = 600
            return true
        case .rogue(let kind): return battle.release(kind)
        }
    }

    // MARK: Fights

    /// One more shock for somebody who is full already.
    private func charged(_ pet: PetBrain) -> Bool {
        guard !quietly, sparIn <= 0, presence.state != .typing, presence.state != .away, battle.canSpar(pet) else { return false }
        clear()
        guard start(.spar(pet.mind.species)) else { return false }
        note(.spar(pet.mind.species))
        return true
    }

    /// Sét Nhí is about to let a bug in: one time in three it is a machine.
    func foeTime() -> Bool {
        guard allowsRogues, !quietly, Int.random(in: 0..<3) == 0, let kind = nextRogue() else { return false }
        clear()
        guard battle.release(kind) else { return false }
        note(.rogue(kind))
        return true
    }

    private func nextRogue() -> Rogue.Kind? {
        guard battle.canFightRogue else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: today()) ?? 0, power = pets.map(\.mind.needs.energy).max() ?? 0
        // The boss wants everybody, well rested.
        if bossDay != day, pets.count > 1, power > 0.5, Int.random(in: 0..<3) == 0 { bossDay = day; return .clock }
        return Bool.random() ? .printer : .vacuum
    }

    // MARK: The user

    /// Somebody is glad.
    private func welcome(after seconds: Double) {
        guard !quietly else { return }
        if isBusy, seconds > 60 {
            caught()
            // Glad all the same, once the fur is in order.
            if seconds > 240 { gladIn = (2.6, seconds) }
            return
        }
        if seconds > 240 { greet(after: seconds) }
    }

    private func greet(after seconds: Double) {
        guard let pet = pets.filter(\.canGreet).max(by: { $0.mind.traits.clingy < $1.mind.traits.clingy }) else { return }
        clear()
        pet.greetReturn(after: seconds)
        pause = 14
    }

    /// Knows roughly when the user stops for the day.
    private func remark(_ slot: Int) {
        guard slot != remarkedSlot, habits.usuallyLeaves(at: slot), presence.state == .relaxed || presence.state == .typing, !isBusy, !quietly, let pet = pets.first(where: \.canPlay) else { return }
        remarkedSlot = slot
        pet.speak(pet.mind.species == .cat ? ["Giờ này mọi khi ông nghỉ rồi mà?", "Trễ rồi đó, đồ hầu."] : ["Giờ này sếp hay nghỉ rồi đó!", "Nghỉ tay thôi sếp ơi."])
    }

    /// The user is back in the middle of the mischief.
    private func caught() {
        clear()
        let guilty = pets.filter { $0.canGreet && $0.perch == nil }
        for pet in guilty { pet.lookInnocent() }
        guard let pet = guilty.randomElement() else { return }
        pet.speak(pet.mind.species == .cat ? ["Tụi tui có làm gì đâu.", "Sếp về sớm vậy? Tui đang... dọn nhà."] : ["Ủa sếp về hồi nào vậy?! Tụi em có làm gì đâu!", "Mèo bày ra đó! Em can rồi mà!"])
        pause = 14
    }

    // MARK: Little things

    /// One yawns, and soon the other one has to as well.
    private func spreadYawns(dt: Double) {
        if let left = yawnIn {
            yawnIn = left - dt
            guard left - dt <= 0 else { return }
            yawnIn = nil
            guard let next = pets.first(where: { $0 !== yawner && $0.canPlay }) else { return }
            next.run(.yawn)
            if Int.random(in: 0..<3) == 0 { next.speak(["Tại nó ngáp trước... oáp...", "Lây rồi... oáp..."]) }
        } else if now > yawnReady, pets.count > 1, let first = pets.first(where: { $0.trick == .yawn }) {
            yawner = first
            yawnReady = now + 100
            yawnIn = .random(in: 1.3...2.4)
        }
    }

    /// Somebody has a comment on what just happened, or even does something about it.
    func sense(_ moment: Wits.Moment) {
        guard !quietly else { return }
        if moment == .shaken {
            let quick = pets.filter { $0.canGreet && !$0.isAsleep }
            guard !battle.isOn, !quick.isEmpty else { return }
            clear()
            for (i, pet) in quick.enumerated() { pet.come(running: true, i == 0 ? Wits.lines(moment, for: pet.mind.species) : [], then: .love) }
            pause = max(pause, 8)
            return
        }
        guard !isBusy else { return }
        let free = pets.filter(\.canPlay)
        guard let pet = free.randomElement() else {
            // No pets around: Sét Nhí has a word for it too.
            if pets.isEmpty, robotIsFree, let line = Wits.lines(moment, for: .corgi).first { encounters.robot.speak([line.replacingOccurrences(of: "sếp", with: "bạn").replacingOccurrences(of: "Sếp", with: "Bạn")]) }
            return
        }
        let isCat = pet.mind.species == .cat
        pause = max(pause, 10)
        func does(_ trick: Trick) { pet.perform(trick, silent: true) }
        switch moment {
        case .marathon where party.canPlay(.gym): party.play(.gym); note(.party(.gym)); return
        case .hammered: does(isCat ? .groom : .balloon)
        case .mashed: does(isCat ? .roll : .poke)
        case .restless: does(.dizzy)
        case .offline: pet.run(isCat ? .groom : .sniff); pet.pop(.offline, size: 34, life: 2.4)
        case .online: does(.dance)
        case .callEnded: does(.stretch)
        case .crowded: does(isCat ? .groom : .dizzy)
        case .friday, .newYear: does(.dance); for other in free where other !== pet { other.perform(.twerk, silent: true) }; if moment == .newYear { pet.burst([.firework, .popper, .star], count: 10, speed: 230, size: 24) }
        case .yearEnd: does(isCat ? .groom : .dance); pet.pop(.popper, size: 32, life: 2)
        case .tet: does(.dance); pet.pop(.envelope, size: 32, life: 2.2)
        case .lunch: does(.beg)
        case .monday, .lateNight: does(.yawn)
        case .weekend: does(isCat ? .lounge : .beg)
        default: break
        }
        pet.speak(Wits.lines(moment, for: pet.mind.species))
    }
}

import Foundation

/// What the user is up to, worked out from signals the app has anyway: how many keys were pressed,
/// how long ago anything was touched, and whether some window fills a whole screen.
final class Presence {
    enum State: String { case relaxed, typing, idle, away, focusing, watching, calling }

    private(set) var state = State.relaxed
    /// Back after a longer absence, with how long it was in seconds.
    var onReturn: (Double) -> Void = { _ in }

    private var now = 0.0
    private var keys: [(time: Double, count: Int)] = []
    private var lastKey = 0.0
    private var awaySince: Double?
    private(set) var typingFor = 0.0            // seconds of work in one go

    /// The microphone is in use, see Senses.
    var isInCall = false
    /// Seconds since the user left.
    var awayFor: Double { awaySince.map { now - $0 } ?? 0 }

    func pressed(_ count: Int) { keys.append((now, count)); lastKey = now }

    /// `idle`: seconds since the last input of any kind. A full screen without any typing is a film or a talk;
    /// somebody who works in full screen keeps the company.
    func tick(dt: Double, idle: Double, isFocusing: Bool, hasFullScreen: Bool) {
        now += dt
        keys.removeAll { now - $0.time > 12 }
        let pressed = keys.reduce(0) { $0 + $1.count }
        typingFor = pressed > 0 ? typingFor + dt : max(0, typingFor - dt * 4)
        if idle > 180 {
            if awaySince == nil { awaySince = now - idle }
        } else if let since = awaySince, idle < 5 {
            awaySince = nil
            onReturn(now - since)
        }
        state = isFocusing ? .focusing : isInCall ? .calling : hasFullScreen && now - lastKey > 150 ? .watching : awaySince != nil ? .away : pressed > 7 ? .typing : idle > 50 ? .idle : .relaxed
    }

    /// Nobody may move about or say anything.
    var isQuiet: Bool { state == .focusing || state == .watching || state == .calling }
}

/// When the user tends to be at the computer: minutes per hour of the week, nothing else.
struct Habits: Codable, Equatable {
    private(set) var minutes = [Double](repeating: 0, count: 168)

    /// `weekday` 1...7 as in Calendar.
    static func slot(weekday: Int, hour: Int) -> Int { ((weekday - 1) * 24 + hour) % 168 }

    mutating func note(_ amount: Double, slot: Int) {
        guard minutes.indices.contains(slot) else { return }
        minutes[slot] += amount
        // Old habits fade, so that a new timetable is picked up within weeks.
        if minutes[slot] > 240 { for i in minutes.indices { minutes[i] *= 0.75 } }
    }

    private var peak: Double { minutes.max() ?? 0 }
    /// Enough seen to say anything.
    var isKnown: Bool { minutes.reduce(0, +) > 600 }

    /// 0 = never there at this time, 1 = as good as always.
    func activity(slot: Int) -> Double { peak < 30 ? 0 : min(1, minutes[((slot % 168) + 168) % 168] / (peak * 0.6)) }

    /// The user is usually gone from this hour on, though still there the hour before.
    func usuallyLeaves(at slot: Int) -> Bool { isKnown && activity(slot: slot - 1) > 0.5 && activity(slot: slot) < 0.25 }
}

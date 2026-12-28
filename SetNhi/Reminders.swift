import Foundation

/// Reminders the user sets, and breaks after sitting for a while. Survives restarts.
final class Reminders {
    struct Item: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var date: Date }

    private(set) var items: [Item] = [] { didSet { save() } }
    /// Minutes of active use between breaks, 0 = off.
    var breakEvery = 0 { didSet { if breakEvery != oldValue { active = 0 } } }
    private var active = 0.0
    private let defaults: UserDefaults?
    private static let key = "reminders"

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        if let data = defaults?.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Item].self, from: data) { items = saved }
    }

    func add(_ text: String, at date: Date) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        items = (items + [Item(text: text.isEmpty ? "Đến giờ rồi!" : String(text.prefix(80)), date: date)]).sorted { $0.date < $1.date }
    }

    func remove(_ id: UUID) { items.removeAll { $0.id == id } }

    /// What to say now. `idle`: seconds since the last key press or mouse movement.
    func due(now: Date, elapsed: Double, idle: Double) -> [RobotBrain.News] {
        var result: [RobotBrain.News] = []
        for item in items where item.date <= now {
            let late = now.timeIntervalSince(item.date) > 120
            result.append(.init(id: "note:\(item.id)", app: "", count: nil, text: item.text + (late ? " (trễ chút xíu)" : "")))
        }
        if !result.isEmpty { items.removeAll { $0.date <= now } }
        guard breakEvery > 0 else { return result }
        if idle > 300 { active = 0 } else if idle < 60 { active += elapsed }
        if active >= Double(breakEvery) * 60 {
            active = 0
            result.append(.init(id: "break", app: "", count: nil, text: ["Ngồi \(breakEvery) phút rồi, đứng dậy vươn vai nào!", "\(breakEvery) phút rồi đó, uống miếng nước đi bạn!", "Nghỉ mắt chút đi, nhìn ra xa 20 giây nha!"].randomElement()!))
        }
        return result
    }

    private func save() { if let data = try? JSONEncoder().encode(items) { defaults?.set(data, forKey: Self.key) } }
}

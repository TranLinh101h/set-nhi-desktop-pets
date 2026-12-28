import AppKit

/// Notices new notifications through the red badges apps put on their Dock icons. macOS hands these
/// out without any permission; titles and contents of notifications are never read.
@MainActor
final class BadgeWatcher {
    /// All unread apps, and those that just got something new.
    var onChange: ([RobotBrain.News], [RobotBrain.News]) -> Void = { _, _ in }
    private(set) var unread: [RobotBrain.News] = []
    private var labels: [String: String]?       // nil until the first look, which is not news
    private var timer: Timer?
    private var isLooking = false
    private let queue = DispatchQueue(label: "badges", qos: .utility)

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        look()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        labels = nil
        unread = []
    }

    private func look() {
        guard !isLooking else { return }
        isLooking = true
        queue.async { [weak self] in
            let text = Self.listing()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isLooking = false
                    if let text, self.timer != nil { self.compare(Self.parse(text)) }
                }
            }
        }
    }

    func compare(_ found: [(id: String, name: String, label: String)]) {
        let own = Bundle.main.bundleIdentifier
        let list = found.filter { $0.id != own && !$0.label.isEmpty }
        let news = list.map { RobotBrain.News(id: $0.id, app: $0.name, count: Int($0.label.filter(\.isNumber))) }
        var fresh: [RobotBrain.News] = []
        if let labels {
            for (item, entry) in zip(list, news) where labels[item.id] != item.label {
                // Fewer unread means the user is reading, not that something arrived.
                if let before = labels[item.id].flatMap({ Int($0.filter(\.isNumber)) }), let count = entry.count, count <= before { continue }
                fresh.append(entry)
            }
        }
        labels = Dictionary(list.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })
        guard news != unread || !fresh.isEmpty else { return }
        unread = news
        onChange(news, fresh)
    }

    nonisolated static func listing() -> String? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        task.arguments = ["-all", "list"]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return task.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }

    /// One line per app that has a badge entry, possibly an empty one.
    nonisolated static func parse(_ text: String) -> [(id: String, name: String, label: String)] {
        func value(_ key: String, in line: Substring) -> String? {
            guard let start = line.range(of: key) else { return nil }
            let rest = line[start.upperBound...]
            return rest.firstIndex(of: "\"").map { String(rest[..<$0]) }
        }
        return text.split(separator: "\n").compactMap { line in
            guard line.contains("\"StatusLabel\"="), let label = value("\"StatusLabel\"={ \"label\"=\"", in: line),
                  let id = value("\"CFBundleIdentifier\"=\"", in: line) else { return nil }
            return (id, value("\"LSDisplayName\"=\"", in: line) ?? id, label.trimmingCharacters(in: .whitespaces))
        }
    }
}

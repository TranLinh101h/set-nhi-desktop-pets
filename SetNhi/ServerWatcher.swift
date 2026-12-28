import Foundation

/// Knows which development servers run on this Mac: port, program and project folder.
@MainActor
final class ServerWatcher {
    struct Server: Equatable, Identifiable {
        var port: Int, pid: Int, project: String
        var id: String { "\(port)-\(pid)" }
    }
    enum Event: Equatable { case started(Server), stopped(Server), clash(port: Int, names: [String]) }

    var onChange: ([Server], [Event]) -> Void = { _, _ in }
    private(set) var servers: [Server] = []
    private var isFirst = true
    private var missing: [String: Int] = [:]
    private var clashes: Set<Int> = []
    private var timer: Timer?
    private var isLooking = false
    private let queue = DispatchQueue(label: "servers", qos: .utility)

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 12, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        look()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        servers = []
        missing = [:]
        clashes = []
        isFirst = true
        onChange([], [])
    }

    private func look() {
        guard !isLooking else { return }
        isLooking = true
        queue.async { [weak self] in
            let found = Self.scan()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isLooking = false
                    if let found, self.timer != nil { self.compare(found) }
                }
            }
        }
    }

    func compare(_ found: [Server]) {
        var events: [Event] = [], next = found
        // A restart keeps the port and the project; that is not news.
        func same(_ a: Server, _ b: Server) -> Bool { a.port == b.port && a.project == b.project }
        for old in servers where !found.contains(where: { same($0, old) }) {
            let key = "\(old.port)-\(old.project)"
            missing[key, default: 0] += 1
            // Gone twice in a row, so it is not just reloading.
            if missing[key]! >= 2 { missing[key] = nil; events.append(.stopped(old)) } else { next.append(old) }
        }
        for server in found {
            missing["\(server.port)-\(server.project)"] = nil
            if !isFirst, !servers.contains(where: { same($0, server) }) { events.append(.started(server)) }
        }
        let crowded = Dictionary(grouping: found, by: \.port).mapValues { Array(Set($0.map(\.project))).sorted() }.filter { $0.value.count > 1 }
        for (port, names) in crowded where !clashes.contains(port) { events.append(.clash(port: port, names: names)) }
        clashes = Set(crowded.keys)
        isFirst = false
        next.sort { ($0.port, $0.project) < ($1.port, $1.project) }
        guard next != servers || !events.isEmpty else { return }
        servers = next
        onChange(next, events)
    }

    // MARK: lsof

    nonisolated static let programs = ["node", "python", "ruby", "php", "dart", "java", "bun", "deno", "go", "uvicorn", "gunicorn", "nginx", "beam.smp", "next-server"]

    nonisolated static func scan() -> [Server]? {
        guard let text = run(["-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-u", NSUserName(), "-F", "pcn"]) else { return nil }
        let open = parse(text)
        guard !open.isEmpty else { return [] }
        let folders = parseFolders(run(["-a", "-p", Set(open.map { String($0.pid) }).joined(separator: ","), "-d", "cwd", "-F", "pn"]) ?? "")
        return open.map { Server(port: $0.port, pid: $0.pid, project: name(folders[$0.pid], program: $0.program)) }
    }

    nonisolated static func parse(_ text: String) -> [(pid: Int, program: String, port: Int)] {
        var pid = 0, program = "", result: [(pid: Int, program: String, port: Int)] = []
        for line in text.split(separator: "\n") {
            let value = String(line.dropFirst())
            switch line.first {
            case "p": pid = Int(value) ?? 0
            case "c": program = value
            case "n":
                let low = program.lowercased()
                guard programs.contains(where: { low == $0 || ($0.count > 3 && low.hasPrefix($0)) }), let port = value.split(separator: ":").last.flatMap({ Int($0) }), port >= 1024, port < 49_152,
                      !result.contains(where: { $0.pid == pid && $0.port == port }) else { continue }
                result.append((pid, program, port))
            default: break
            }
        }
        return result
    }

    nonisolated static func parseFolders(_ text: String) -> [Int: String] {
        var pid = 0, result: [Int: String] = [:]
        for line in text.split(separator: "\n") {
            if line.first == "p" { pid = Int(line.dropFirst()) ?? 0 } else if line.first == "n" { result[pid] = String(line.dropFirst()) }
        }
        return result
    }

    /// The project's folder; for its backend or frontend part, the folder above.
    nonisolated static func name(_ folder: String?, program: String) -> String {
        guard let folder, folder != "/", folder != NSHomeDirectory() else { return program }
        let parts = folder.split(separator: "/").map(String.init)
        guard let last = parts.last else { return program }
        return ["backend", "frontend", "server", "client", "app", "web", "api", "src"].contains(last.lowercased()) && parts.count > 1 ? parts[parts.count - 2] : last
    }

    private nonisolated static func run(_ arguments: [String]) -> String? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()                    // exits with 1 when nothing matches
        return String(decoding: data, as: UTF8.self)
    }
}

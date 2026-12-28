import AppKit
import IOKit.ps

/// Notices what the user does on the Mac, using only signals that need no privacy permission:
/// counters (how many keys, never which), pasteboard change counts and types (never contents),
/// and public workspace and power notifications.
@MainActor
final class SystemWatcher: NSObject {
    /// Raw inputs, replaceable in tests.
    struct Signals {
        var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
        var dragChange: () -> Int = { NSPasteboard(name: .drag).changeCount }
        var dragHasFiles: () -> Bool = {
            let types = NSPasteboard(name: .drag).types ?? []
            return types.contains { [.fileURL, NSPasteboard.PasteboardType("NSFilenamesPboardType"),
                                     NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-url")].contains($0) }
        }
        var copyChange: () -> Int = { NSPasteboard.general.changeCount }
        var keyCount: () -> Int = { Int(CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown)) }
    }

    var onEvent: (Happening) -> Void = { _ in }
    private let signals: Signals

    private var dragBaseline = 0
    private var drag: Bool?                     // files? while a drag session is running
    private var copyCount = 0
    private var keyCount = 0
    private var slowCheckAt = 0.0
    private var scrolled: CGFloat = 0
    private var scrollStart = 0.0
    private var quietUntil: [String: Double] = [:]
    private var onPower: Bool?
    private var warnedLowBattery = false
    private var cpuTicks: (busy: UInt64, total: UInt64)?
    private var busySince: Double?
    private var scrollMonitor: Any?

    init(signals: Signals = Signals()) {
        self.signals = signals
        super.init()
        dragBaseline = signals.dragChange()
        copyCount = signals.copyChange()
        keyCount = signals.keyCount()
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appOpened), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appClosed), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(diskAdded), name: NSWorkspace.didMountNotification, object: nil)
        center.addObserver(self, selector: #selector(diskRemoved), name: NSWorkspace.didUnmountNotification, object: nil)
        center.addObserver(self, selector: #selector(wokeUp), name: NSWorkspace.didWakeNotification, object: nil)
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let amount = abs(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 1 : 12)
            MainActor.assumeIsolated { self?.scroll(amount, now: CACurrentMediaTime()) }
        }
    }

    /// Called on every tick of the animation loop.
    func poll(now: Double) {
        pollDrag()
        let keys = signals.keyCount()
        if keys > keyCount { onEvent(.keys(keys - keyCount)) }
        keyCount = keys
        guard now >= slowCheckAt else { return }
        slowCheckAt = now + 0.4
        let copies = signals.copyChange()
        if copies != copyCount { copyCount = copies; onEvent(.copied) }
        checkPower()
        checkCPU(now: now)
    }

    private func pollDrag() {
        if signals.isMouseDown() {
            // A drag session writes to the drag pasteboard after the button went down.
            guard drag == nil, signals.dragChange() != dragBaseline else { return }
            let files = signals.dragHasFiles()
            drag = files
            onEvent(.dragStarted(files: files))
        } else {
            if let files = drag { drag = nil; onEvent(.dragEnded(files: files)) }
            dragBaseline = signals.dragChange()
        }
    }

    func scroll(_ amount: CGFloat, now: Double) {
        if now - scrollStart > 2.5 { scrollStart = now; scrolled = 0 }
        scrolled += amount
        if scrolled > 9_000, allow("scroll", every: 40, now: now) { scrolled = 0; onEvent(.scrolledWildly) }
    }

    private func allow(_ topic: String, every interval: Double, now: Double) -> Bool {
        if let until = quietUntil[topic], now < until { return false }
        quietUntil[topic] = now + interval
        return true
    }

    // MARK: Workspace

    private func application(_ note: Notification) -> NSRunningApplication? {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        return app?.activationPolicy == .regular ? app : nil
    }

    @objc private func appOpened(_ note: Notification) {
        guard let app = application(note), let name = app.localizedName else { return }
        onEvent(.appOpened(Self.kind(of: app.bundleIdentifier ?? "", name: name), name))
    }

    @objc private func appClosed(_ note: Notification) {
        guard let name = application(note)?.localizedName else { return }
        onEvent(.appClosed(name))
    }

    @objc private func diskAdded(_ note: Notification) {
        guard allow("disk", every: 5, now: CACurrentMediaTime()) else { return }
        onEvent(.diskAdded(note.userInfo?[NSWorkspace.localizedVolumeNameUserInfoKey] as? String ?? "mới"))
    }

    @objc private func diskRemoved() { onEvent(.diskRemoved) }
    @objc private func wokeUp() { onEvent(.wokeUp) }

    static func kind(of bundle: String, name: String) -> AppKind {
        let id = (bundle + " " + name).lowercased()
        let table: [(AppKind, [String])] = [
            (.music, ["spotify", "com.apple.music", "zing", "garageband", "soundcloud", "vlc"]),
            (.chat, ["zalo", "messenger", "telegram", "whatsapp", "discord", "slack", "mobilesms", "facetime", "viber", "teams"]),
            (.game, ["steam", "minecraft", "roblox", "epicgames", "com.riotgames", "chess"]),
            (.art, ["figma", "photoshop", "illustrator", "blender", "sketch", "canva", "procreate", "lightroom", "premiere", "aftereffects", "capcut", "finalcut"]),
            (.code, ["xcode", "vscode", "visual studio", "jetbrains", "cursor", "todesktop", "sublime", "terminal", "iterm", "warp", "android.studio", "docker"]),
            (.office, ["microsoft.word", "microsoft.excel", "microsoft.powerpoint", "microsoft.outlook", "keynote", "iwork", "notion", "com.apple.mail"]),
            (.browser, ["safari", "chrome", "firefox", "edgemac", "brave", "opera", "coccoc", "thebrowser", "chromium"])]
        return table.first { $0.1.contains { id.contains($0) } }?.0 ?? .other
    }

    // MARK: Power and load

    private func checkPower() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef], let source = list.first,
              let battery = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any] else { return }
        let plugged = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        if let before = onPower, before != plugged { onEvent(plugged ? .pluggedIn : .unplugged) }
        onPower = plugged
        let level = battery[kIOPSCurrentCapacityKey] as? Int ?? 100
        if plugged { warnedLowBattery = false }
        else if level <= 15, !warnedLowBattery { warnedLowBattery = true; onEvent(.batteryLow) }
    }

    private func checkCPU(now: Double) {
        var load = host_cpu_load_info()
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size) }
        }
        guard result == KERN_SUCCESS else { return }
        let t = load.cpu_ticks, busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), total = busy + UInt64(t.2)
        defer { cpuTicks = (busy, total) }
        guard let last = cpuTicks, total > last.total, busy >= last.busy else { return }
        let hot = Double(busy - last.busy) / Double(total - last.total) > 0.85
        if !hot { busySince = nil } else if busySince == nil { busySince = now }
        if let since = busySince, now - since > 12, allow("cpu", every: 600, now: now) { onEvent(.busyMachine) }
    }
}

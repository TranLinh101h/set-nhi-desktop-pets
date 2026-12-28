import AppKit
import ApplicationServices

/// Notices presses of the Delete key and finds the text that vanishes, so the robot can shoot it.
/// macOS only allows this with the Accessibility permission, which the user grants in System Settings.
/// Every other key is dropped at once, and only positions on screen are asked for, never the text.
@MainActor
final class DeleteWatcher {
    struct Hit { var point: CGPoint; var lineHeight: CGFloat; var isBig: Bool }

    var onDelete: (Hit) -> Void = { _ in }
    private var monitors: [Any] = []
    private var isLooking = false
    private var last: (hit: Hit, at: Double)?
    /// Where the user last clicked, i.e. put the caret, for apps that do not reveal it.
    private var click: (point: CGPoint, pid: pid_t)?
    private let queue = DispatchQueue(label: "caret", qos: .userInteractive)

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the system's own request; the user decides there.
    static func ask() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// Safe to call often: starts as soon as the permission is there.
    func update(wanted: Bool) {
        if wanted, Self.isAllowed {
            guard monitors.isEmpty else { return }
            let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 51 || event.keyCode == 117 else { return }
                let big = !event.modifierFlags.intersection([.command, .option]).isEmpty, forward = event.keyCode == 117, held = event.isARepeat
                MainActor.assumeIsolated { self?.pressed(big: big, forward: forward, held: held) }
            }
            let clicks = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let app = NSWorkspace.shared.frontmostApplication else { return }
                    self?.click = (NSEvent.mouseLocation, app.processIdentifier)
                }
            }
            monitors = [keys, clicks].compactMap { $0 }
            // Asked early, so that already the first shot is on target.
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appCameForward), name: NSWorkspace.didActivateApplicationNotification, object: nil)
            appCameForward()
        } else if !monitors.isEmpty {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
            NSWorkspace.shared.notificationCenter.removeObserver(self)
            ElectronHelp.release()
        }
    }

    @objc private func appCameForward() {
        guard let app = NSWorkspace.shared.frontmostApplication, let url = app.bundleURL else { return }
        let pid = app.processIdentifier
        queue.async { ElectronHelp.ask(pid: pid, bundle: url) }
    }

    private func pressed(big: Bool, forward: Bool, held: Bool) {
        // One question at a time; a slow app must not pile up work.
        guard !isLooking else {
            if held, let last, CACurrentMediaTime() - last.at < 0.25 { onDelete(last.hit) }
            return
        }
        isLooking = true
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        let guess = click.flatMap { $0.pid == pid ? $0.point : nil } ?? NSEvent.mouseLocation
        let desk = Caret.Desk(top: NSScreen.screens.first?.frame.maxY ?? 0, screens: NSScreen.screens.map(\.frame))
        queue.async { [weak self] in
            let aim = Self.aim(forward: forward, held: held, big: big, guess: guess) { Caret.find(on: desk) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isLooking = false
                    guard let aim else { return }
                    let hit = Hit(point: aim.point, lineHeight: aim.lineHeight, isBig: big)
                    self.last = (hit, CACurrentMediaTime())
                    self.onDelete(hit)
                }
            }
        }
    }

    /// Looks until the caret has moved, then aims at the middle of what was between its old and new place.
    nonisolated static func aim(forward: Bool, held: Bool, big: Bool, guess: CGPoint, pause: () -> Void = { usleep(12_000) }, look: () -> Caret.Found) -> (point: CGPoint, lineHeight: CGFloat)? {
        let before = look()
        if case .notText = before { return nil }
        var after = before
        // Apps need a moment to delete. A held key is followed at once; the caret runs along anyway.
        for _ in 0..<(held ? 1 : 8) {
            pause()
            after = look()
            if case .caret(let a) = before, case .caret(let b) = after, abs(a.minX - b.minX) < 0.5, abs(a.minY - b.minY) < 0.5 { continue }
            if case .unknown = after { continue }
            break
        }
        switch after {
        case .notText: return nil
        case .unknown: return (guess, 18)
        case .field(let frame):
            // The place clicked, when it is in this field; else its beginning.
            return frame.insetBy(dx: -4, dy: -4).contains(guess) ? (guess, 18) : (CGPoint(x: min(frame.minX + 12, frame.midX), y: frame.height < 60 ? frame.midY : frame.maxY - 14), 18)
        case .caret(let now):
            var x = now.minX + now.height * 0.22        // the caret did not move: right behind it
            if case .caret(let old) = before, !forward, abs(old.midY - now.midY) < now.height * 0.5, old.minX > now.minX { x = (old.minX + now.minX) / 2 }
            return (CGPoint(x: x, y: now.midY), now.height)
        }
    }
}

/// Asks the focused app where its caret is.
enum Caret {
    struct Desk { var top: CGFloat; var screens: [CGRect] }
    /// Rectangles in AppKit coordinates (y up); a caret has no width.
    enum Found: Equatable { case caret(CGRect), field(CGRect), notText, unknown }

    static func find(on desk: Desk) -> Found {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        guard let focused = value(system, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .unknown }
        return locate(focused as! AXUIElement, on: desk)
    }

    static func locate(_ element: AXUIElement, on desk: Desk) -> Found {
        AXUIElementSetMessagingTimeout(element, 0.12)
        var list: CFArray?
        AXUIElementCopyAttributeNames(element, &list)
        let names = Set(list as? [String] ?? []), role = value(element, kAXRoleAttribute) as? String ?? ""
        let isField = ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role)
        guard isField || names.contains(kAXSelectedTextRangeAttribute) || names.contains("AXSelectedTextMarkerRange") else {
            return role.isEmpty || role == "AXWebArea" ? .unknown : .notText
        }
        let box = frame(element).flatMap { onDesk($0, desk) }
        if names.contains(kAXSelectedTextRangeAttribute), let rect = textCaret(element, within: box, on: desk) { return .caret(rect) }
        // Code editors keep a tiny hidden field right at the caret.
        if let box, box.width <= 30, box.height >= 6, box.height <= 60 { return .caret(CGRect(x: box.minX, y: box.minY, width: 0, height: box.height)) }
        if names.contains("AXSelectedTextMarkerRange"), let rect = markerCaret(element).flatMap({ onDesk(slim($0), desk) }), fits(rect, box) { return .caret(rect) }
        return box.map(Found.field) ?? .unknown
    }

    /// Web pages give a real caret (thin) or, for an empty field, the whole line: then it is at the beginning.
    static func slim(_ r: CGRect) -> CGRect { CGRect(x: r.width <= 24 ? r.maxX : r.minX, y: r.minY, width: 0, height: r.height) }

    /// From Quartz (y down) to AppKit (y up); nil when the app answered nonsense.
    static func onDesk(_ r: CGRect, _ desk: Desk) -> CGRect? {
        guard r.height >= 4, r.width >= 0, r.minX.isFinite, r.minY.isFinite, r.height.isFinite, r.width.isFinite, r.minX != 0 || r.minY != 0 else { return nil }
        let flipped = CGRect(x: r.minX, y: desk.top - r.maxY, width: r.width, height: r.height)
        return desk.screens.contains { $0.insetBy(dx: -1, dy: -1).intersects(flipped.insetBy(dx: -0.5, dy: 0)) } ? flipped : nil
    }

    /// A caret is no taller than a big headline and lies in its field.
    private static func fits(_ r: CGRect, _ box: CGRect?) -> Bool { r.height < 160 && (box.map { $0.insetBy(dx: -24, dy: -24).contains(CGPoint(x: r.minX, y: r.midY)) } ?? true) }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    private static func bounds(_ element: AXUIElement, _ name: String, _ argument: CFTypeRef) -> CGRect? {
        var result: CFTypeRef?, rect = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(element, name as CFString, argument, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID(), AXValueGetValue(result as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }

    private static func textCaret(_ element: AXUIElement, within box: CGRect?, on desk: Desk) -> CGRect? {
        guard let selection = value(element, kAXSelectedTextRangeAttribute), CFGetTypeID(selection) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue, .cfRange, &range), range.location >= 0, range.location < 50_000_000 else { return nil }
        // The left edge of the character at the caret, else the right edge of the one before it.
        // The empty range comes last: AppKit's own text views place it one line too high.
        for (start, length, atEnd) in [(range.location, 1, false), (range.location - 1, 1, true), (range.location, 0, true)] where start >= 0 {
            var candidate = CFRange(location: start, length: length)
            guard let argument = AXValueCreate(.cfRange, &candidate), let raw = bounds(element, kAXBoundsForRangeParameterizedAttribute, argument), let rect = onDesk(raw, desk) else { continue }
            let caret = CGRect(x: atEnd && rect.width < 200 ? rect.maxX : rect.minX, y: rect.minY, width: 0, height: rect.height)
            if fits(caret, box) { return caret }
        }
        return nil
    }

    /// Web pages in Safari and Chrome, chat boxes in Electron apps.
    private static func markerCaret(_ element: AXUIElement) -> CGRect? {
        value(element, "AXSelectedTextMarkerRange").flatMap { bounds(element, "AXBoundsForTextMarkerRange", $0) }
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        guard let p = value(element, kAXPositionAttribute), let s = value(element, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }
}

/// Electron apps (Zalo, chat and note apps...) describe their text fields only after being asked to.
enum ElectronHelp {
    private static let lock = NSLock()
    private static var asked: Set<pid_t> = []

    static func ask(pid: pid_t, bundle: URL) {
        guard FileManager.default.fileExists(atPath: bundle.path + "/Contents/Frameworks/Electron Framework.framework"), mayAsk(bundle) else { return }
        lock.lock()
        defer { lock.unlock() }
        guard asked.insert(pid).inserted else { return }
        set(pid, kCFBooleanTrue)
    }

    /// Leaves the apps as they were.
    static func release() {
        lock.lock()
        defer { lock.unlock() }
        asked.forEach { set($0, kCFBooleanFalse) }
        asked = []
    }

    private static func set(_ pid: pid_t, _ value: CFBoolean) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, value)
    }

    /// VS Code and its relatives take the question for a screen reader and change how the editor works,
    /// unless "editor.accessibilitySupport" is "off". Then, and only then, they are asked too.
    static func mayAsk(_ bundle: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Resources/app/product.json")),
              let product = try? JSONSerialization.jsonObject(with: data) as? [String: Any], product["dataFolderName"] != nil, let name = product["nameShort"] as? String else { return true }
        let settings = home.appendingPathComponent("Library/Application Support/\(name)/User/settings.json")
        guard let text = try? String(contentsOf: settings, encoding: .utf8) else { return false }
        return text.range(of: #"(?m)^[^/\n]*"editor\.accessibilitySupport"\s*:\s*"off""#, options: .regularExpression) != nil
    }
}

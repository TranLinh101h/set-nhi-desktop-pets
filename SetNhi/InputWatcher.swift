import AppKit
import ApplicationServices

/// Finds the places where the user types, so that nobody gets in the way.
/// With the Accessibility permission macOS names the text fields. Without it they are worked out from clicks,
/// the shape of the mouse pointer, and how many keys were pressed. Only positions are asked for, never the text.
@MainActor
final class InputWatcher {
    var onChange: ([Field]) -> Void = { _ in }
    private(set) var fields: [Field] = []
    /// Windows of this app with something to type in.
    var ownWindows: () -> [CGRect] = { [] }
    /// Whether somebody stands around a point.
    var isTaken: (CGPoint) -> Bool = { _ in false }

    private var memory = FieldMemory()
    private var windows: [FieldMemory.Window] = []
    private(set) var bars: [CGRect] = []  // Spotlight and the like: a field and little else
    private var monitor: Any?
    private var isAsking = false, asksAgain = false
    private var scannedAt: [Int: Double] = [:]
    private var isChanged = false               // the user clicked or came from another app
    private var typedAt = -100.0, askedAt = -100.0
    private let queue = DispatchQueue(label: "fields", qos: .userInitiated)
    private var now: Double { CACurrentMediaTime() }

    func update(wanted: Bool) {
        if wanted, monitor == nil {
            // Clicks need no permission.
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                let isDown = event.type == .leftMouseDown
                MainActor.assumeIsolated { self?.clicked(isDown: isDown) }
            }
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appCameForward), name: NSWorkspace.didActivateApplicationNotification, object: nil)
            appCameForward()
        } else if !wanted, let old = monitor {
            NSEvent.removeMonitor(old)
            monitor = nil
            NSWorkspace.shared.notificationCenter.removeObserver(self)
            memory = FieldMemory()
            publish()
        }
    }

    /// The windows on the screen, front to back. Fields move along with them.
    func sees(_ windows: [FieldMemory.Window], bars: [CGRect]) {
        guard monitor != nil else { return }
        self.windows = windows
        self.bars = bars
        publish()
        // Fields grow, and the user moves on with the keyboard.
        if now - askedAt > (now - typedAt < 4 ? 1.1 : 4) { ask() }
    }

    func typed(_ count: Int) {
        guard monitor != nil else { return }
        let starts = now - typedAt > 2
        typedAt = now
        memory.type(count, in: windows, now: now)
        publish()
        if starts { ask() }
    }

    private func clicked(isDown: Bool) {
        if isDown {
            // Better one step aside too many than to wait for the first letter.
            let p = NSEvent.mouseLocation
            memory.click(at: p, isText: Self.pointerIsText == true || isTaken(p), in: windows, now: now)
            publish()
        } else {
            isChanged = true
            for delay in [0.05, 0.45] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.ask() } }
        }
    }

    @objc private func appCameForward() {
        guard DeleteWatcher.isAllowed, let app = NSWorkspace.shared.frontmostApplication, let url = app.bundleURL else { return }
        let pid = app.processIdentifier
        queue.async { ElectronHelp.ask(pid: pid, bundle: url) }
        isChanged = true
        for delay in [0.25, 1.2] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.ask() } }
    }

    private func publish() {
        var next = monitor == nil ? [] : memory.fields(in: windows, now: now)
        if monitor != nil { next += (bars + ownWindows()).map { Field(frame: $0, caret: nil) } }
        // Not for every pixel a field grows.
        let isSame = next.count == fields.count && zip(next, fields).allSatisfy { a, b in
            abs(a.frame.minX - b.frame.minX) < 3 && abs(a.frame.minY - b.frame.minY) < 3 && abs(a.frame.maxX - b.frame.maxX) < 3 && abs(a.frame.maxY - b.frame.maxY) < 3
                && abs((a.caret?.y ?? 0) - (b.caret?.y ?? 0)) < 24 }
        guard !isSame else { return }
        fields = next
        onChange(next)
    }

    // MARK: Asking macOS

    private func ask() {
        guard monitor != nil, DeleteWatcher.isAllowed else { return }
        guard !isAsking else { asksAgain = true; return }
        isAsking = true
        askedAt = now
        let desk = Caret.Desk(top: NSScreen.screens.first?.frame.maxY ?? 0, screens: NSScreen.screens.map(\.frame))
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier, window = windows.first?.id ?? 0
        // The other fields of a window, before the user gets to them. That takes longer, so not often.
        let scans = now - (scannedAt[window] ?? -100) > (isChanged ? 5 : 60)
        if scans { isChanged = false; scannedAt[window] = now; if scannedAt.count > 60 { scannedAt = [window: now] } }
        queue.async { [weak self] in
            let focused = FieldFinder.focused(on: desk)
            let others: (fields: [CGRect], isComplete: Bool) = scans ? front.map { FieldFinder.all(in: $0, on: desk) } ?? ([], true) : ([], true)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.monitor != nil else { return }
                    self.isAsking = false
                    for frame in others.fields { self.memory.saw(frame, caret: nil, in: self.windows, now: self.now) }
                    if !others.isComplete { self.isChanged = true }     // once more in a while
                    switch focused {
                    case .field(let frame, let caret): self.memory.saw(frame, caret: caret, in: self.windows, now: self.now)
                    case .notText: self.memory.isNoText(in: window)
                    case .unknown: break
                    }
                    if case .field = focused {} else if self.now - self.typedAt < 1.5 { self.memory.typesUnseen(in: self.windows, now: self.now) }
                    self.publish()
                    if self.asksAgain { self.asksAgain = false; self.ask() }
                }
            }
        }
    }

    // MARK: The pointer

    private static let textPointer = signature(of: .iBeam)
    /// Whether the mouse pointer is the one for text right now; nil when macOS does not tell.
    static var pointerIsText: Bool? {
        guard let now = NSCursor.currentSystem.flatMap(signature), let text = textPointer else { return nil }
        return now == text
    }
    private static func signature(of cursor: NSCursor) -> String? {
        let size = cursor.image.size, spot = cursor.hotSpot
        guard size.width > 0, size.height > 0 else { return nil }
        // Relative, because the pointer may be enlarged in the system settings.
        return String(format: "%.2f %.2f %.2f", size.width / size.height, spot.x / size.width, spot.y / size.height)
    }
}

/// Asks apps where their text fields are.
enum FieldFinder {
    enum Found: Equatable { case field(CGRect, caret: CGPoint?), notText, unknown }
    private static let roles: Set<String> = ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"]

    static func focused(on desk: Caret.Desk) -> Found {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        guard let focused = Caret.value(system, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .unknown }
        let element = focused as! AXUIElement
        // A page or a window as a whole is not a field, even if text can be selected in it.
        if ["AXWebArea", "AXWindow", "AXScrollArea"].contains(Caret.value(element, kAXRoleAttribute) as? String ?? "") { return .notText }
        switch Caret.locate(element, on: desk) {
        case .notText: return .notText
        case .unknown: return .unknown
        case .field: return surroundings(of: element, on: desk).map { .field($0, caret: nil) } ?? .unknown
        case .caret(let rect):
            let caret = CGPoint(x: rect.midX, y: rect.midY)
            guard let frame = surroundings(of: element, on: desk), frame.width > 60 else {
                // Code editors only tell where the caret is.
                return .field(CGRect(x: rect.minX - 260, y: rect.midY - 70, width: 640, height: 140), caret: caret)
            }
            return .field(frame, caret: caret)
        }
    }

    /// The field with its frame and buttons: what looks like one box to the user.
    private static func surroundings(of element: AXUIElement, on desk: Caret.Desk) -> CGRect? {
        guard var frame = Caret.frame(element), frame.width > 4, frame.height > 4 else { return nil }
        let inner = frame
        var next = element, isNative = false
        for step in 0..<12 {
            guard let up = Caret.value(next, kAXParentAttribute), CFGetTypeID(up) == AXUIElementGetTypeID() else { break }
            next = up as! AXUIElement
            let role = Caret.value(next, kAXRoleAttribute) as? String
            // Whatever comes above a web page belongs to the browser.
            if role == "AXWebArea" { break }
            guard let outer = Caret.frame(next), outer.width > 4, outer.height > 4 else { continue }
            if role == "AXScrollArea" {
                // A long text is only visible in part.
                isNative = true
                let seen = frame.intersection(outer)
                if !seen.isNull, seen.height > 8 { frame = seen }
                continue
            }
            guard step < 7, outer.insetBy(dx: -2, dy: -2).contains(frame), outer.width <= inner.width + 240, outer.height <= min(inner.height, frame.height) + 130, outer.height < 380 else { continue }
            frame = outer
        }
        // Web pages keep quiet about the box they draw around a message, with its row of buttons below.
        if !isNative, frame.height < inner.height + 24, inner.height < 260, inner.width > 220, Caret.value(element, kAXRoleAttribute) as? String == "AXTextArea" {
            frame = frame.union(CGRect(x: inner.minX - 10, y: inner.minY - 8, width: inner.width + 20, height: inner.height + 58))
        }
        return Caret.onDesk(frame.insetBy(dx: -8, dy: -8), desk)
    }

    /// Every text field in the front window of an app that can be found in a moment, and whether that was enough time.
    static func all(in pid: pid_t, on desk: Caret.Desk, within limit: Double = 0.5) -> (fields: [CGRect], isComplete: Bool) {
        let app = AXUIElementCreateApplication(pid), start = CACurrentMediaTime()
        AXUIElementSetMessagingTimeout(app, 0.1)
        guard let window = Caret.value(app, kAXFocusedWindowAttribute), CFGetTypeID(window) == AXUIElementGetTypeID(),
              let bounds = Caret.frame(window as! AXUIElement) else { return ([], true) }
        var queue = [window as! AXUIElement], next = 0, found: [CGRect] = []
        func add(_ element: AXUIElement) {
            guard found.count < 12, let inner = Caret.frame(element), inner.height > 8, inner.width > 40, bounds.intersects(inner),
                  inner.height < bounds.height * 0.4 || inner.width < bounds.width * 0.4, let box = surroundings(of: element, on: desk) else { return }
            found.append(box)
        }
        while next < queue.count, next < 500 {
            guard CACurrentMediaTime() - start < limit else { return (found, false) }
            let element = queue[next]
            next += 1
            AXUIElementSetMessagingTimeout(element, 0.1)
            let role = Caret.value(element, kAXRoleAttribute) as? String ?? ""
            if roles.contains(role) { add(element); continue }
            if role == "AXWebArea", let fields = search(element) { fields.forEach(add); continue }
            if ["AXMenuBar", "AXStaticText", "AXImage", "AXButton", "AXScrollBar"].contains(role) { continue }
            queue += (Caret.value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).prefix(80)
        }
        return (found, true)
    }

    /// Web pages find their fields themselves.
    private static func search(_ page: AXUIElement) -> [AXUIElement]? {
        let question: [String: Any] = ["AXSearchKey": "AXTextFieldSearchKey", "AXDirection": "AXDirectionNext", "AXResultsLimit": 10, "AXImmediateDescendantsOnly": false]
        var answer: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(page, "AXUIElementsForSearchPredicate" as CFString, question as CFDictionary, &answer) == .success else { return nil }
        return answer as? [AXUIElement]
    }
}

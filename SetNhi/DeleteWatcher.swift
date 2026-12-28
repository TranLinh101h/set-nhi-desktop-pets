import AppKit
import ApplicationServices

/// Notices presses of the Delete key and finds the text caret, so the robot can shoot there.
/// macOS only allows this with the Accessibility permission, which the user grants in System Settings.
/// Every other key is dropped at once, and only the caret's place on screen is asked for, never the text.
@MainActor
final class DeleteWatcher {
    /// Where, and whether a whole word or line went.
    var onDelete: (CGPoint, Bool) -> Void = { _, _ in }
    private var monitor: Any?
    private var isLooking = false
    private var lastSpot: (point: CGPoint, at: Double)?
    private let queue = DispatchQueue(label: "caret", qos: .userInteractive)

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the system's own request; the user decides there.
    static func ask() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// Safe to call often: starts as soon as the permission is there.
    func update(wanted: Bool) {
        if wanted, Self.isAllowed {
            guard monitor == nil else { return }
            monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 51 || event.keyCode == 117 else { return }
                let big = !event.modifierFlags.intersection([.command, .option]).isEmpty
                MainActor.assumeIsolated { self?.pressed(big: big) }
            }
        } else if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func pressed(big: Bool) {
        // One question at a time; a slow app must not pile up work.
        guard !isLooking else {
            if let lastSpot, CACurrentMediaTime() - lastSpot.at < 0.5 { onDelete(lastSpot.point, big) }
            return
        }
        isLooking = true
        let app = NSWorkspace.shared.frontmostApplication
        let electron = app.flatMap { a in a.bundleURL.map { FileManager.default.fileExists(atPath: $0.path + "/Contents/Frameworks/Electron Framework.framework") } } ?? false
        let front = app.map { (pid: $0.processIdentifier, isElectron: electron) }
        let mouse = NSEvent.mouseLocation, top = NSScreen.screens.first?.frame.maxY ?? 0, screens = NSScreen.screens.map(\.frame)
        // A moment later the app has moved the caret to where the text vanished.
        queue.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            let spot = Caret.find(top: top, screens: screens, mouse: mouse, front: front)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isLooking = false
                    self.lastSpot = (spot, CACurrentMediaTime())
                    self.onDelete(spot, big)
                }
            }
        }
    }
}

/// Asks the focused app where its caret is.
enum Caret {
    /// Electron apps (VS Code, Zalo...) only describe their fields after being asked to, once per launch.
    private static var asked: Set<pid_t> = []      // used on one queue only

    static func find(top: CGFloat, screens: [CGRect], mouse: CGPoint, front: (pid: pid_t, isElectron: Bool)? = nil) -> CGPoint {
        if let front, front.isElectron, asked.insert(front.pid).inserted {
            let app = AXUIElementCreateApplication(front.pid)
            AXUIElementSetMessagingTimeout(app, 0.15)
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        guard let focused = value(system, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return mouse }
        return locate(focused as! AXUIElement, top: top, screens: screens, mouse: mouse)
    }

    static func locate(_ element: AXUIElement, top: CGFloat, screens: [CGRect], mouse: CGPoint) -> CGPoint {
        AXUIElementSetMessagingTimeout(element, 0.15)
        for rect in [textCaret(element), markerCaret(element)].compactMap({ $0 }) {
            if let point = place(rect, top: top, screens: screens) { return point }
        }
        // No caret to be had: the mouse if it rests in the field, else the field itself.
        guard let frame = frame(element) else { return mouse }
        let field = CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
        return field.contains(mouse) || field.height > 120 || !screens.contains { $0.intersects(field) } ? mouse : CGPoint(x: field.midX, y: field.midY)
    }

    /// From Quartz (y down) to AppKit (y up); nil when the app answered nonsense.
    static func place(_ r: CGRect, top: CGFloat, screens: [CGRect]) -> CGPoint? {
        guard r.height >= 4, r.height < 220, r.width >= 0, r.minX.isFinite, r.minY.isFinite, r.minX != 0 || r.minY != 0 else { return nil }
        let point = CGPoint(x: r.maxX, y: top - r.midY)
        return screens.contains { $0.contains(point) } ? point : nil
    }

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

    private static func textCaret(_ element: AXUIElement) -> CGRect? {
        guard let selection = value(element, kAXSelectedTextRangeAttribute), CFGetTypeID(selection) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(selection as! AXValue, .cfRange, &range) else { return nil }
        // The left edge of the character at the caret, else the right edge of the one before it.
        // The empty range comes last: AppKit's own text views place it one line too high.
        for (start, length, atEnd) in [(range.location, 1, false), (range.location - 1, 1, true), (range.location, 0, true)] where start >= 0 {
            var candidate = CFRange(location: start, length: length)
            guard let argument = AXValueCreate(.cfRange, &candidate), let rect = bounds(element, kAXBoundsForRangeParameterizedAttribute, argument), rect.height >= 4 else { continue }
            return CGRect(x: atEnd ? rect.maxX : rect.minX, y: rect.minY, width: 0, height: rect.height)
        }
        return nil
    }

    /// Web pages in Safari and Chrome.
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

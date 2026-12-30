import AppKit
import ApplicationServices
// Facts about text fields on the build machine: what the system tells about focus, frames and the cursor.
func value(_ e: AXUIElement, _ n: String) -> CFTypeRef? { var r: CFTypeRef?; let s = AXUIElementCopyAttributeValue(e, n as CFString, &r); return s == .success ? r : nil }
func frame(_ e: AXUIElement) -> CGRect? {
    guard let p = value(e, kAXPositionAttribute), let s = value(e, kAXSizeAttribute) else { return nil }
    var o = CGPoint.zero, z = CGSize.zero; AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(s as! AXValue, .cgSize, &z); return CGRect(origin: o, size: z)
}
func role(_ e: AXUIElement) -> String { value(e, kAXRoleAttribute) as? String ?? "?" }
func sh(_ c: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", c]; try? p.run(); p.waitUntilExit() }
func wait(_ s: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: s)) }
func focus(_ label: String) {
    let sys = AXUIElementCreateSystemWide(); let t = CACurrentMediaTime()
    guard let f = value(sys, kAXFocusedUIElementAttribute) else { print(label, "no focused element"); return }
    var e = f as! AXUIElement
    print(label, "focused", role(e), frame(e) as Any, String(format: "%.1f ms", (CACurrentMediaTime() - t) * 1000))
    for i in 0..<5 { guard let p = value(e, kAXParentAttribute) else { break }; e = p as! AXUIElement; print("   parent \(i)", role(e), frame(e) as Any) }
}
func search(_ label: String) {
    guard let app = NSWorkspace.shared.frontmostApplication else { return }
    let a = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(a, 0.4); let t = CACurrentMediaTime()
    guard let w = value(a, kAXFocusedWindowAttribute) else { print(label, "no window of", app.localizedName ?? ""); return }
    var queue = [(w as! AXUIElement, 0)], n = 0, found: [String] = []
    AXUIElementSetMessagingTimeout(w as! AXUIElement, 0.4)
    while !queue.isEmpty, n < 700, CACurrentMediaTime() - t < 1 {
        let (e, d) = queue.removeFirst(); n += 1; let r = role(e)
        if ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(r) { found.append("\(r)@\(d) \(frame(e).map { "\($0)" } ?? "")") }
        if r == "AXWebArea" {
            var out: CFTypeRef?; let q: [String: Any] = ["AXSearchKey": "AXTextFieldSearchKey", "AXDirection": "AXDirectionNext", "AXResultsLimit": 12, "AXImmediateDescendantsOnly": false]
            let s = AXUIElementCopyParameterizedAttributeValue(e, "AXUIElementsForSearchPredicate" as CFString, q as CFDictionary, &out)
            print("   web area search:", s.rawValue, (out as? [AXUIElement])?.map { "\(role($0)) \(frame($0) ?? .zero)" } as Any)
        }
        for c in value(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { queue.append((c, d + 1)) }
    }
    print(label, app.localizedName ?? "", n, "nodes", String(format: "%.0f ms", (CACurrentMediaTime() - t) * 1000), found)
}
func cursor(_ label: String) {
    let c = NSCursor.currentSystem, i = NSCursor.iBeam, a = NSCursor.arrow
    func d(_ c: NSCursor?) -> String { c.map { "\($0.image.size) hot \($0.hotSpot) bytes \($0.image.tiffRepresentation?.count ?? 0)" } ?? "nil" }
    print(label, "current", d(c), "| ibeam", d(i), "| arrow", d(a), "same as ibeam", c?.image.tiffRepresentation == i.image.tiffRepresentation)
}
func move(_ p: CGPoint) { CGWarpMouseCursorPosition(p); CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); wait(0.6) }
func click(_ p: CGPoint) { move(p); for t in [CGEventType.leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); wait(0.05) }; wait(0.5) }

@main enum Probe { static func main() {
    setbuf(stdout, nil)
    _ = NSApplication.shared; NSApp.setActivationPolicy(.accessory)
    print("trusted", AXIsProcessTrusted())
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.4)
    try? "<html><body style='margin:0;height:3000px'><h1>Chat</h1><p>hello hello hello</p><input id=a style='position:absolute;top:120px;left:40px;width:300px'><div style='position:fixed;bottom:16px;left:10%;width:80%;border:1px solid;padding:12px;border-radius:14px'><div contenteditable role=textbox style='min-height:24px'></div><div style='height:34px'><button>+</button><button>send</button></div></div></body></html>".write(toFile: "/tmp/chat.html", atomically: true, encoding: .utf8)
    sh("echo hello > /tmp/a.txt; open -a TextEdit /tmp/a.txt"); wait(4)
    focus("TextEdit"); search("TextEdit")
    if let w = NSWorkspace.shared.frontmostApplication, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
        for i in list where (i[kCGWindowOwnerPID as String] as? Int32) == w.processIdentifier { print("window", i[kCGWindowLayer as String] ?? "", i[kCGWindowBounds as String] ?? "") }
    }
    move(CGPoint(x: 5, y: 400)); cursor("desktop")
    if let e = value(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute), let f = frame(e as! AXUIElement) { move(CGPoint(x: f.midX, y: f.midY)); cursor("in the text"); print("mouse now", NSEvent.mouseLocation) }
    sh("open -a Safari /tmp/chat.html"); wait(7)
    focus("Safari"); search("Safari")
    if let app = NSWorkspace.shared.frontmostApplication, let w = value(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedWindowAttribute), let f = frame(w as! AXUIElement) {
        print("Safari window", f); click(CGPoint(x: f.midX, y: f.maxY - 66)); cursor("Safari chat box"); focus("Safari after click")
    }
    sh("(open -a 'Google Chrome' --args --no-first-run --no-default-browser-check /tmp/chat.html > /dev/null 2>&1 &) ; sleep 3; (open -a 'Google Chrome' /tmp/chat.html > /dev/null 2>&1 &)"); wait(8)
    focus("Chrome"); search("Chrome"); wait(1.5); search("Chrome again")
    if let app = NSWorkspace.shared.frontmostApplication, let w = value(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedWindowAttribute), let f = frame(w as! AXUIElement) {
        print("Chrome window", app.localizedName ?? "", f); click(CGPoint(x: f.midX, y: f.maxY - 66)); cursor("Chrome chat box"); focus("Chrome after click")
    }
    CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: true).map { $0.flags = .maskCommand; $0.post(tap: .cghidEventTap) }; CGEvent(keyboardEventSource: nil, virtualKey: 49, keyDown: false).map { $0.flags = .maskCommand; $0.post(tap: .cghidEventTap) }; wait(2)
    focus("Spotlight")
    for i in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] { let l = i[kCGWindowLayer as String] as? Int ?? 0; if l < 26 { print("layer", l, i[kCGWindowOwnerName as String] ?? "", (i[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero) } }
    sh("screencapture -x /tmp/screen.png")
} }

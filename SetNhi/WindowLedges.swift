import AppKit

/// Finds the top edges of the open windows. Reads only position, size and order, which needs no
/// permission; titles and contents are never asked for.
enum WindowLedges {
    /// Takes some milliseconds with many windows open, so call it off the main thread. `top`: upper edge of the main screen.
    /// Also tells whether an app fills a whole screen, where the windows are, where a search bar floats,
    /// and whether the user is about to take a screenshot.
    struct View { var ledges: [Ledge] = [], isFull = false, windows: [FieldMemory.Window] = [], bars: [CGRect] = []; var isCapturing = false }
    static func current(minimum: CGFloat, top: CGFloat, screens: [CGRect] = []) -> View {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return View() }
        let own = ProcessInfo.processInfo.processIdentifier
        let windows: [(id: Int, frame: CGRect)] = list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0, info[kCGWindowOwnerPID as String] as? Int32 != own,
                  info[kCGWindowAlpha as String] as? Double ?? 1 > 0.1,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bounds), r.width > 180, r.height > 90 else { return nil }
            // Quartz counts from the top of the main screen, AppKit from its bottom.
            return (id, CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height))
        }
        // In full screen the menu bar is gone as well, which tells it from a window that is only large.
        let bars: [CGRect] = list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.mainMenuWindow)), let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
        }
        // These are for typing and nothing else.
        let searches: [CGRect] = list.compactMap { info in
            guard let name = info[kCGWindowOwnerName as String] as? String, ["Spotlight", "Raycast", "Alfred"].contains(name), info[kCGWindowAlpha as String] as? Double ?? 1 > 0.1,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: bounds), r.width > 250, r.height > 36, r.height < 900 else { return nil }
            return CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
        }
        // The veil for picking a part of the screen; the thumbnail that stays in the corner afterwards lies much lower.
        let isCapturing = list.contains { info in
            guard let layer = info[kCGWindowLayer as String] as? Int, layer > 100, let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != own else { return false }
            // The name is translated on some systems, the identifier never is.
            let names = [info[kCGWindowOwnerName as String] as? String, NSRunningApplication(processIdentifier: pid)?.bundleIdentifier].compactMap { $0?.lowercased() }
            return names.contains { $0.contains("screencapture") || $0.contains("screenshot") }
        }
        return View(ledges: Ledge.visible(windows: windows, minimum: minimum), isFull: screens.contains { isFull($0, windows: windows.map(\.frame), bars: bars) },
                    windows: windows.map { FieldMemory.Window(id: $0.id, frame: $0.frame) }, bars: searches, isCapturing: isCapturing)
    }

    static func isFull(_ screen: CGRect, windows: [CGRect], bars: [CGRect]) -> Bool {
        // The strip beside a notch stays free.
        windows.contains { $0.minX <= screen.minX + 1 && $0.maxX >= screen.maxX - 1 && $0.minY <= screen.minY + 1 && $0.maxY >= screen.maxY - 42 }
            && !bars.contains { $0.intersects(screen) && $0.width > screen.width * 0.8 }
    }
}

/// Top edge of a window a pet can sit on, in the same coordinates as the pets.
struct Ledge: Equatable {
    var id: Int
    var windowX: CGFloat                        // left edge of the window, to notice when it moves
    var from: CGFloat, to: CGFloat              // visible part of the top edge
    var y: CGFloat

    /// The uncovered stretch of every top edge. `windows` is ordered front to back, y up.
    static func visible(windows: [(id: Int, frame: CGRect)], minimum: CGFloat) -> [Ledge] {
        var result: [Ledge] = []
        for (i, window) in windows.enumerated() {
            let y = window.frame.maxY
            var free = [(window.frame.minX, window.frame.maxX)]
            for above in windows[..<i] where above.frame.minY < y + 30 && above.frame.maxY > y {
                free = free.flatMap { a, b -> [(CGFloat, CGFloat)] in
                    [(a, min(b, above.frame.minX)), (max(a, above.frame.maxX), b)].filter { $0.1 > $0.0 }
                }
            }
            if let best = free.max(by: { $0.1 - $0.0 < $1.1 - $1.0 }), best.1 - best.0 >= minimum {
                result.append(Ledge(id: window.id, windowX: window.frame.minX, from: best.0, to: best.1, y: y))
            }
        }
        return result
    }
}

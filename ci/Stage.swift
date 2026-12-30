import AppKit
import SwiftUI

// Runs the real app on the build machine, plays scenes, takes pictures of the screen and measures.
@main
@MainActor
enum Stage {
    static var lastTick = 0.0, gaps: [Double] = [], started = 0.0
    static func main() {
        let d = UserDefaults.standard
        for key in ["scale", "talk", "autoForms", "robot", "corgi", "cat", "makesWay", "remarks"] { d.removeObject(forKey: key) }
        let scale = Double(ProcessInfo.processInfo.environment["PET_SCALE"] ?? "1")!
        d.set(scale, forKey: "scale"); d.set(false, forKey: "remind"); d.set(false, forKey: "watchServers"); d.set(false, forKey: "shootDeletes"); d.set(false, forKey: "react"); d.set(false, forKey: "restful")
        let app = NSApplication.shared, delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        started = CACurrentMediaTime()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Task { @MainActor in await play(delegate); NSApp.terminate(nil) } }
        app.run()
    }

    static func memory() -> Double {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return Double(info.phys_footprint) / 1_048_576
    }
    static func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }

    static func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    static func shot(_ name: String, _ d: AppDelegate) {
        // The part of the screen around everybody.
        var box = CGRect.null
        for p in d.pets { box = box.union(CGRect(x: p.brain.position.x - 150, y: p.brain.position.y - 60, width: 300, height: 260)) }
        if d.settings.robot, d.brain.inScene { box = box.union(CGRect(x: d.brain.position.x - 150, y: d.brain.position.y - 60, width: 300, height: 260)) }
        if let r = d.battle.rogue { box = box.union(CGRect(x: r.position.x - 170, y: r.position.y - 60, width: 340, height: 300)) }
        for t in d.party.toys { box = box.union(CGRect(x: t.position.x - 50, y: t.position.y - 50, width: 100, height: 100)) }
        guard let screen = NSScreen.main?.frame else { return }
        box = box.intersection(screen).integral
        let task = Process(); task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-x", "-R\(Int(box.minX)),\(Int(screen.maxY - box.maxY)),\(Int(box.width)),\(Int(box.height))", "shots/\(name).png"]
        try? task.run()
    }
    static func measure(_ label: String, _ seconds: Double, _ d: AppDelegate, shots: [Double] = [], name: String = "") async {
        let c = cpu(), from = CACurrentMediaTime(); var worst = 0.0, slow = 0, n = 0, last = from, left = shots, top = 0.0
        while CACurrentMediaTime() - from < seconds {
            await wait(0.004)
            let now = CACurrentMediaTime(), gap = now - last; last = now; n += 1
            if gap > 0.034 { slow += 1 }; worst = max(worst, gap); top = max(top, memory())
            if let t = left.first, now - from >= t { left.removeFirst(); shot("\(name)-\(Int(t * 10))", d) }
        }
        print(String(format: "%@: cpu %.0f%%, main thread stalls >34ms %d, longest %.0f ms, memory now %.0f MB, top %.0f MB, sheets %d", label, 100 * (cpu() - c) / seconds, slow, worst * 1000, memory(), top, SheetStore.shared.kept.count)); fflush(stdout)
    }

    static func gather(_ d: AppDelegate, _ y: CGFloat = 160) {
        let m = NSScreen.main!.visibleFrame
        d.director.clear()
        d.corgi?.brain.place(at: CGPoint(x: m.midX - 120, y: m.minY + y)); d.cat?.brain.place(at: CGPoint(x: m.midX + 130, y: m.minY + y)); d.brain.place(at: CGPoint(x: m.midX + 10, y: m.minY + y + 60))
    }

    static func panel(_ d: AppDelegate) async {
        d.director.pause = 1e9; d.director.rogueIn = 1e9; d.brain.autoFoes = false
        d.settings.power = 0.67; d.settings.trait = "Quấn người"
        for (name, page, chosen) in [("corgi", Settings.Page.pets, Species.corgi), ("cat", .pets, .cat), ("settings", .settings, .corgi)] {
            d.settings.page = page; d.settings.chosen = chosen
            let view = NSHostingView(rootView: ControlPanel(settings: d.settings).frame(height: 1150))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: ControlPopover.size.width, height: 1150), styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = view; window.orderFrontRegardless(); await wait(1.5)
            if let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: image); try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "shots/p-\(name)-0.png")) }
            window.orderOut(nil)
        }
        gather(d); d.settings.playParty(.laser)
        await measure("laser", 24, d, shots: [1, 2.5, 4, 5.5, 7, 8.5, 10, 12, 14, 16, 18, 20.5, 22], name: "e-laser")
    }

    static func full(_ name: String) { let t = Process(); t.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); t.arguments = ["-x", "shots/\(name).png"]; try? t.run() }
    static func sh(_ c: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", c]; try? p.run() }

    /// Every comic game from beginning to end.
    static func fun(_ d: AppDelegate) async {
        d.director.pause = 1e9; d.director.rogueIn = 1e9; d.brain.autoFoes = false; d.brain.autoForms = false
        for game in Party.Game.comedy {
            gather(d); await wait(0.3); d.settings.playParty(game)
            let c = cpu(), from = CACurrentMediaTime(); var next = 0.8, n = 0
            while CACurrentMediaTime() - from < 56, d.party.game != nil {
                await wait(0.02)
                if game == .statue { let t = CACurrentMediaTime() - from; if Int(t) % 4 == 3 { CGWarpMouseCursorPosition(CGPoint(x: 500 + 30 * sin(t * 9), y: 400)) } }
                if game == .drama, CACurrentMediaTime() - from > 9 { let m = d.pets.first { $0.brain.anim == .dead }?.brain.position ?? .zero; CGWarpMouseCursorPosition(CGPoint(x: m.x + .random(in: -6...6), y: NSScreen.main!.frame.maxY - m.y - 20)) }
                if CACurrentMediaTime() - from >= next, n < 26 { shot("g-\(game)-\(Int(next * 10))", d); next += game == .copycat || game == .banana ? 1.2 : 0.95; n += 1 }
            }
            print(String(format: "%@: %.1f s, cpu %.0f%%, %.0f MB", game.rawValue, CACurrentMediaTime() - from, 100 * (cpu() - c) / (CACurrentMediaTime() - from), memory())); fflush(stdout)
            await wait(1)
        }
        for (i, errand) in [Errand.stare, .lag].enumerated() { gather(d); for p in d.pets { p.brain.run(errand) }; for k in 0..<7 { await wait(1); shot("h-\(i == 0 ? "stare" : "lag")-\(k * 10)", d) } }
        gather(d); d.settings.react = true; d.director.sense(.shaken); for k in 0..<5 { await wait(0.6); full("i-shaken-\(k * 6)") }
        for (i, m) in [Wits.Moment.offline, .hammered, .tet(38), .app("studio")].enumerated() { d.director.pause = 1e9; gather(d); await wait(0.4); d.director.sense(m); await wait(1.4); shot("j-moments-\(i * 10)", d); await wait(2) }
    }

    static func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) { for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down); e?.flags = flags; e?.post(tap: .cghidEventTap) } }
    static func click(_ p: CGPoint) async { CGWarpMouseCursorPosition(p); await wait(0.2); for t in [CGEventType.leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap); await wait(0.05) } }

    /// Watches for some seconds whether anybody is on a field.
    static func watch(_ label: String, _ seconds: Double, _ d: AppDelegate, box: CGRect, keys: Bool = false, shots: [Double] = [], name: String = "") async {
        let from = CACurrentMediaTime(); var gap = 0.0, on = 0.0, last = from, worst = 0.0, run = 0.0, left = shots, key = 0.0, touching = 0.0
        while CACurrentMediaTime() - from < seconds {
            await wait(0.01); let now = CACurrentMediaTime(), dt = now - last; last = now; gap = max(gap, dt)
            if keys, now - from > key { key += 0.16; press(0) }
            let all = d.pets.map(\.brain.position) + (d.settings.robot ? [d.brain.position] : [])
            if d.pets.contains(where: { $0.brain.isInTheWay }) || d.brain.isInTheWay { on += dt; run += dt; worst = max(worst, run) } else { run = 0 }
            if all.contains(where: { Clearing.body(at: $0, scale: d.settings.scale).intersects(box) }) { touching += dt }
            if let t = left.first, now - from >= t { left.removeFirst(); full("\(name)-\(Int(t * 10))") }
        }
        print(String(format: "%@: in the way %.2f s, longest %.2f s; over the real box %.2f of %.0f s; longest wait %.2f s; fields ", label, on, worst, touching, seconds, gap), d.inputs.fields.map { "\($0.frame.integral)" }, "areas", d.brain.areas.count); fflush(stdout)
    }

    static func fields(_ d: AppDelegate) async {
        print("AX trusted", DeleteWatcher.isAllowed, "pointer is text:", InputWatcher.pointerIsText as Any)
        d.director.pause = 1e9; d.director.rogueIn = 1e9; d.brain.autoFoes = false; d.brain.autoForms = false
        let screen = NSScreen.main!.frame
        sh("open -a Safari ci/chat.html"); await wait(7)
        sh("osascript -e 'tell application \"Safari\" to set bounds of front window to {60, 40, 960, 700}'"); await wait(1.5)
        let page = d.inputs.windows.first?.frame ?? screen
        // The composer as it is drawn: 12% from the left, 76% wide, 18 px from the bottom, 82 px high.
        let box = CGRect(x: page.minX + page.width * 0.12, y: page.minY + 18, width: page.width * 0.76, height: 82)
        print("window", page, "composer", box)
        d.corgi?.brain.place(at: CGPoint(x: box.midX - 80, y: box.minY + 6)); d.cat?.brain.place(at: CGPoint(x: box.midX + 60, y: box.minY + 10)); d.brain.place(at: CGPoint(x: box.midX, y: box.minY + 4)); await wait(0.3)
        full("k-chat-0"); await wait(0.4)
        await click(CGPoint(x: box.midX - 100, y: screen.maxY - (box.maxY - 22)))
        await watch("typing in a chat", 14, d, box: box, keys: true, shots: [0.25, 0.5, 0.9, 1.6, 3, 6, 10], name: "k-chat")
        for game in [Party.Game.conga, .meeting, .banana] { d.settings.playParty(game); await watch("\(game) next to it", 12, d, box: box, keys: false, shots: [2, 5, 8], name: "l-\(game)"); d.director.clear() }
        d.settings.releaseRogue(.printer); await watch("a fight next to it", 14, d, box: box, shots: [3, 7, 11], name: "l-fight"); d.director.clear()
        await wait(3)
        sh("osascript -e 'tell application \"Safari\" to set bounds of front window to {200, 80, 1000, 740}'"); await wait(1.2)
        let moved = (d.inputs.windows.first?.frame).map { CGRect(x: $0.minX + $0.width * 0.12, y: $0.minY + 18, width: $0.width * 0.76, height: 82) } ?? box
        await watch("after the window moved", 5, d, box: moved, shots: [2], name: "m-moved")
        // Spotlight
        gather(d, 330); press(49, .maskCommand); await watch("Spotlight", 5, d, box: d.inputs.bars.first ?? .zero, shots: [0.6, 1.5, 3], name: "n-spotlight"); press(53); await wait(1)
        // The control panel
        let opening = CACurrentMediaTime(); d.togglePopover(); print("opening the panel takes", CACurrentMediaTime() - opening); await watch("the control panel", 3, d, box: d.popover.frame ?? .zero, shots: [2], name: "n-panel"); d.togglePopover(); await wait(1)
        // An editor all over the screen
        sh("for i in $(seq 1 60); do echo \"Dòng $i của một văn bản dài\"; done > /tmp/a.txt; open -a TextEdit /tmp/a.txt"); await wait(4)
        sh("osascript -e 'tell application \"TextEdit\" to set bounds of front window to {0, 31, 1024, 740}'"); await wait(1.5); await click(CGPoint(x: 300, y: 400))
        await watch("a page full of text", 8, d, box: .zero, keys: true, shots: [1, 4, 7], name: "o-editor")
        press(23, [.maskCommand, .maskShift]); await wait(2.2); print("taking a screenshot: hidden", PetPanel.isCamouflaged)
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] { print("  window", w[kCGWindowLayer as String] ?? "", w[kCGWindowOwnerName as String] ?? "") }
        full("o-shot-0"); await wait(0.6); press(53); await wait(2); print("afterwards: hidden", PetPanel.isCamouflaged); full("o-shot-10"); await wait(1)
    }

    static func play(_ d: AppDelegate) async {
        switch ProcessInfo.processInfo.environment["PART"] ?? "" { case "panel": return await panel(d); case "fun": return await fun(d); case "fields": return await fields(d); default: break }
        print("screens \(NSScreen.screens.map(\.frame)) scale \(NSScreen.main!.backingScaleFactor)")
        d.director.pause = 1e9; d.director.rogueIn = 1e9; d.brain.autoFoes = false; d.brain.autoForms = false
        gather(d)
        await measure("strolling", 8, d, shots: [6], name: "a-stroll")
        d.settings.chosen = .corgi; gather(d); d.settings.transformPet()
        await measure("corgi spar", 26, d, shots: [0.3, 1.2, 1.9, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], name: "b-corgi")
        gather(d); d.settings.chosen = .cat; d.settings.transformPet()
        await measure("cat spar", 20, d, shots: [1.9, 4, 5, 6, 7, 8, 9, 10, 11, 12], name: "c-cat")
        for kind in Rogue.Kind.allCases {
            gather(d); d.settings.releaseRogue(kind)
            await measure("\(kind)", kind == .clock ? 45 : 24, d, shots: kind == .clock ? [0.8, 2.2, 5, 7, 9, 11, 13, 15, 18, 21, 24, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40] : [0.8, 2.2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16], name: "d-\(kind)")
        }
        for game in Party.Game.classic {
            gather(d, game == .cup ? 60 : 160); d.settings.playParty(game)
            await measure("\(game)", 15, d, shots: [1, 2.5, 4, 5.5, 6.5, 7.5, 8.5, 10, 12], name: "e-\(game)")
        }
        d.director.clear(); await measure("after everything", 6, d, shots: [4], name: "f-after")
        for i in 0..<12 {
            for p in d.pets { p.brain.perform([Trick.dance, .howl, .zoomies, .dig, .twerk, .stretch, .scoot, .balloon, .playDead, .tailChase, .sneeze, .moonwalk][i]) }
            await wait(5); print(String(format: "tricks %d s: %.0f MB", (i + 1) * 5, memory())); fflush(stdout)
        }
        // Menu bar and windows, to check how full screen is told from a large window.
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in list where (w[kCGWindowLayer as String] as? Int ?? 0) < 30 { print("window layer \(w[kCGWindowLayer as String] ?? "") owner \(w[kCGWindowOwnerName as String] ?? "") bounds \(w[kCGWindowBounds as String] ?? "")") }
    }
}

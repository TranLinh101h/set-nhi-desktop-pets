import Foundation

/// A place where the user types, in the coordinates of the screen (y up).
struct Field: Equatable {
    var frame: CGRect
    var caret: CGPoint?                         // where in it the text goes on, if known
}

/// Keeps everybody off the text fields: nobody stands on one, walks across it or covers it with a bubble.
enum Clearing {
    /// Where the feet may be, so that all of the body stays inside a part of the screen.
    static func feet(in part: CGRect, scale: CGFloat, side: CGFloat = 56, height: CGFloat = 96) -> CGRect {
        let x = min(side * scale, max(part.width / 3, part.width / 2 - 14)), top = min(height * scale, max(part.height / 3, part.height - 30))
        return CGRect(x: part.minX + x, y: part.minY + 8, width: part.width - 2 * x, height: part.height - 8 - top)
    }

    /// What a character standing there covers.
    static func body(at feet: CGPoint, lift: CGFloat = 0, scale: CGFloat) -> CGRect {
        CGRect(x: feet.x - 50 * scale, y: feet.y - 5, width: 100 * scale, height: 94 * scale + 5 + lift)
    }

    /// The parts of the screens that are left, the largest first. Nobody has to cross a field to get
    /// from one part to another on the same screen. Never empty while there is a screen.
    static func areas(screens: [CGRect], fields: [Field], scale: CGFloat) -> [CGRect] {
        screens.flatMap { split($0, fields: fields, scale: scale).free }
    }

    /// The parts that stay empty: the fields, or only the line being written where a field fills the screen.
    static func kept(screens: [CGRect], fields: [Field], scale: CGFloat) -> [Field] {
        screens.flatMap { split($0, fields: fields, scale: scale).kept }
    }

    private static func split(_ screen: CGRect, fields: [Field], scale: CGFloat) -> (free: [CGRect], kept: [Field]) {
        let here = fields.filter { $0.frame.intersects(screen) }
        guard !here.isEmpty else { return ([screen], []) }
        let whole = parts(of: screen, without: here.map(\.frame), scale: scale)
        if let best = whole.first, area(best) > area(screen) * 0.1 { return (whole, here) }
        // Like a full-page editor: stay well away from the line being written.
        let lines = here.map { Field(frame: line(in: $0, on: screen), caret: $0.caret) }
        let rest = parts(of: screen, without: lines.map(\.frame), scale: scale)
        return rest.isEmpty ? ([screen], []) : (rest, lines)
    }

    /// The stretch of a very large field around its caret.
    private static func line(in field: Field, on screen: CGRect) -> CGRect {
        let visible = field.frame.intersection(screen), half = max(90, visible.height * 0.18)
        let y = min(max(field.caret?.y ?? visible.maxY - half, visible.minY), visible.maxY)
        return CGRect(x: visible.minX, y: y - half, width: visible.width, height: 2 * half)
    }

    private static func area(_ r: CGRect) -> CGFloat { r.width * r.height }

    private static func parts(of screen: CGRect, without holes: [CGRect], scale: CGFloat) -> [CGRect] {
        var free = [screen]
        for hole in holes {
            free = free.flatMap { r -> [CGRect] in
                guard r.intersects(hole) else { return [r] }
                return [CGRect(x: r.minX, y: r.minY, width: hole.minX - r.minX, height: r.height),
                        CGRect(x: hole.maxX, y: r.minY, width: r.maxX - hole.maxX, height: r.height),
                        CGRect(x: r.minX, y: r.minY, width: r.width, height: hole.minY - r.minY),
                        CGRect(x: r.minX, y: hole.maxY, width: r.width, height: r.maxY - hole.maxY)]
            }.filter { $0.size.width >= 112 * scale + 34 && $0.size.height >= 96 * scale + 34 }     // not .width, which is never negative
            free = free.enumerated().filter { i, r in !free.enumerated().contains { j, other in j != i && other.contains(r) && (other != r || j < i) } }.map(\.element)
        }
        free.sort { area($0) > area($1) }
        guard let first = free.first else { return [] }
        // Only what can be reached on foot from the largest part.
        var reached = [first], rest = Array(free.dropFirst()), found = true
        while found {
            found = false
            for (i, r) in rest.enumerated().reversed() where reached.contains(where: { feet(in: $0, scale: scale).insetBy(dx: -0.5, dy: -0.5).intersects(feet(in: r, scale: scale)) }) {
                reached.append(r)
                rest.remove(at: i)
                found = true
            }
        }
        return reached.sorted { area($0) > area($1) }
    }

    static func gap(_ r: CGRect, _ p: CGPoint) -> CGFloat { hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY)) }
    /// Towards the inside of an area, some way at a time; nothing happens to whoever is in it.
    static func slide(_ p: CGPoint, into r: CGRect, by step: CGFloat) -> CGPoint {
        let d = gap(r, p)
        guard d > 0 else { return p }
        let to = clamp(p, to: r), k = min(1, step / d)
        return CGPoint(x: p.x + (to.x - p.x) * k, y: p.y + (to.y - p.y) * k)
    }
    static func clamp(_ p: CGPoint, to r: CGRect) -> CGPoint { CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY)) }

    /// The nearest place next to the fields for somebody who stands on one; nil when nothing is covered.
    /// With `screens`: also for somebody who is on one of them, but cut off by the fields, such as in a narrow gap,
    /// and at least `slack` away from where it may be.
    static func exit(from p: CGPoint, lift: CGFloat = 0, fields: [Field], areas: [CGRect], scale: CGFloat, screens: [CGRect] = [], slack: CGFloat = 1) -> CGPoint? {
        if isCovering(fields, at: p, lift: lift, areas: areas, scale: scale) { return way(from: p, into: areas, scale: scale) }
        guard !fields.isEmpty, screens.contains(where: { $0.contains(p) }), let to = way(from: p, into: areas, scale: scale), hypot(to.x - p.x, to.y - p.y) > slack else { return nil }
        return to
    }

    private static func way(from p: CGPoint, into areas: [CGRect], scale: CGFloat) -> CGPoint? {
        areas.map { clamp(p, to: feet(in: $0, scale: scale)) }.min { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }
    }

    /// The place itself, or the nearest one that is no field.
    static func beside(_ p: CGPoint, lift: CGFloat = 0, fields: [Field], areas: [CGRect], scale: CGFloat) -> CGPoint {
        exit(from: p, lift: lift, fields: fields, areas: areas, scale: scale) ?? p
    }

    /// Next to a field, but in one of the areas, is fine.
    static func isCovering(_ fields: [Field], at p: CGPoint, lift: CGFloat = 0, areas: [CGRect], scale: CGFloat) -> Bool {
        let body = body(at: p, lift: lift, scale: scale)
        return fields.contains { $0.frame.intersects(body) } && !areas.contains { feet(in: $0, scale: scale).insetBy(dx: -1, dy: -1).contains(p) }
    }

    /// How close to a field a place is: 0 = right next to it, 1 = far enough not to be noticed.
    static func calm(at p: CGPoint, fields: [Field], scale: CGFloat) -> CGFloat {
        let body = body(at: p, scale: scale), reach = 170 * max(scale, 0.7)
        return fields.map { f -> CGFloat in
            let r = f.frame
            // What was written last is above the field, and that is where the eyes are.
            let dy = body.minY >= r.maxY ? (body.minY - r.maxY) * 0.7 : max(r.minY - body.maxY, 0), dx = max(r.minX - body.maxX, body.minX - r.maxX, 0)
            return min(1, hypot(dx, dy) / reach)
        }.min() ?? 1
    }
}

/// Remembers where the user types in every window. Some places are certain, because macOS named them;
/// the others are worked out from where the user clicked before typing. Kept in memory only.
struct FieldMemory {
    struct Window: Equatable { var id: Int; var frame: CGRect }
    private struct Place {
        /// Fixed to the edges of the window, so that it moves and grows with it.
        var left: CGFloat, right: CGFloat, edge: CGFloat, height: CGFloat, fromTop: Bool
        var caret: CGPoint?                     // from the lower left corner of the window
        var seen: Double
        var isCertain: Bool
        /// Taken for a field. Otherwise it is only a click, and may become one with the first key.
        var isOpen = true
        var isUsed = false                      // something was typed there

        init(_ r: CGRect, in w: CGRect, caret: CGPoint?, now: Double, isCertain: Bool, isOpen: Bool = true) {
            left = r.minX - w.minX
            right = w.maxX - r.maxX
            fromTop = r.midY > w.midY
            edge = fromTop ? w.maxY - r.maxY : r.minY - w.minY
            height = r.height
            self.caret = caret.map { CGPoint(x: $0.x - w.minX, y: $0.y - w.minY) }
            seen = now
            self.isCertain = isCertain
            self.isOpen = isOpen
        }

        func frame(in w: CGRect) -> CGRect {
            CGRect(x: w.minX + left, y: fromTop ? w.maxY - edge - height : w.minY + edge, width: max(20, w.width - left - right), height: height)
        }
    }
    private var places: [Int: [Place]] = [:]
    private var clicked: (point: CGPoint, window: Int, time: Double)?
    private var typed = 0

    /// macOS says that this is a text field.
    mutating func saw(_ frame: CGRect, caret: CGPoint?, in windows: [Window], now: Double) {
        guard let w = windows.first(where: { $0.frame.insetBy(dx: -8, dy: -8).contains(CGPoint(x: frame.midX, y: frame.midY)) }) else { return }
        let place = Place(frame, in: w.frame, caret: caret, now: now, isCertain: true)
        // Knowing beats guessing, and a field that grew replaces what it was before.
        var list = (places[w.id] ?? []).filter { $0.isCertain && !$0.frame(in: w.frame).insetBy(dx: 4, dy: 4).intersects(frame) }
        list.append(place)
        places[w.id] = list.suffix(6)
    }

    /// `isText`: it is worth making room at once, because the pointer was the one for text or somebody stands there.
    mutating func click(at p: CGPoint, isText: Bool, in windows: [Window], now: Double) {
        guard let w = windows.first(where: { $0.frame.contains(p) }) else { return }
        clicked = (p, w.id, now)
        typed = 0
        let list = places[w.id] ?? []
        if list.contains(where: { $0.frame(in: w.frame).contains(p) }) { return }
        // Where macOS names the fields there is little to guess, but its answer may take a while.
        if !isText, list.contains(where: \.isCertain) { return }
        places[w.id] = list.filter(\.isCertain) + list.filter { !$0.isCertain && $0.isOpen }.suffix(2) + [Place(Self.guess(around: p, in: w.frame), in: w.frame, caret: p, now: now, isCertain: false, isOpen: isText)]
    }

    mutating func type(_ count: Int, in windows: [Window], now: Double) {
        guard let w = windows.first else { return }
        typed += count
        var list = places[w.id] ?? []
        if list.isEmpty {
            // Typed without a click: the app has put the caret somewhere itself, most often at the bottom.
            let h = min(132, w.frame.height * 0.3)
            list = [Place(CGRect(x: w.frame.minX, y: w.frame.minY, width: w.frame.width, height: h), in: w.frame, caret: nil, now: now, isCertain: false)]
        }
        for i in list.indices where !list[i].isCertain {
            list[i].isOpen = true
            list[i].isUsed = true
            list[i].seen = now
        }
        // What is written in a chat grows upwards.
        if typed > 90, let i = list.indices.last, !list[i].isCertain, !list[i].fromTop, list[i].edge < 1, list[i].height < min(260, w.frame.height * 0.45) { list[i].height += 22; typed = 0 }
        places[w.id] = list
    }

    /// The user types, and macOS sees no field: some apps keep quiet about theirs, or answer too late.
    /// Then the click before it tells the place.
    mutating func typesUnseen(in windows: [Window], now: Double) {
        guard let w = windows.first, let clicked, clicked.window == w.id, now - clicked.time < 90, typed >= 3, w.frame.contains(clicked.point) else { return }
        let list = places[w.id] ?? []
        guard !list.contains(where: { $0.isOpen && $0.frame(in: w.frame).contains(clicked.point) }) else { return }
        var place = Place(Self.guess(around: clicked.point, in: w.frame), in: w.frame, caret: clicked.point, now: now, isCertain: false)
        place.isUsed = true
        places[w.id] = list.filter(\.isCertain) + list.filter { !$0.isCertain && $0.isOpen }.suffix(2) + [place]
    }

    /// Forgets the guesses for a window, when macOS says that nothing in it takes text right now.
    /// Some apps say so all the time, so that counts for more where macOS has named a field before.
    mutating func isNoText(in window: Int) {
        let isReliable = places[window]?.contains(where: \.isCertain) ?? false
        places[window]?.removeAll { !$0.isCertain && !$0.isUsed && (isReliable || !$0.isOpen) }
    }

    /// Every field on the screen that no other window covers. `windows`: front to back.
    mutating func fields(in windows: [Window], now: Double) -> [Field] {
        places = places.filter { id, _ in windows.contains { $0.id == id } }
        var result: [Field] = []
        for (i, w) in windows.enumerated() {
            guard var list = places[w.id] else { continue }
            list.removeAll { now - $0.seen > ($0.isCertain ? 240 : $0.isUsed ? 600 : $0.isOpen ? 90 : 30) }
            places[w.id] = list
            for place in list where place.isOpen {
                let r = place.frame(in: w.frame).intersection(w.frame.insetBy(dx: -40, dy: -40))
                guard !r.isEmpty, !windows[..<i].contains(where: { $0.frame.insetBy(dx: -6, dy: -6).contains(r) }) else { continue }
                result.append(Field(frame: r, caret: place.caret.map { CGPoint(x: w.frame.minX + $0.x, y: w.frame.minY + $0.y) }))
            }
        }
        return result
    }

    /// The likely field around a click: a chat box at the bottom, a bar at the top, or a stretch of a page.
    static func guess(around p: CGPoint, in w: CGRect) -> CGRect {
        let up = p.y - w.minY, down = w.maxY - p.y
        if up < max(150, w.height * 0.24) { return CGRect(x: w.minX, y: w.minY, width: w.width, height: min(up + 48, w.height)) }
        if down < 120 { return CGRect(x: w.minX, y: p.y - 26, width: w.width, height: 52) }
        let half = min(430, w.width / 2)
        let x = min(max(p.x, w.minX + half), w.maxX - half)
        return CGRect(x: x - half, y: p.y - 64, width: 2 * half, height: 128)
    }
}

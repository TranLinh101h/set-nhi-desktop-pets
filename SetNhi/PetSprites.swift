import AppKit
import ImageIO

/// One animation = one sheet. Rows are view directions (0 = facing the viewer, then 22.5° steps
/// towards screen-right, 8 = facing away); columns are frames. Left-facing views are mirrored.
/// Frame counts must match SHEETS in tools/pets_render.c.
enum Anim: String, CaseIterable {
    case idle, walk, run, sit, sleep, pawL, pawR
    case twerk, roll, tumble, shock, dance, scoot, sneeze, balloon, howl, dizzy, dead, eat, love, held, angry, box
    case crawl, stretch, yawn, groom, lounge, dig, beg

    var frames: Int {
        switch self {
        case .idle, .walk, .run, .sit, .shock, .scoot, .eat, .love, .held, .angry, .box, .crawl, .yawn, .groom, .lounge, .dig, .beg: return 12
        case .sleep, .pawL, .pawR: return 8
        case .twerk, .roll, .tumble, .dance, .sneeze, .howl, .dizzy, .stretch: return 16
        case .dead: return 20
        case .balloon: return 24
        }
    }

    var fps: Double {
        switch self {
        case .idle, .sit: return 9
        case .sleep: return 4
        case .walk: return 19
        case .run: return 27
        case .twerk: return 30
        case .dance: return 22
        case .pawL, .pawR, .dizzy: return 15
        case .roll, .tumble, .shock: return 15
        case .scoot, .howl, .love, .sneeze, .eat: return 13
        case .dead, .balloon, .held: return 12
        case .angry, .dig: return 14
        case .crawl: return 13
        case .stretch, .beg: return 10
        case .yawn: return 7
        case .groom: return 11
        case .lounge: return 6
        case .box: return 24
        }
    }

    /// Tricks are baked from a single angle.
    var isDirectional: Bool {
        switch self {
        case .idle, .walk, .run, .sit, .sleep, .pawL, .pawR, .crawl: return true
        default: return false
        }
    }

    var rows: Int { isDirectional ? 9 : 1 }
}

enum Species: String { case corgi, cat, robot }

final class SpriteStore {
    static let corgi = SpriteStore(prefix: "")
    static let cat = SpriteStore(prefix: "cat_")
    static func of(_ species: Species) -> SpriteStore { species == .cat ? cat : corgi }
    static let cellPoints: CGFloat = 120
    /// Height of the ground line inside a cell, as a fraction from the bottom.
    static let groundFraction: CGFloat = 0.20

    private var pinned: [Anim: CGImage] = [:]
    private let cache = NSCache<NSString, CGImage>()

    private let prefix: String

    private init(prefix: String) {
        self.prefix = prefix
        cache.totalCostLimit = 40 * 1024 * 1024
        for anim in [Anim.idle, .walk, .run, .sit] { pinned[anim] = Self.load(prefix + anim.rawValue) }
    }

    func sheet(_ anim: Anim) -> CGImage? {
        if let image = pinned[anim] { return image }
        let key = anim.rawValue as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let image = Self.load(prefix + anim.rawValue) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    /// A single cell, for the control panel and the menu bar icon.
    func cell(_ anim: Anim, row: Int = 0, frame: Int) -> CGImage? {
        guard let sheet = sheet(anim) else { return nil }
        let w = sheet.width / anim.frames, h = sheet.height / anim.rows
        return sheet.cropping(to: CGRect(x: (frame % anim.frames) * w, y: row * h, width: w, height: h))
    }

    private static func load(_ name: String) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            NSLog("SetNhi: missing sprite sheet \(name).png")
            return nil
        }
        return image
    }
}

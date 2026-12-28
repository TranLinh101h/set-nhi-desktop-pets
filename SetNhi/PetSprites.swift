import Foundation

/// One animation = one sheet. Rows are view directions (0 = facing the viewer, then 22.5° steps
/// towards screen-right, 8 = facing away); columns are frames. Left-facing views are mirrored.
/// Frame counts must match SHEETS in tools/pets_render.c.
enum Anim: String, CaseIterable {
    case idle, walk, run, sit, sleep, pawL, pawR
    case twerk, roll, tumble, shock, dance, scoot, sneeze, balloon, howl, dizzy, dead, eat, love, held, angry, box
    case crawl, stretch, yawn, groom, lounge, dig, beg
    // In between: following the cursor with the head while sitting, sitting down, lying down.
    case look, sitDown = "sit_down", lieDown = "lie_down"
    // The superheroes, and costumes for two games.
    case heroIdle = "hero_idle", heroFly = "hero_fly", heroStrike = "hero_strike", heroSpecial = "hero_special"
    case heroHurt = "hero_hurt", heroWin = "hero_win", heroComic = "hero_comic"
    case boxed, lion

    var frames: Int {
        switch self {
        case .idle, .walk, .run, .sit, .shock, .scoot, .eat, .love, .held, .angry, .box, .crawl, .yawn, .groom, .lounge, .dig, .beg, .heroStrike, .heroWin, .boxed: return 12
        case .sleep, .pawL, .pawR, .heroIdle, .heroFly, .heroHurt, .heroComic: return 8
        case .twerk, .roll, .tumble, .dance, .sneeze, .howl, .dizzy, .stretch, .heroSpecial, .lion: return 16
        case .dead: return 20
        case .balloon: return 24
        case .look: return 3
        case .sitDown, .lieDown: return 6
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
        case .look, .heroIdle, .heroComic, .boxed: return 7
        case .sitDown: return 15
        case .lieDown: return 9
        case .heroFly, .heroHurt, .heroWin: return 13
        case .heroStrike: return 20
        case .heroSpecial: return 17
        case .lion: return 14
        }
    }

    /// Tricks are baked from a single angle.
    var isDirectional: Bool {
        switch self {
        case .idle, .walk, .run, .sit, .sleep, .pawL, .pawR, .crawl, .look, .sitDown, .lieDown, .heroFly: return true
        default: return false
        }
    }

    var rows: Int { isDirectional ? 9 : 1 }

    /// Everything a superhero needs, kept ready while there is a fight.
    static let hero: [Anim] = [.heroIdle, .heroFly, .heroStrike, .heroSpecial, .heroHurt, .heroWin, .heroComic]
    var isHero: Bool { Self.hero.contains(self) }
    var isCostume: Bool { isHero || self == .boxed || self == .lion }
    /// Sitting on its bottom, whatever the head does.
    var isSeated: Bool { self == .sit || self == .look }
}

enum Species: String { case corgi, cat, robot, rogue }

extension Species {
    /// Beginning of the sheet names.
    var prefix: String { self == .cat ? "cat_" : "" }
}

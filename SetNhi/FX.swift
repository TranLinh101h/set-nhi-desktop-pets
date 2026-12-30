import Foundation

/// Icons, left to right in the order of tools/fx_render.c: first those in fx.png, which Windows uses as well,
/// then those in fx_more.png and fx_fun.png.
enum FXKind: Int, CaseIterable {
    case heart, star, note, zzz, dust, stink, sparkle, drop, bone, ghost, bang, swirl, file, disk, bolt, keyboard, ball, question
    case cup, brokenCup, dream, fish, wave, paper, laser, mound, envelope, firework
    case peel, cloud, camera, hat, shades, water, offline, agenda, dots, popper, crown

    private static let strips: [(name: String, count: Int)] = [("fx", 18), ("fx_more", 10), ("fx_fun", 11)]
    /// The strip the icon is in, and where, as fractions of its width.
    var place: (strip: String, start: Double, width: Double) {
        var index = rawValue
        for strip in Self.strips {
            if index < strip.count { return (strip.name, Double(index) / Double(strip.count), 1 / Double(strip.count)) }
            index -= strip.count
        }
        return ("fx", 0, 1 / 18)
    }
}

/// Small world-space particle system. Particles stay where they were dropped while the robot runs on.
final class FX {
    struct Particle {
        var kind: FXKind
        var position: CGPoint
        var velocity: CGVector
        var gravity: CGFloat
        var life: Double
        var size: CGFloat
        var grow: CGFloat          // size multiplier reached at the end of life
        var angle: CGFloat
        var spin: CGFloat
        var sway: CGFloat
        var front = false          // dust in front of the pet, for brawls
        var age = 0.0

        var progress: CGFloat { CGFloat(age / life) }
        /// Pops in with a little overshoot, then eases to `grow`.
        var drawSize: CGFloat {
            let t = min(progress / 0.18, 1) - 1
            let pop = 1 + 2.70158 * t * t * t + 1.70158 * t * t
            return max(0, size * pop * (1 + (grow - 1) * progress))
        }
        var opacity: CGFloat { progress < 0.65 ? 1 : max(0, 1 - (progress - 0.65) / 0.35) }
        var drawX: CGFloat { position.x + sway * sin(CGFloat(age) * 5) }
    }

    static let limit = 48
    private(set) var particles: [Particle] = []

    func emit(_ kind: FXKind, at position: CGPoint, velocity: CGVector = .zero, gravity: CGFloat = 0, life: Double = 1,
              size: CGFloat = 22, grow: CGFloat = 1, angle: CGFloat = 0, spin: CGFloat = 0, sway: CGFloat = 0, front: Bool = false) {
        if particles.count >= Self.limit { particles.removeFirst() }
        particles.append(Particle(kind: kind, position: position, velocity: velocity, gravity: gravity, life: life,
                                  size: size, grow: grow, angle: angle, spin: spin, sway: sway, front: front))
    }

    func remove(_ kind: FXKind) { particles.removeAll { $0.kind == kind } }

    func tick(dt: Double) {
        let step = CGFloat(dt)
        for i in particles.indices {
            particles[i].age += dt
            particles[i].velocity.dy -= particles[i].gravity * step
            particles[i].position.x += particles[i].velocity.dx * step
            particles[i].position.y += particles[i].velocity.dy * step
            particles[i].angle += particles[i].spin * step
        }
        particles.removeAll { $0.age >= $0.life }
    }
}

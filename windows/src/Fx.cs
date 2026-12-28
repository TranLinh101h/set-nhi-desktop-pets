using System;
using System.Collections.Generic;

namespace CorgiCursor
{
    /// Icons in fx.png, left to right. Same order as tools/fx_render.c.
    enum FxKind { Heart, Star, Note, Zzz, Dust, Stink, Sparkle, Drop, Bone, Ghost, Bang, Swirl, File, Disk, Bolt, Keyboard, Ball, Question }

    struct Vec
    {
        public double X, Y;
        public Vec(double x, double y) { X = x; Y = y; }
        public double Length { get { return Math.Sqrt(X * X + Y * Y); } }
    }

    sealed class Particle
    {
        public FxKind Kind;
        public Vec Position, Velocity;
        public double Gravity, Life, Size, Grow, Angle, Spin, Sway, Age;
        public bool Front; // dust in front of the pet, for brawls

        double Progress { get { return Age / Life; } }

        /// Pops in with a little overshoot, then eases to Grow.
        public double DrawSize
        {
            get
            {
                double t = Math.Min(Progress / 0.18, 1) - 1;
                double pop = 1 + 2.70158 * t * t * t + 1.70158 * t * t;
                return Math.Max(0, Size * pop * (1 + (Grow - 1) * Progress));
            }
        }

        public double Opacity { get { return Progress < 0.65 ? 1 : Math.Max(0, 1 - (Progress - 0.65) / 0.35); } }
        public double DrawX { get { return Position.X + Sway * Math.Sin(Age * 5); } }
    }

    /// Port of SetNhi/FX.swift.
    sealed class FxSystem
    {
        public const int Limit = 48;
        public readonly List<Particle> Particles = new List<Particle>();

        public void Emit(FxKind kind, Vec at, Vec velocity = default(Vec), double gravity = 0, double life = 1, double size = 22,
                         double grow = 1, double angle = 0, double spin = 0, double sway = 0, bool front = false)
        {
            if (Particles.Count >= Limit) Particles.RemoveAt(0);
            Particles.Add(new Particle { Kind = kind, Position = at, Velocity = velocity, Gravity = gravity, Life = life, Size = size,
                                         Grow = grow, Angle = angle, Spin = spin, Sway = sway, Front = front });
        }

        public void Remove(FxKind kind) { Particles.RemoveAll(p => p.Kind == kind); }

        public void Tick(double dt)
        {
            foreach (Particle p in Particles)
            {
                p.Age += dt;
                p.Velocity.Y -= p.Gravity * dt;
                p.Position.X += p.Velocity.X * dt;
                p.Position.Y += p.Velocity.Y * dt;
                p.Angle += p.Spin * dt;
            }
            Particles.RemoveAll(p => p.Age >= p.Life);
        }
    }
}

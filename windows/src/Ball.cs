using System;
using System.Collections.Generic;
using System.Linq;

namespace CorgiCursor
{
    /// A bouncy ball the user can throw and the pets play with. Position is the point on the floor below it.
    /// Port of SetNhi/Ball.swift; pixels with y up, like Brain.
    sealed class Ball
    {
        public Vec Position { get; private set; }
        public Vec Velocity { get; private set; }
        public double Height { get; private set; }
        public double Angle { get; private set; }
        public bool IsHeld { get; private set; }    // by the mouse
        /// In a pet's mouth, which draws it then.
        public bool InMouth;
        /// Freshly thrown, so worth chasing.
        public bool IsLive;
        public double IdleTime { get; private set; }
        public double Scale = 1, Density = 1;
        public List<Area> Areas = new List<Area>();
        double rise;
        Vec hand;

        public Ball(Vec position) { Position = position; }

        public double Radius { get { return 15 * Math.Max(Scale, 0.6 * Density); } }
        public bool IsMoving { get { return IsHeld || Velocity.Length > 8 || Height > 0.5 || Math.Abs(rise) > 1; } }

        public bool IsTouching(Vec p)
        {
            return !InMouth && new Vec(p.X - Position.X, p.Y - Position.Y - Height - Radius).Length < Math.Max(Radius * 1.4, 18 * Density);
        }

        public void Toss(Vec impulse, double up)
        {
            Velocity = impulse;
            rise = up;
            Height = Math.Max(Height, 1);
            IsLive = true;
            IdleTime = 0;
        }

        /// A paw hit; does not count as a new throw by the user.
        public void Hit(Vec impulse, double up)
        {
            bool live = IsLive;
            Toss(impulse, up);
            IsLive = live;
        }

        public void PickUp()
        {
            IsHeld = true;
            IsLive = false;
            Height = 0;
            rise = 0;
            Velocity = new Vec();
            IdleTime = 0;
        }

        public void LetGo()
        {
            if (!IsHeld) return;
            IsHeld = false;
            double speed = Velocity.Length, limit = Math.Min(1, 2400 * Density / Math.Max(speed, 1));
            Toss(new Vec(Velocity.X * limit, Velocity.Y * limit), Math.Min(speed * 0.25, 420 * Density) + 60 * Density);
        }

        public void Put(Vec point)
        {
            Position = point;
            Height = 12 * Scale;
            rise = 0;
            Velocity = new Vec();
            InMouth = false;
            IdleTime = 0;
        }

        public void Tick(double dt, Vec cursor)
        {
            if (dt <= 0 || InMouth) { hand = cursor; return; }
            double vx = Velocity.X, vy = Velocity.Y, x = Position.X, y = Position.Y;
            if (IsHeld)
            {
                double blend = 1 - Math.Exp(-dt * 16);
                vx += ((cursor.X - hand.X) / dt - vx) * blend;
                vy += ((cursor.Y - hand.Y) / dt - vy) * blend;
                Angle -= (cursor.X - hand.X) / Radius * 0.4;
                Velocity = new Vec(vx, vy);
                Position = new Vec(cursor.X, cursor.Y - Radius);
                hand = cursor;
                return;
            }
            hand = cursor;
            IdleTime = IsMoving ? 0 : IdleTime + dt;
            if (Height > 0 || rise > 0)
            {
                rise -= 1500 * Scale * dt;
                Height += rise * dt;
                if (Height <= 0)
                {
                    Height = 0;
                    rise = rise < -90 * Scale ? -rise * 0.56 : 0;
                }
            }
            else
            {
                double drag = Math.Exp(-dt * 1.25);
                vx *= drag;
                vy *= drag;
                if (new Vec(vx, vy).Length < 14) { vx = 0; vy = 0; }
            }
            x += vx * dt;
            y += vy * dt;
            Angle -= vx * dt / Radius;
            Vec next = new Vec(x, y);
            if (Areas.Count > 0)
            {
                Area area = Areas.OrderBy(a => a.Gap(next)).First();
                double r = Radius;
                if (x < area.MinX + r) { x = area.MinX + r; vx = Math.Abs(vx) * 0.75; }
                if (x > area.MaxX - r) { x = area.MaxX - r; vx = -Math.Abs(vx) * 0.75; }
                if (y < area.MinY + r) { y = area.MinY + r; vy = Math.Abs(vy) * 0.75; }
                if (y > area.MaxY - r) { y = area.MaxY - r; vy = -Math.Abs(vy) * 0.75; }
            }
            Position = new Vec(x, y);
            Velocity = new Vec(vx, vy);
        }
    }

    /// Makes the pets play with the ball: the corgi fetches it, the cat bats it around.
    sealed class Playtime
    {
        enum Phase { Watching, Noticing, Chasing, Carrying, Batting, Satisfied }

        sealed class Player
        {
            public readonly Brain Brain;
            public Phase Phase = Phase.Watching;
            public double Time;
            public int Hits;
            public Player(Brain brain) { Brain = brain; }
            public bool IsBusy { get { return Phase == Phase.Chasing || Phase == Phase.Carrying || Phase == Phase.Batting; } }
            public void Enter(Phase next) { Phase = next; Time = 0; }
        }

        static readonly Random Rng = new Random();
        public readonly Ball Ball;
        readonly List<Player> players;
        double liveFor, boredomCheck = 6;

        public Playtime(Ball ball, IEnumerable<Brain> pets)
        {
            Ball = ball;
            players = pets.Select(pet => new Player(pet)).ToList();
        }

        static double Rand(double from, double to) { return from + Rng.NextDouble() * (to - from); }
        static void Say(Brain brain, string[] lines) { brain.OnSay(lines[Rng.Next(lines.Length)]); }

        public bool IsPlaying { get { return players.Any(p => p.IsBusy); } }

        /// Before the pets are needed for something else, or the ball is put away.
        public void Stop()
        {
            foreach (Player p in players)
            {
                if (p.Phase == Phase.Carrying) Drop(p);
                if (p.IsBusy) p.Brain.LeaveScene();
                p.Enter(Phase.Watching);
            }
            Ball.IsLive = false;
        }

        /// Call before ticking the pets.
        public void Tick(double dt, Vec cursor)
        {
            Ball.Tick(dt, cursor);
            liveFor = Ball.IsLive ? liveFor + dt : 0;
            if (liveFor > 22) Stop(); // nobody could reach it
            GetBored(dt);
            foreach (Player p in players)
            {
                p.Time += dt;
                Update(p, cursor);
            }
        }

        /// A ball that just lies there is tempting for someone with nothing to do.
        void GetBored(double dt)
        {
            if (Ball.IsLive || Ball.IsHeld || Ball.InMouth || Ball.IdleTime <= 5) return;
            boredomCheck -= dt;
            if (boredomCheck > 0) return;
            boredomCheck = Rand(9, 16);
            List<Player> bored = players.FindAll(p => p.Brain.CanFetch && p.Brain.Mind.Fun < 0.65);
            if (bored.Count == 0) return;
            Player chosen = bored[Rng.Next(bored.Count)];
            chosen.Brain.Mind.Think("Thèm chơi bóng");
            Ball.IsLive = true;
            foreach (Player p in players) p.Enter(p == chosen ? Phase.Noticing : Phase.Satisfied);
        }

        void Update(Player p, Vec cursor)
        {
            Brain brain = p.Brain;
            double scale = brain.Scale, unit = Math.Max(scale, 0.7 * brain.Density);
            bool cat = brain.Mind.Species == Species.Cat;
            if (p.IsBusy && !brain.InScene)
            {
                // The user stepped in.
                if (p.Phase == Phase.Carrying) Drop(p);
                p.Enter(Phase.Satisfied);
                return;
            }
            switch (p.Phase)
            {
                case Phase.Watching:
                    if (Ball.IsLive && !Ball.InMouth && !Ball.IsHeld && brain.CanFetch) p.Enter(Phase.Noticing);
                    break;
                case Phase.Noticing:
                    if (!Ball.IsLive || Ball.InMouth || !brain.CanFetch) { p.Enter(Phase.Watching); return; }
                    if (p.Time <= (cat ? 0.45 : 0.15)) return;
                    brain.EnterScene();
                    brain.Mind.Think("Đuổi theo bóng");
                    if (Rng.Next(2) == 0) Say(brain, brain.Voice.Fetch);
                    p.Hits = 0;
                    p.Enter(Phase.Chasing);
                    break;
                case Phase.Chasing:
                    if (Ball.InMouth || Ball.IsHeld || !Ball.IsLive)
                    {
                        brain.LeaveScene();
                        p.Enter(Ball.IsHeld ? Phase.Watching : Phase.Satisfied);
                        return;
                    }
                    double away = new Vec(Ball.Position.X - brain.Position.X, Ball.Position.Y - brain.Position.Y).Length;
                    Vec ahead = new Vec(Ball.Position.X + Ball.Velocity.X * 0.18, Ball.Position.Y + Ball.Velocity.Y * 0.18);
                    brain.Go(Inside(ahead, brain), (away > 90 * scale ? 760 : 420) * unit, 20 * scale);
                    if (away >= 46 * scale + Ball.Radius || Ball.Height >= 60 * scale) return;
                    if (cat) { Bat(p); return; }
                    Ball.InMouth = true;
                    brain.Mouthful = FxKind.Ball;
                    brain.Jolt(4);
                    brain.Mind.Think("Mang bóng về cho sếp");
                    p.Enter(Phase.Carrying);
                    break;
                case Phase.Carrying:
                    double side = brain.Position.X < cursor.X ? -1 : 1;
                    brain.Go(Inside(new Vec(cursor.X + side * 80 * scale, cursor.Y - 40 * scale), brain), 520 * unit, 12 * scale);
                    // The first ticks only turn it around.
                    if (p.Time <= 0.25 || (brain.IsMoving && p.Time <= 7)) return;
                    Drop(p);
                    Ball.IsLive = false;
                    brain.Mind.HadFun(0.18);
                    brain.LeaveScene();
                    brain.Perform(Trick.Love, true);
                    Say(brain, brain.Voice.Brought);
                    brain.Mind.Think("Chờ sếp ném nữa");
                    p.Enter(Phase.Satisfied);
                    break;
                case Phase.Batting:
                    if (p.Time <= 0.42) return;
                    if (p.Hits < 4 && Rng.Next(5) != 0) { p.Enter(Phase.Chasing); return; }
                    Ball.IsLive = false;
                    brain.Mind.HadFun(0.16);
                    brain.LeaveScene();
                    brain.Mind.Think("Vờn bóng chán rồi");
                    p.Enter(Phase.Satisfied);
                    break;
                default:
                    // Ready for the next throw.
                    if (!Ball.IsLive || Ball.IsHeld) p.Enter(Phase.Watching);
                    break;
            }
        }

        void Bat(Player p)
        {
            Brain brain = p.Brain;
            double scale = brain.Scale;
            p.Hits++;
            bool right = Ball.Position.X >= brain.Position.X;
            brain.Act(p.Hits % 2 == 0 ? Anim.PawL : Anim.PawR, right, brain.Position);
            brain.Jolt(3);
            brain.Fx.Emit(FxKind.Star, new Vec(Ball.Position.X, Ball.Position.Y + Ball.Radius), life: 0.35, size: 20 * scale, grow: 1.4);
            Ball.Hit(new Vec((right ? 1 : -1) * Rand(260, 560) * scale, Rand(-220, 220) * scale), Rand(140, 320) * scale);
            if (p.Hits == 1 || Rng.Next(3) == 0) Say(brain, brain.Voice.Batted);
            p.Enter(Phase.Batting);
        }

        void Drop(Player p)
        {
            Prop held = p.Brain.Prop;
            double x = held != null ? held.Position.X : p.Brain.Position.X;
            p.Brain.Mouthful = null;
            Ball.Put(Inside(new Vec(x, p.Brain.Position.Y + 4 * p.Brain.Scale), p.Brain));
        }

        static Vec Inside(Vec point, Brain brain)
        {
            Area? playground = brain.Playground;
            if (playground == null) return point;
            Area a = playground.Value;
            return new Vec(Math.Min(Math.Max(point.X, a.MinX), a.MaxX), Math.Min(Math.Max(point.Y, a.MinY), a.MaxY));
        }
    }
}

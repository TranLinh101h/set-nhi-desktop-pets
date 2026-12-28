using System;
using System.Collections.Generic;

namespace CorgiCursor
{
    /// Things a free pet can decide to do.
    enum Errand { Stroll, Sprint, Sniff, Patrol, Perch, GoHome, Nap, Yawn, Lounge, Groom, Dig, Beg, Snack, Trick, Zoomies, Chat }

    /// What the pet is up to right now, which decides how its needs change.
    enum Doing { Resting, Walking, Running, Playing, Sleeping }

    /// Top edge of a window a pet can sit on, y up.
    struct Ledge
    {
        public int Id;
        public double WindowX;      // left edge of the window, to notice when it moves
        public double From, To, Y;  // visible part of the top edge

        /// The uncovered stretch of every top edge. The windows are ordered front to back.
        public static List<Ledge> Visible(List<KeyValuePair<int, Area>> windows, double minimum)
        {
            List<Ledge> result = new List<Ledge>();
            for (int i = 0; i < windows.Count; i++)
            {
                Area window = windows[i].Value;
                List<Area> free = new List<Area> { window }; // only MinX and MaxX matter here
                for (int k = 0; k < i; k++)
                {
                    Area above = windows[k].Value;
                    if (above.MinY >= window.MaxY + 30 || above.MaxY <= window.MaxY) continue;
                    List<Area> rest = new List<Area>();
                    foreach (Area part in free)
                    {
                        if (Math.Min(part.MaxX, above.MinX) > part.MinX) rest.Add(new Area(part.MinX, 0, Math.Min(part.MaxX, above.MinX), 0));
                        if (part.MaxX > Math.Max(part.MinX, above.MaxX)) rest.Add(new Area(Math.Max(part.MinX, above.MaxX), 0, part.MaxX, 0));
                    }
                    free = rest;
                }
                Area best = new Area();
                foreach (Area part in free) if (part.Width > best.Width) best = part;
                if (best.Width >= minimum)
                    result.Add(new Ledge { Id = windows[i].Key, WindowX = window.MinX, From = best.MinX, To = best.MaxX, Y = window.MaxY });
            }
            return result;
        }
    }

    /// Needs, memory and choices of one pet. Decides what to do; Brain does it. Port of SetNhi/PetMind.swift.
    sealed class Mind
    {
        struct BadSpot { public Vec Point; public double Until, Reach; }

        static readonly Random Rng = new Random();
        static readonly Errand[] All = (Errand[])Enum.GetValues(typeof(Errand));

        public readonly Species Species;
        /// 0 = empty, 1 = full.
        public double Food = 0.75, Energy = 0.85, Fun = 0.6, Love = 0.5;
        /// Where the user last put the pet down; it likes to come back here.
        public Vec? Favorite;
        public int Hour = 12;
        public string Thought { get; private set; }

        readonly List<BadSpot> badSpots = new List<BadSpot>();
        readonly List<Errand> recent = new List<Errand>();
        readonly Dictionary<Errand, double> readyAt = new Dictionary<Errand, double>();
        readonly List<double> throwTimes = new List<double>();
        double now;

        public Mind(Species species)
        {
            Species = species;
            Thought = "Đang ngó nghiêng";
        }

        bool IsCat { get { return Species == Species.Cat; } }
        public bool IsNight { get { return Hour >= 22 || Hour < 6; } }

        void Limit()
        {
            Food = Math.Min(Math.Max(Food, 0), 1);
            Energy = Math.Min(Math.Max(Energy, 0), 1);
            Fun = Math.Min(Math.Max(Fun, 0), 1);
            Love = Math.Min(Math.Max(Love, 0), 1);
        }

        public void Tick(double dt, Doing doing)
        {
            now += dt;
            double minutes = dt / 60;
            Food -= minutes / (doing == Doing.Running ? 25 : doing == Doing.Sleeping ? 90 : 50);
            switch (doing)
            {
                case Doing.Sleeping: Energy += minutes / 3; break;
                case Doing.Resting: Energy -= minutes / (IsNight ? 45 : 90); break;
                case Doing.Walking: Energy -= minutes / (IsNight ? 20 : 35); break;
                default: Energy -= minutes / 7; break;
            }
            Fun += doing == Doing.Playing ? minutes / 1.5 : -minutes / 24;
            // Affection drifts back to neutral, bad memories fade.
            Love += (0.5 - Love) * minutes / 40;
            Limit();
            badSpots.RemoveAll(spot => now > spot.Until);
        }

        /// Time passes while the app is closed, but nobody starves.
        public void CatchUp(double hours)
        {
            if (hours <= 0) return;
            Food = Math.Max(Math.Min(Food, 0.3), Food - hours * 0.08);
            Energy += hours * 0.3;
            Fun = Math.Max(Math.Min(Fun, 0.3), Fun - hours * 0.1);
            Limit();
        }

        // ---- Things that happen to the pet

        public void Ate() { Food += 0.45; Love += 0.05; Limit(); }
        public void Nibbled() { Food += 0.3; Limit(); }
        public void WasPetted() { Love += 0.10; Fun += 0.04; throwTimes.Clear(); Limit(); }
        public void HadFun(double amount) { Fun += amount; Limit(); }
        public void Think(string text) { Thought = text; }

        static double Between(Vec a, Vec b) { return new Vec(a.X - b.X, a.Y - b.Y).Length; }

        /// Being carried away means it was in the way there.
        public void WasTaken(Vec point, double reach)
        {
            badSpots.Add(new BadSpot { Point = point, Until = now + 600, Reach = reach });
            if (badSpots.Count > 6) badSpots.RemoveAt(0);
            if (Favorite != null && Between(Favorite.Value, point) < reach) Favorite = null;
        }

        public void WasPut(Vec point, double reach)
        {
            Favorite = point;
            badSpots.RemoveAll(spot => Between(spot.Point, point) < reach);
        }

        /// True when it has been thrown once too often and now sulks.
        public bool WasThrown()
        {
            throwTimes.RemoveAll(t => now - t >= 180);
            throwTimes.Add(now);
            Love -= 0.09;
            Limit();
            return throwTimes.Count >= 3 || Love < 0.2;
        }

        // ---- Choosing

        /// How much the pet would like to stand somewhere; higher is better.
        public double Rate(Vec point, Vec? cursor, double reach)
        {
            double score = 0;
            foreach (BadSpot spot in badSpots) if (Between(spot.Point, point) < reach) score -= 3;
            if (cursor != null)
            {
                // Stay out of the area the user is working in.
                double d = Between(cursor.Value, point);
                if (d < reach * 1.6) score -= 2 * (1 - d / (reach * 1.6)) + 0.5;
            }
            return score;
        }

        double Score(Errand errand, bool mayPlayTricks, bool hasLedges)
        {
            switch (errand)
            {
                case Errand.Stroll: return 0.8;
                case Errand.Sprint: return Energy < 0.35 ? 0 : (0.4 * Energy + 0.3 * (1 - Fun)) * (IsCat ? 0.8 : 1.3);
                case Errand.Sniff: return IsCat ? 0.45 : 0.65;
                case Errand.Patrol: return Energy < 0.4 ? 0 : 0.3;
                case Errand.Perch: return !hasLedges || Energy < 0.2 ? 0 : IsCat ? 0.9 : 0.4;
                case Errand.GoHome: return Favorite == null ? 0 : 0.35 + 0.4 * (1 - Energy);
                case Errand.Nap: return Energy > (IsNight ? 0.75 : 0.42) ? 0 : 2.4 * Math.Pow(1 - Energy, 1.3) + (IsNight ? 0.4 : 0) + (IsCat ? 0.2 : 0);
                case Errand.Yawn: return Energy < 0.45 ? 0.7 : 0;
                case Errand.Lounge: return (0.45 + 0.5 * (1 - Energy)) * (IsCat ? 1.3 : 0.9);
                case Errand.Groom: return IsCat ? 0.65 : 0.35;
                case Errand.Dig: return Energy < 0.3 ? 0 : IsCat ? 0.35 : 0.45;
                case Errand.Beg: return Food > 0.4 ? 0 : 1.5 * (1 - Food);
                case Errand.Snack: return Food > 0.18 ? 0 : 1.3;
                case Errand.Trick: return mayPlayTricks ? 0.5 + 0.8 * (1 - Fun) : 0;
                case Errand.Zoomies: return mayPlayTricks && Energy > 0.7 && Fun < 0.6 ? 0.9 : 0;
                default: return 0.45;
            }
        }

        /// Seconds before something that would get annoying may be repeated.
        static double Wait(Errand errand)
        {
            switch (errand)
            {
                case Errand.Beg: case Errand.Perch: return 45;
                case Errand.Chat: return 25;
                case Errand.Yawn: return 30;
                case Errand.GoHome: case Errand.Snack: case Errand.Zoomies: return 60;
                default: return 0;
            }
        }

        /// It entertains itself a little, though company is better.
        static double Amusement(Errand errand)
        {
            switch (errand)
            {
                case Errand.Zoomies: return 0.12;
                case Errand.Trick: return 0.09;
                case Errand.Sprint: case Errand.Perch: case Errand.Dig: return 0.05;
                case Errand.Sniff: case Errand.Patrol: return 0.03;
                case Errand.Groom: return 0.02;
                case Errand.Stroll: return 0.015;
                default: return 0;
            }
        }

        public Errand Choose(bool mayPlayTricks, bool hasLedges)
        {
            Errand best = Errand.Stroll;
            double bestScore = -1;
            foreach (Errand errand in All)
            {
                double ready;
                if (readyAt.TryGetValue(errand, out ready) && now < ready) continue;
                double s = Score(errand, mayPlayTricks, hasLedges) * (0.5 + Rng.NextDouble());
                if (recent.Contains(errand)) s *= 0.35;
                if (s > bestScore) { best = errand; bestScore = s; }
            }
            recent.Add(best);
            if (recent.Count > 3) recent.RemoveAt(0);
            HadFun(Amusement(best) * 0.42);
            readyAt[best] = now + Wait(best);
            return best;
        }
    }
}
